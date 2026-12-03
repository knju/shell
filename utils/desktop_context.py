#!/usr/bin/env python3
"""Local desktop events and on-demand network diagnostics."""
from __future__ import annotations

import fcntl
import json
import os
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

import controlcenter as cc

STATE = Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local/state"))) / "caelestia" / "desktop-context.json"
LIMIT = 250


def fingerprint(firewall: dict) -> str | None:
    return firewall.get("signature") if firewall.get("readable") else None


def load_state() -> dict:
    try:
        value = json.loads(STATE.read_text())
        if isinstance(value, dict):
            return value
    except (OSError, ValueError):
        pass
    return {}


def save_state(value: dict) -> None:
    STATE.parent.mkdir(parents=True, exist_ok=True)
    name = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", dir=STATE.parent, delete=False) as handle:
            name = Path(handle.name)
            json.dump(value, handle, separators=(",", ":"))
        name.replace(STATE)
    finally:
        if name is not None:
            name.unlink(missing_ok=True)


def poll(mode: str, monitors: list[str]) -> dict:
    STATE.parent.mkdir(parents=True, exist_ok=True)
    with STATE.with_suffix(".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        return poll_locked(mode, monitors)


def poll_locked(mode: str, monitors: list[str]) -> dict:
    state = load_state()
    previous = state.get("previous", {})
    events = state.get("events", [])
    alerts = []
    boot = Path("/proc/sys/kernel/random/boot_id").read_text().strip()

    def event(kind: str, title: str, detail: str = "") -> None:
        events.insert(0, {"time": int(time.time() * 1000), "kind": kind, "title": title, "detail": detail})

    def alert(kind: str, title: str, detail: str = "") -> None:
        alerts.append({"kind": kind, "title": title, "detail": detail})

    if previous.get("boot") != boot:
        previous = {}
        event("system", "System session initialized")

    current = {**previous, "boot": boot}

    def change(key: str, value: Any, kind: str, title: str, detail: str = "") -> None:
        if key in previous and previous[key] != value:
            event(kind, title, detail)
        current[key] = value

    def resources(key: str, items: list[dict], identity, kind: str) -> None:
        values = {identity(item): item["state"] for item in items}
        old = previous.get(key)
        if isinstance(old, dict):
            for name, status in values.items():
                if name not in old:
                    event(kind, "Resource discovered", f"{name} · {status}")
                elif old[name] != status:
                    event(kind, "State changed", f"{name} · {old[name]} → {status}")
                    if old[name] == "running" and status in ("shut off", "crashed", "exited", "stopped", "dead"):
                        alert(kind, "VM stopped" if kind == "vm" else "Container stopped", f"{name} · {status}")
            for name in old.keys() - values.keys():
                event(kind, "Resource removed", name)
                if old[name] == "running":
                    alert(kind, "Running resource no longer listed", name)
        current[key] = values

    change("mode", mode, "mode", "Desktop mode changed", mode)
    change("monitors", sorted(monitors), "display", "Display configuration changed", ", ".join(sorted(monitors)))
    network = cc.read_network()
    lab = None
    if network.get("readable"):
        vpn = sorted(i["name"] for i in network["interfaces"] if i["vpn"])
        lab = "tun0" in vpn
        change("vpn", vpn, "network", "VPN interfaces changed", ", ".join(vpn) or "No active tunnel")
        names = sorted(i["name"] for i in network["interfaces"])
        change("interfaces", names, "network", "Network interfaces changed", ", ".join(names))
    firewall = cc.read_firewall()
    digest = fingerprint(firewall)
    if digest is not None:
        if "firewall" in previous and previous["firewall"] != digest:
            alert("firewall", "Firewall rules changed", f"{firewall.get('rule_count', 0)} rules · inspect ruleset")
        change("firewall", digest, "firewall", "Firewall rules changed", f"{firewall.get('rule_count', 0)} rules")
    containers = cc.read_containers()
    if containers is not None:
        resources("containers", containers, lambda i: i["name"], "container")
    vms, connections = cc.read_vms()
    for uri, status in connections.items():
        if status == "ok":
            resources("vms:" + uri, [vm for vm in vms if vm["uri"] == uri], lambda i: i["name"], "vm")
    events = events[:LIMIT]
    save_state({"previous": current, "events": events})
    return {"events": events, "lab_connected": lab, "alerts": alerts,
            "infrastructure": {
                "firewall_readable": bool(firewall.get("readable")),
                "firewall_hooked": firewall.get("active") if firewall.get("readable") else None,
                "firewall_rules": firewall.get("rule_count"),
                "containers_known": containers is not None,
                "containers_running": sum(c["state"] == "running" for c in containers or []),
                "vm_connections": connections,
                "vms_running": sum(v["state"] == "running" for v in vms),
                "vms": vms, "containers": containers or [],
            }}


def tunnel_snapshot() -> dict:
    network = cc.read_network()
    tunnel = next((i for i in network["interfaces"] if i["name"] == "tun0"), None)
    counters = None
    if tunnel:
        try:
            path = Path("/sys/class/net/tun0/statistics")
            counters = {"rx": int((path / "rx_bytes").read_text()),
                        "tx": int((path / "tx_bytes").read_text()),
                        "ifindex": int(Path("/sys/class/net/tun0/ifindex").read_text())}
        except (OSError, ValueError):
            pass
    return {"known": bool(network.get("readable")), "connected": bool(tunnel),
            "addresses": tunnel["addresses"] if tunnel else [],
            "target": cc.read_htb().get("target", ""),
            "counters": counters, "monotonic": time.monotonic()}


def command_json(args: list[str]) -> list | None:
    result = cc.output(args, timeout=2.5)
    try:
        value = json.loads(result) if result is not None else None
        return value if isinstance(value, list) else None
    except ValueError:
        return None


def sockets(args: list[str]) -> list[dict] | None:
    result = cc.output(args, timeout=2.5)
    if result is None:
        return None
    rows = []
    for line in result.splitlines():
        fields = line.split(maxsplit=6)
        if len(fields) >= 6:
            rows.append({"protocol": fields[0], "state": fields[1], "local": fields[4],
                         "peer": fields[5], "process": fields[6] if len(fields) > 6 else ""})
    return rows


def network_details() -> dict:
    dns = []
    try:
        for line in Path("/etc/resolv.conf").read_text().splitlines():
            if line.startswith("nameserver "):
                dns.append(line.split()[1])
    except (OSError, IndexError):
        pass
    # Explicit, on-demand DNS lookup; no pinging or scanning remote hosts.
    resolved = cc.run(["getent", "ahosts", "example.com"], timeout=4.0)
    connections = sockets(["ss", "-H", "-tunp"])
    return {
        "network": cc.read_network(),
        "routes": command_json(["ip", "-j", "route", "show", "table", "all"]),
        "routes6": command_json(["ip", "-j", "-6", "route", "show", "table", "all"]),
        "dns": dns,
        "dns_status": "Resolved example.com" if resolved and resolved.returncode == 0 else "Lookup failed or timed out",
        "listeners": sockets(["ss", "-H", "-lntup"]),
        "connections": [row for row in connections if row["state"].upper() == "ESTAB"] if connections is not None else None,
    }


def main() -> None:
    args = sys.argv[1:]
    if len(args) == 3 and args[0] == "poll":
        value = poll(args[1], json.loads(args[2]))
    elif args == ["tunnel"]:
        value = tunnel_snapshot()
    elif args == ["network"]:
        value = network_details()
    else:
        raise ValueError("Invalid command")
    print(json.dumps(value, separators=(",", ":")))


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(json.dumps({"error": str(error)}))
        sys.exit(1)
