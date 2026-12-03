# Desktop context

The fullscreen Control Center keeps its existing cards. Its header adds a mode selector, Activity and Network overlays. Clicking a network interface opens Network with that interface selected; sockets remain system-wide. Escape dismisses the overlay first.

## Modes
- Automatic (default on shell start): gaming when Caelestia game mode is active, otherwise lab when an addressed tun0 interface exists, otherwise default. This is a local interface heuristic, not a verification of HTB connectivity.
- Default: existing desktop.
- Lab: lab indicator on the bar with a shortcut to Control Center.
- Focus: DND and a reduced bar (logo, active window, tray and HTB entry hidden).
- Gaming: existing Caelestia game mode, reduced bar and slower event polling.
- On leaving a manually selected profile, the shell attempts to restore the DND/game-mode settings it applied; a manual override is not forcibly reversed. Profiles are session-scoped, not saved across a fresh shell launch.

IPC: `qs -c caelestia ipc call desktopContext mode`, `qs -c caelestia ipc call desktopContext setMode focus` (also auto/default/lab/gaming), and `qs -c caelestia ipc call desktopContext refresh`.

## Journal
The local JSON file is `$XDG_STATE_HOME/caelestia/desktop-context.json` (default `~/.local/state/caelestia/desktop-context.json`). It is written atomically with a private temporary file, holds up to 250 events, and records differences in observed state. Normal polling is every 15 seconds, gaming every 60 seconds; slow commands may make the effective interval longer. Changes occurring and reversing between polls can be missed. First successful resource observations establish a baseline. Unavailable queries do not imply that VMs, containers or the firewall disappeared. No packet counters or socket lists are written to the journal. Firewall signatures include rule/chain/set definitions, ignoring counter values and expiration countdowns; set membership changes can appear as changes.

## Network
An on-demand read-only snapshot of interfaces, IPv4/IPv6 routes, configured resolvers, listening sockets and established TCP/UDP socket information. The resolver test looks up example.com using the local system resolver only when the inspector is opened or refreshed. It does not scan remote hosts. Per-interface rates reuse the existing live /proc/net/dev sample. Process visibility depends on OS permissions. Existing nftables permissions are reused, and no new sudo permissions are required. The inspector does not change firewall or networking settings.

## Tests
Run `python3 -m unittest discover -s tests -p test_desktop_context.py` from the repository root. QML and integration testing require a running Caelestia desktop.
