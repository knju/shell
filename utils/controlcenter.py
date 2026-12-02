#!/usr/bin/env python3
"""On-demand telemetry and lab actions for the Caelestia Control Center."""

from __future__ import annotations

import csv
import ctypes
import ipaddress
import json
import os
import re
import signal
import subprocess
import sys
import time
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


def read_rapl() -> dict[str, Any]:
    try:
        energy = int((RAPL_DIR / "energy_uj").read_text().strip())
        maximum = int((RAPL_DIR / "max_energy_range_uj").read_text().strip())
        now = time.monotonic()
        previous: dict[str, Any] | None = None

        try:
            previous = json.loads(RAPL_SAMPLE.read_text())
        except (OSError, ValueError, TypeError):
            pass

        watts: float | None = None
        if previous is not None:
            elapsed = now - float(previous["time"])
            delta = energy - int(previous["energy"])
            if delta < 0:
                delta += maximum
            if 0.25 <= elapsed <= 30 and delta >= 0:
                watts = round(delta / 1_000_000 / elapsed, 2)

        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        temporary = RAPL_SAMPLE.with_suffix(".tmp")
        temporary.write_text(json.dumps({"energy": energy, "time": now}))
        temporary.replace(RAPL_SAMPLE)
        return {"watts": watts}
    except (OSError, ValueError, KeyError, TypeError):
        return {"watts": None}


def read_gpu() -> dict[str, Any] | None:
    result = output(
        [
            "nvidia-smi",
            "--query-gpu=power.draw,temperature.gpu,memory.used,memory.total",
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
        }
    except (ValueError, IndexError, StopIteration):
        return None


def read_network() -> dict[str, Any]:
    result = output(["ip", "-j", "-4", "addr", "show"], timeout=1.5)
    interfaces: list[dict[str, Any]] = []
    tun0 = ""

    if result:
        try:
            for interface in json.loads(result):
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
        except (ValueError, TypeError, KeyError):
            interfaces = []

    interfaces.sort(key=lambda item: (not item["vpn"], item["name"]))
    return {"interfaces": interfaces, "tun0": tun0}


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


def read_firewall() -> dict[str, Any]:
    # systemctl is-active uses a non-zero exit status for "inactive", while
    # still returning the state on stdout. Preserve that useful result.
    service_result = run(["systemctl", "is-active", "nftables.service"], timeout=1.5)
    service = (
        service_result.stdout.strip()
        if service_result is not None and service_result.stdout.strip()
        else "unknown"
    )
    ruleset = output(["nft", "-j", "list", "ruleset"], timeout=2.5)

    policy_values: dict[str, set[str]] = {}
    policies: dict[str, str] = {}
    loaded = False
    active = False
    readable = False

    if ruleset is not None:
        try:
            payload = json.loads(ruleset)
            entries = payload.get("nftables", [])
            readable = True
            loaded = any(
                any(key in entry for key in ("table", "chain", "rule", "set"))
                for entry in entries
                if isinstance(entry, dict)
            )

            for entry in entries:
                chain = entry.get("chain") if isinstance(entry, dict) else None
                if not isinstance(chain, dict):
                    continue
                hook = chain.get("hook")
                if hook in ("input", "output"):
                    active = True
                    policy = chain.get("policy")
                    if policy:
                        policy_values.setdefault(hook, set()).add(str(policy).upper())
        except (ValueError, TypeError, AttributeError):
            readable = False

    policies = {
        hook: next(iter(values)) if len(values) == 1 else "MULTIPLE"
        for hook, values in policy_values.items()
    }

    return {
        "service": service,
        "readable": readable,
        "loaded": loaded,
        "active": active,
        "policies": policies,
    }


def read_containers() -> list[dict[str, str]]:
    result = output(["podman", "ps", "-a", "--format", "json"], timeout=3.5)
    if result is None:
        return []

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
        return []


def read_vms() -> list[dict[str, str]]:
    result = output(["virsh", "list", "--all"], timeout=3.5)
    if result is None:
        return []

    vms: list[dict[str, str]] = []
    for line in result.splitlines():
        parts = line.split(maxsplit=2)
        if len(parts) != 3 or parts[0].lower() == "id":
            continue
        if not (parts[0] == "-" or parts[0].isdigit()):
            continue
        vms.append({"name": parts[1], "state": parts[2].lower()})
    return vms


def snapshot() -> dict[str, Any]:
    network = read_network()
    htb = read_htb()
    # The htb-watch local file is the same local tunnel address shown by
    # the existing HtbStatus component. Prefer the actual tun0 interface
    # when it is present, but retain the state-file value as a fallback.
    network["tun0"] = network["tun0"] or htb["local"]

    return {
        "timestamp": time.time(),
        "cpu": read_rapl(),
        "gpu": read_gpu(),
        "network": network,
        "firewall": read_firewall(),
        "htb": htb,
        "containers": read_containers(),
        "vms": read_vms(),
    }


def valid_resource_name(name: str) -> bool:
    return bool(re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}", name))


def action(kind: str, operation: str, name: str) -> dict[str, Any]:
    if not valid_resource_name(name):
        raise ValueError("Invalid resource name")

    if operation not in ("start", "stop", "restart"):
        raise ValueError("Invalid operation")

    if kind == "container":
        args = ["podman", operation, name]
    elif kind == "vm":
        verb = {"start": "start", "stop": "shutdown", "restart": "reboot"}[operation]
        args = ["virsh", verb, name]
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
    elif not args or args == ["snapshot"]:
        result: dict[str, Any] = snapshot()
    elif len(args) == 4 and args[0] == "action":
        result = action(args[1], args[2], args[3])
    else:
        raise ValueError("Usage: controlcenter.py [snapshot | action KIND OPERATION NAME]")

    print(json.dumps(result, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as error:  # Keep stdout JSON-only for the QML collector.
        print(json.dumps({"error": str(error)}))
        sys.exit(1)
