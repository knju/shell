#!/usr/bin/env python3
"""On-demand telemetry and lab actions for the Caelestia Control Center."""

from __future__ import annotations

import csv
import hashlib
import ctypes
import ipaddress
import json
import os
import re
import signal
import shutil
import subprocess
import sys
import time
import tempfile
from pathlib import Path
from typing import Any


HOME = Path.home()
RUNTIME_DIR = Path(
    os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
)
HTB_DIR = Path(
    os.environ.get("HTB_WATCH_DIR", str(RUNTIME_DIR / "htb-watch"))
)
RAPL_DIR = Path(
    os.environ.get(
        "RAPL_PACKAGE_PATH",
        "/sys/class/powercap/intel-rapl/intel-rapl:0",
    )
)
CACHE_DIR = Path(
    os.environ.get("XDG_CACHE_HOME", str(HOME / ".cache"))
) / "caelestia/controlcenter"
RAPL_SAMPLE = CACHE_DIR / "rapl.json"


def _parent_death_signal() -> None:
    """Kill a helper child if Quickshell terminates this snapshot process."""
    try:
        libc = ctypes.CDLL(None, use_errno=True)
        # Linux prctl(PR_SET_PDEATHSIG, SIGTERM).
        if libc.prctl(1, signal.SIGTERM, 0, 0, 0) != 0:
            return
        if os.getppid() == 1:
            os.kill(os.getpid(), signal.SIGTERM)
    except (OSError, AttributeError):
        pass


def run(
    args: list[str],
    timeout: float = 2.0,
) -> subprocess.CompletedProcess[str] | None:
    """Run a bounded, non-shell command; children die with this helper."""
    try:
        return subprocess.run(
            args,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
            env={**os.environ, "LC_ALL": "C"},
            preexec_fn=_parent_death_signal,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None


def output(args: list[str], timeout: float = 2.0) -> str | None:
    result = run(args, timeout)
    if result is None or result.returncode != 0:
        return None
    return result.stdout.strip()


def rapl_candidates() -> list[Path]:
    """Find package energy domains, excluding core/uncore/DRAM subdomains."""
    override = os.environ.get("RAPL_PACKAGE_PATH")
    if override:
        return [Path(override)]
    paths = [RAPL_DIR]
    base = Path("/sys/class/powercap")
    for pattern in ("intel-rapl:[0-9]*", "intel-rapl/intel-rapl:[0-9]*",
                    "intel-rapl-mmio:[0-9]*", "intel-rapl-mmio/intel-rapl-mmio:[0-9]*",
                    "amd-rapl:[0-9]*", "amd-rapl/amd-rapl:[0-9]*"):
        paths.extend(sorted(base.glob(pattern)))
    result = []
    seen = set()
    for path in paths:
        try:
            if not (path / "name").read_text().strip().lower().startswith("package"):
                continue
            resolved = path.resolve()
            if resolved not in seen:
                seen.add(resolved)
                result.append(path)
        except OSError:
            continue
    return result


def read_energy(path: Path) -> int:
    try:
        return int(path.read_text().strip())
    except PermissionError:
        # Only attempt a fixed, read-only command using existing sudo permission.
        # Never prompt for credentials from the desktop.
        sudo = shutil.which("sudo")
        if sudo:
            value = output([sudo, "-n", "--", "/usr/bin/cat", str(path)], timeout=1.0)
            if value is not None:
                return int(value)
        raise


def read_rapl() -> dict[str, Any]:
    status = "missing"
    denied_path = None
    for directory in rapl_candidates():
        energy_path = directory / "energy_uj"
        try:
            energy = read_energy(energy_path)
            maximum = read_energy(directory / "max_energy_range_uj")
            if maximum <= 0 or not 0 <= energy <= maximum:
                raise ValueError("Invalid RAPL counter")
        except PermissionError:
            status = "permission"
            denied_path = denied_path or str(energy_path)
            continue
        except (OSError, ValueError):
            if status != "permission":
                status = "error"
            continue

        now = time.monotonic()
        identity = str(directory.resolve())
        watts = None
        try:
            previous = json.loads(RAPL_SAMPLE.read_text())
            if previous.get("source") == identity:
                elapsed = now - float(previous["time"])
                delta = energy - int(previous["energy"])
                if delta < 0:
                    delta += maximum
                if 0.25 <= elapsed <= 30 and 0 <= delta <= maximum:
                    watts = round(delta / 1_000_000 / elapsed, 2)
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            pass

        temporary = None
        try:
            CACHE_DIR.mkdir(parents=True, exist_ok=True)
            with tempfile.NamedTemporaryFile(mode="w", dir=CACHE_DIR, delete=False) as handle:
                temporary = Path(handle.name)
                json.dump({"source": identity, "energy": energy, "time": now}, handle)
            temporary.replace(RAPL_SAMPLE)
        except OSError:
            if temporary is not None:
                temporary.unlink(missing_ok=True)
            return {"watts": None, "status": "error", "source": "Intel RAPL", "path": str(energy_path)}
        return {"watts": watts, "status": "ok" if watts is not None else "sampling",
                "source": "Package RAPL", "path": str(energy_path)}
    return {"watts": None, "status": status, "path": denied_path, "source": "Package RAPL"}


def read_gpu() -> dict[str, Any] | None:
    result = output(
        [
            "nvidia-smi",
            "--query-gpu=power.draw,temperature.gpu,memory.used,memory.total,utilization.gpu",
            "--format=csv,noheader,nounits",
        ],
        timeout=3.0,
    )
    if not result:
        return None

    try:
        row = next(csv.reader([result.splitlines()[0]], skipinitialspace=True))
        return {
            "watts": float(row[0]),
            "temperature": int(float(row[1])),
            "memory_used": int(row[2]),
            "memory_total": int(row[3]),
            "utilization": float(row[4]) if len(row) > 4 and row[4].strip().isdigit() else None,
        }
    except (ValueError, IndexError, StopIteration):
        return None


def read_network() -> dict[str, Any]:
    result = output(["ip", "-j", "-4", "addr", "show"], timeout=1.5)
    interfaces: list[dict[str, Any]] = []
    tun0 = ""
    readable = False

    if result:
        try:
            payload = json.loads(result)
            if not isinstance(payload, list):
                raise ValueError("Invalid address response")
            for interface in payload:
                name = str(interface.get("ifname", ""))
                if not name or name == "lo":
                    continue

                state = str(interface.get("operstate", "unknown")).lower()
                flags = interface.get("flags")
                if state == "down" or (flags is not None and "UP" not in flags):
                    continue
                addresses = [
                    f"{entry['local']}/{entry['prefixlen']}"
                    for entry in interface.get("addr_info", [])
                    if entry.get("family") == "inet" and entry.get("local")
                ]
                if not addresses:
                    continue

                is_vpn = name.startswith(("tun", "tap", "wg"))
                is_virtual = name.startswith(("virbr", "podman", "veth", "docker"))
                interfaces.append(
                    {
                        "name": name,
                        "addresses": addresses,
                        "vpn": is_vpn,
                        "virtual": is_virtual,
                        "state": state,
                    }
                )
                if name == "tun0":
                    tun0 = addresses[0].split("/")[0]
            readable = True
        except (ValueError, TypeError, KeyError, AttributeError):
            interfaces = []
            tun0 = ""

    interfaces.sort(key=lambda item: (not item["vpn"], item["name"]))
    return {"interfaces": interfaces, "tun0": tun0, "readable": readable}


def read_htb() -> dict[str, str]:
    def read_value(filename: str) -> str:
        try:
            value = (HTB_DIR / filename).read_text().strip().splitlines()[0]
            # Keep the field safe and useful for display/copy.
            return value[:128]
        except (OSError, IndexError):
            return ""

    def read_ip(filename: str) -> str:
        value = read_value(filename)
        try:
            return str(ipaddress.ip_address(value))
        except ValueError:
            return ""

    return {
        "local": read_ip("local"),
        "target": read_ip("target"),
        "hostname": read_value("hostname") or read_value("target-name"),
    }


def format_nft(value: Any) -> str:
    """Render common nft JSON expressions without changing their meaning."""
    if value is None:
        return ""
    if isinstance(value, list):
        return "{ " + ", ".join(format_nft(v) for v in value) + " }"
    if not isinstance(value, dict):
        return str(value)
    if len(value) != 1:
        return json.dumps(value, ensure_ascii=False, separators=(",", ":"))
    key, arg = next(iter(value.items()))
    if key == "match" and isinstance(arg, dict):
        return f"{format_nft(arg.get('left'))} {arg.get('op', '')} {format_nft(arg.get('right'))}"
    if key == "payload" and isinstance(arg, dict) and "protocol" in arg:
        return f"{arg['protocol']} {arg.get('field', '')}"
    if key in ("meta", "ct", "rt", "socket", "fib") and isinstance(arg, dict) and "key" in arg:
        return f"{key} {arg['key']}"
    if key == "prefix" and isinstance(arg, dict):
        return f"{arg.get('addr')}/{arg.get('len')}"
    if key == "range" and isinstance(arg, list):
        return "–".join(format_nft(v) for v in arg)
    if key in ("set", "concat") and isinstance(arg, list):
        return format_nft(arg) if key == "set" else " . ".join(format_nft(v) for v in arg)
    if key in ("accept", "drop", "return", "continue", "reject"):
        return key + (" " + json.dumps(arg, ensure_ascii=False) if arg else "")
    if key in ("jump", "goto") and isinstance(arg, dict):
        return f"{key} {arg.get('target', '')}"
    if key in ("dnat", "snat", "redirect", "masquerade"):
        if not arg:
            return key
        if isinstance(arg, dict):
            parts = [format_nft(arg.get("addr")), format_nft(arg.get("port"))]
            target = " : ".join(v for v in parts if v)
            extra = {k: v for k, v in arg.items() if k not in ("addr", "port")}
            return key + (" to " + target if target else "") + (" " + json.dumps(extra, ensure_ascii=False) if extra else "")
    if key == "counter":
        return "counter"
    return key + (" " + json.dumps(arg, ensure_ascii=False, separators=(",", ":")) if arg is not None else "")


def describe_nft_rule(rule: dict[str, Any]) -> dict[str, Any]:
    expressions = rule.get("expr", [])
    if not isinstance(expressions, list):
        expressions = []
    kinds = []
    targets = []
    conditions = []
    statements = []
    for expr in expressions:
        if not isinstance(expr, dict):
            statements.append(format_nft(expr))
            continue
        if "match" in expr:
            conditions.append(format_nft(expr))
            continue
        statements.append(format_nft(expr))
        for key in ("accept", "drop", "reject", "dnat", "snat", "redirect", "masquerade", "jump", "goto", "return", "vmap", "queue", "continue"):
            if key in expr:
                kinds.append(key)
                if key in ("jump", "goto") and isinstance(expr[key], dict):
                    target = expr[key].get("target")
                    if isinstance(target, str):
                        targets.append(target)
    return {
        "handle": rule.get("handle"),
        "comment": rule.get("comment", ""),
        "kind": " / ".join(kinds) if kinds else "observe / other",
        "conditions": conditions,
        "statements": statements,
        "targets": targets,
        "raw": expressions,
    }


def stable_nft(value: Any) -> Any:
    """Retain rules/sets/chain definitions but ignore live counter values."""
    if isinstance(value, dict):
        result = {}
        for key, item in value.items():
            if key == "counter" and isinstance(item, dict):
                result[key] = {k: stable_nft(v) for k, v in item.items() if k not in ("packets", "bytes")}
            elif key == "expires":
                continue
            else:
                result[key] = stable_nft(item)
        return result
    if isinstance(value, list):
        return [stable_nft(item) for item in value]
    return value


def parse_firewall_ruleset(payload: dict[str, Any]) -> dict[str, Any]:
    """Describe installed hooks and direct rule counts; never infer packet verdicts."""
    entries = payload.get("nftables")
    if not isinstance(entries, list):
        raise ValueError("Invalid nftables response")

    tables = set()
    chains = {}
    counts = {}
    rule_details = {}
    loaded = False
    rule_count = 0

    for entry in entries:
        if not isinstance(entry, dict):
            continue
        loaded |= any(key in entry for key in ("table", "chain", "rule", "set", "map"))
        table = entry.get("table")
        if isinstance(table, dict):
            tables.add((table.get("family"), table.get("name")))
        chain = entry.get("chain")
        if isinstance(chain, dict):
            key = (chain.get("family"), chain.get("table"), chain.get("name"))
            chains[key] = chain
        rule = entry.get("rule")
        if isinstance(rule, dict):
            key = (rule.get("family"), rule.get("table"), rule.get("chain"))
            counts[key] = counts.get(key, 0) + 1
            rule_count += 1
            rule_details.setdefault(key, []).append(describe_nft_rule(rule))

    hooks = {}
    base_count = 0
    for key, chain in chains.items():
        hook = chain.get("hook")
        if not isinstance(hook, str) or not hook:
            continue
        base_count += 1
        item = hooks.setdefault(hook, {"hook": hook, "chains": 0, "rules": 0, "policies": set()})
        item["chains"] += 1
        item["rules"] += counts.get(key, 0)
        if chain.get("policy"):
            item["policies"].add(str(chain["policy"]).upper())

    policies = {}
    graph = []
    for hook, item in sorted(hooks.items()):
        values = item.pop("policies")
        policy = next(iter(values)) if len(values) == 1 else "MULTIPLE" if values else ""
        policies[hook] = policy
        graph.append({**item, "policy": policy})

    details = [
        {"family": key[0], "table": key[1], "name": key[2],
         "hook": chain.get("hook", ""), "type": chain.get("type", ""),
         "priority": chain.get("prio"), "policy": chain.get("policy", ""),
         "rules": rule_details.get(key, [])}
        for key, chain in chains.items()
    ]

    return {
        "chains": details,
        "signature": hashlib.sha256(json.dumps(stable_nft([e for e in entries if isinstance(e, dict) and "metainfo" not in e]), sort_keys=True).encode()).hexdigest(),
        "readable": True,
        "loaded": loaded,
        "active": base_count > 0,
        "table_count": len(tables),
        "base_chain_count": base_count,
        "rule_count": rule_count,
        "policies": policies,
        "hooks": graph,
    }


def read_firewall() -> dict[str, Any]:
    # The kernel ruleset can remain active independently of nftables.service.
    # A permission error is unknown, never inactive.
    service_result = run(["systemctl", "is-active", "nftables.service"], timeout=1.5)
    service = service_result.stdout.strip() if service_result and service_result.stdout.strip() else "unknown"
    state = {"service": service, "readable": False, "loaded": None,
             "active": None, "policies": {}, "hooks": [], "error": "Ruleset unavailable"}
    nft = shutil.which("nft")
    if not nft:
        return {**state, "error": "nft executable not found"}

    # Try a normal read first; optionally use an existing narrow sudo permission.
    # -n ensures that the desktop never requests a password or hangs.
    args = [nft, "-j", "list", "ruleset"]
    result = run(args, timeout=2.5)
    if result is None or result.returncode != 0:
        sudo = shutil.which("sudo")
        if sudo:
            result = run([sudo, "-n", "--", *args], timeout=2.5)
    if result is None or result.returncode != 0:
        return {**state, "error": "Kernel ruleset not readable"}

    try:
        return {"service": service, **parse_firewall_ruleset(json.loads(result.stdout))}
    except (ValueError, TypeError, AttributeError):
        return {**state, "error": "Invalid nftables JSON"}


def read_containers() -> list[dict[str, str]] | None:
    result = output(["podman", "ps", "-a", "--format", "json"], timeout=3.5)
    if result is None:
        return None

    try:
        payload = json.loads(result)
        if isinstance(payload, dict):
            payload = payload.get("Containers", payload.get("containers", []))

        containers: list[dict[str, str]] = []
        for item in payload:
            if not isinstance(item, dict):
                continue
            raw_names = item.get("Names", item.get("Name", ""))
            if isinstance(raw_names, list):
                name = str(raw_names[0]) if raw_names else ""
            else:
                name = str(raw_names)
            if not name:
                continue
            containers.append(
                {
                    "name": name,
                    "id": str(item.get("Id", item.get("ID", "")))[:12],
                    "image": str(item.get("Image", "")),
                    "state": str(item.get("State", item.get("Status", "unknown"))).lower(),
                }
            )
        return containers
    except (ValueError, TypeError):
        return None


VM_URIS = ("qemu:///system", "qemu:///session")


def read_vms() -> tuple[list[dict[str, str]], dict[str, str]]:
    """Inspect both local libvirt connections without requiring root."""
    vms: list[dict[str, str]] = []
    status: dict[str, str] = {}
    for uri in VM_URIS:
        result = run(["virsh", "-c", uri, "list", "--all"], timeout=3.5)
        if result is None:
            status[uri] = "Unavailable or timed out"
            continue
        if result.returncode != 0:
            status[uri] = result.stderr.strip()[:300] or "Connection failed"
            continue
        status[uri] = "ok"
        for line in result.stdout.splitlines():
            parts = line.split(maxsplit=2)
            if len(parts) != 3 or not (parts[0] == "-" or parts[0].isdigit()):
                continue
            vms.append({"name": parts[1], "state": parts[2].lower(), "uri": uri})
    return vms, status


def read_resources() -> dict[str, Any]:
    result: dict[str, Any] = {"monotonic": time.monotonic(), "cpu_total": None,
                              "cpu_idle": None, "memory_percent": None,
                              "rx_bytes": None, "tx_bytes": None}
    try:
        fields = [int(x) for x in Path("/proc/stat").read_text().splitlines()[0].split()[1:9]]
        result["cpu_total"] = sum(fields)
        result["cpu_idle"] = fields[3] + fields[4]
    except (OSError, ValueError, IndexError):
        pass
    try:
        mem = {line.split(":")[0]: int(line.split()[1])
               for line in Path("/proc/meminfo").read_text().splitlines()}
        result["memory_percent"] = 100 * (1 - mem["MemAvailable"] / mem["MemTotal"])
    except (OSError, ValueError, KeyError, IndexError, ZeroDivisionError):
        pass
    try:
        # Keep each interface separate so interface churn never looks like traffic.
        interfaces = {}
        for line in Path("/proc/net/dev").read_text().splitlines()[2:]:
            name, values = line.split(":", 1)
            name = name.strip()
            if name == "lo":
                continue
            fields = values.split()
            interfaces[name] = {"rx": int(fields[0]), "tx": int(fields[8])}
        result["net_counters"] = interfaces
    except (OSError, ValueError, IndexError):
        pass
    return result


def snapshot() -> dict[str, Any]:
    network = read_network()
    htb = read_htb()
    # The htb-watch local file is the same local tunnel address shown by
    # the existing HtbStatus component. Prefer the actual tun0 interface
    # when it is present, but retain the state-file value as a fallback.
    network["tun0"] = network["tun0"] or htb["local"]

    vms, vm_connections = read_vms()
    return {
        "timestamp": time.time(),
        "resources": read_resources(),
        "cpu": read_rapl(),
        "gpu": read_gpu(),
        "network": network,
        "firewall": read_firewall(),
        "htb": htb,
        "containers": read_containers() or [],
        "vms": vms,
        "vm_connections": vm_connections,
    }


def valid_resource_name(name: str) -> bool:
    return bool(re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}", name))


def action(kind: str, operation: str, name: str, uri: str = "") -> dict[str, Any]:
    if not valid_resource_name(name):
        raise ValueError("Invalid resource name")

    if operation not in ("start", "stop", "restart"):
        raise ValueError("Invalid operation")

    if kind == "container":
        args = ["podman", operation, name]
    elif kind == "vm":
        verb = {"start": "start", "stop": "shutdown", "restart": "reboot"}[operation]
        if uri not in VM_URIS:
            raise ValueError("Invalid or missing libvirt connection")
        args = ["virsh", "-c", uri, verb, name]
    else:
        raise ValueError("Invalid resource type")

    result = run(args, timeout=30.0)
    if result is None:
        return {"ok": False, "message": "Command unavailable or timed out"}

    message = result.stdout.strip() or result.stderr.strip()
    if not message:
        message = "Action completed" if result.returncode == 0 else f"Exit code {result.returncode}"
    return {"ok": result.returncode == 0, "message": message}


def main() -> int:
    args = sys.argv[1:]

    if args == ["init-scratchpad"]:
        scratchpad = HOME / ".local/share/quickshell/scratchpad.md"
        scratchpad.parent.mkdir(parents=True, exist_ok=True)
        scratchpad.touch(exist_ok=True)
        result: dict[str, Any] = {"ok": True, "path": str(scratchpad)}
    elif args == ["history"]:
        result = {"resources": read_resources()}
    elif args == ["gpu-history"]:
        # Independent from /proc sampling so a slow driver never stalls the graphs.
        result = {"gpu": read_gpu()}
    elif not args or args == ["snapshot"]:
        result: dict[str, Any] = snapshot()
    elif len(args) in (4, 5) and args[0] == "action":
        result = action(*args[1:])
    else:
        raise ValueError("Usage: controlcenter.py [snapshot | action KIND OPERATION NAME [URI]]")

    print(json.dumps(result, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as error:  # Keep stdout JSON-only for the QML collector.
        print(json.dumps({"error": str(error)}))
        sys.exit(1)
