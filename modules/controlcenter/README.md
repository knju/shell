# Control Center

This module adds a keyboard-first Control Center to the existing Caelestia/Quickshell shell. It reuses the repository's Colours and Tokens singletons and reads the htb-watch files already consumed by modules/bar/components/HtbStatus.qml.

## Enable

The module is registered in shell.qml and its open state is part of the existing per-screen ScreenState. No separate daemon or QML singleton is required.

A named Caelestia global shortcut is registered as `caelestia:controlcenter`.
Add this to the existing Hyprland configuration:

    bind = SUPER, C, global, caelestia:controlcenter

The IPC target is also available for scripts and can be used as an alternative:

    qs ipc call controlcenter toggle
    qs ipc call controlcenter open
    qs ipc call controlcenter close
    qs ipc call controlcenter refresh

## Files and state

The telemetry helper is utils/controlcenter.py. It is installed with the repository's existing utils directory by CMakeLists.txt.

The scratchpad is stored at:

    ~/.local/share/quickshell/scratchpad.md

On startup, the module creates the parent directory and scratchpad file if they do not already exist. No manual file setup is necessary.

An optional hostname can be read from `$XDG_RUNTIME_DIR/htb-watch/hostname` or `target-name`; the existing IP-only target file remains fully supported.

The htb-watch integration uses:

    $XDG_RUNTIME_DIR/htb-watch/local
    $XDG_RUNTIME_DIR/htb-watch/target

Override the state directory for the Quickshell process with HTB_WATCH_DIR. The RAPL package directory can be overridden with RAPL_PACKAGE_PATH.

## Dependencies

The Control Center expects python, iproute2, wl-clipboard, nvidia-utils, podman and libvirt/virsh for the corresponding features. The command shelf's offline sandbox and line-edited listener snippets additionally use bubblewrap and rlwrap/netcat. nftables status is read without sudo; when the current user cannot read the ruleset, the UI distinguishes the service state from ruleset visibility rather than prompting for privileges.

## Polling and permissions

The telemetry timer runs only while the drawer is open. The Python helper and its subprocesses are bounded by timeouts; the helper sets PR_SET_PDEATHSIG on spawned commands so closing the drawer also terminates an in-flight telemetry child. Container and VM actions are direct argument-vector invocations, not shell-evaluated strings.
