# Desktop context

The fullscreen Control Center keeps its existing cards. Its header adds a mode selector, Activity and Network overlays. Clicking a network interface opens Network with that interface selected; sockets remain system-wide. Escape dismisses the overlay first.

## Modes
- Automatic (default on shell start): gaming when Caelestia game mode is active, otherwise lab when an addressed tun0 interface exists, otherwise default. This is a local interface heuristic, not a verification of HTB connectivity.
- Default: existing desktop.
- Lab: dedicated vertical status strip with real tunnel state, RX/TX, firewall status, running VM/container counts and unacknowledged alerts. Existing HTB address indicators remain, and the Lab overlay displays the actual tunnel address and target. Click to open the Lab overlay with details and links to the existing Network and Activity inspectors. The overlay offers an opt-in numeric workspace shortcut; no applications are moved or started automatically.
- Focus: DND and a reduced bar (logo, active window, tray and HTB entry hidden).
- Gaming: existing Caelestia game mode, reduced bar and slower event polling.
- On leaving a manually selected profile, the shell attempts to restore the DND/game-mode settings it applied; a manual override is not forcibly reversed. Profiles are session-scoped, not saved across a fresh shell launch.

IPC: `qs -c caelestia ipc call desktopContext mode`, `qs -c caelestia ipc call desktopContext setMode focus` (also auto/default/lab/gaming), and `qs -c caelestia ipc call desktopContext refresh`.

## Journal
The local JSON file is `$XDG_STATE_HOME/caelestia/desktop-context.json` (default `~/.local/state/caelestia/desktop-context.json`). It is written atomically with a private temporary file, holds up to 250 events, and records differences in observed state. Normal polling is every 15 seconds, Lab every 5 seconds and gaming every 60 seconds; slow commands may make the effective interval longer. Changes occurring and reversing between polls can be missed. First successful resource observations establish a baseline. Unavailable queries do not imply that VMs, containers or the firewall disappeared. No packet counters or socket lists are written to the journal. Firewall signatures include rule/chain/set definitions, ignoring counter values and expiration countdowns; set membership changes can appear as changes.

## Network
An on-demand read-only snapshot of interfaces, IPv4/IPv6 routes, configured resolvers, listening sockets and established TCP/UDP socket information. The resolver test looks up example.com using the local system resolver only when the inspector is opened or refreshed. It does not scan remote hosts. Per-interface rates reuse the existing live /proc/net/dev sample. Process visibility depends on OS permissions. Existing nftables permissions are reused, and no new sudo permissions are required. The inspector does not change firewall or networking settings.

## Tests
Run `python3 -m unittest discover -s tests -p test_desktop_context.py` from the repository root. QML and integration testing require a running Caelestia desktop.

## Lab monitoring
The fast tunnel probe runs every 2 seconds in Automatic/Lab (15 seconds in Gaming and other manually selected modes). It measures real tun0 counters, detects an addressed interface, and uses the existing htb-watch target file. A verified disconnect while in Lab returns to automatic mode selection immediately (normally Default). An unmanaged disconnect creates an informational toast and an in-memory alert. The Lab bar strip disappears; pending alerts remain accessible through the Control Center header and observed changes remain in the journal. Manual Lab can still be selected while offline, but after a connected session ends it returns to Automatic. Interface polling alone cannot distinguish an intentional Ctrl+C from an unexpected disconnect. This does not block or reroute traffic. A failed probe is unknown, not a confirmed disconnect.

In Lab, subsequent observed firewall signature changes, running VM/container stops and disappearance of previously running resources raise warning toasts and appear in the Lab overlay (up to 20 unacknowledged alerts). First journal poll after shell startup does not emit historical warnings. The ordinary persistent journal still records observed changes. Alerts describe observations, not proof of an attack or an unexpected shutdown. No services are started, stopped or reconfigured automatically. The monitor covers all readable local QEMU connections and the current user's Podman instances; incomplete libvirt visibility is labelled.

Optional workspace: set a number from 1–99 in the Lab overlay or with `qs -c caelestia ipc call desktopContext setLabWorkspace 7`. Zero disables the shortcut. Clicking Jump closes the overlay and switches workspace; no window rules or keybinds are installed. This preference and unacknowledged alerts are session-scoped. 

## OpenVPN exit reporting (optional)

Run the wrapper as your normal desktop user:
```sh
bash ~/.config/quickshell/caelestia/utils/htb-vpn --config /path/to/your.ovpn
```
The wrapper invokes `sudo openvpn` in the foreground with the arguments you provide. Do not run the wrapper itself with sudo or use daemonized OpenVPN. It reports a unique run token before launch and the actual exit status afterward through the desktopContext IPC target, and returns that same status to your terminal. It does not change the VPN configuration or store credentials.

A status of 0 suppresses the tunnel-loss toast and alert; a reported nonzero exit associated with a detected disconnect raises a warning. If the interface disappears first, the shell waits up to five seconds for the exit result, without delaying the return to Default. A result received first expires after ten seconds. Unmanaged or missing results retain the informational fallback. A zero status indicates successful shutdown, not necessarily a human-initiated stop; the wrapper is intended for a single foreground tun0 connection. The journal continues to record observed interface changes independently.
