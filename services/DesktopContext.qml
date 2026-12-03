pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.State
import Caelestia
import Caelestia.Services

Singleton {
    id: root
    property string requestedMode: "auto"
    property bool labConnected: false
    property bool tunnelKnown: false
    property bool tunnelLost: false
    property var tunnel: ({})
    property var previousTunnel: null
    property var tunnelRates: ({})
    property var infrastructure: ({})
    property var alerts: []
    property bool pollReady: false
    property string pollMode: ""
    property int labWorkspace: 0
    readonly property bool labVisible: effectiveMode === "lab" || alerts.length > 0
    readonly property int runningVms: infrastructure.vms_running ?? 0
    readonly property int runningContainers: infrastructure.containers_running ?? 0
    readonly property bool vmKnown: Object.values(infrastructure.vm_connections || {}).some(v => v === "ok")
    readonly property bool vmPartial: vmKnown && Object.values(infrastructure.vm_connections || {}).some(v => v !== "ok")
    property var events: []
    property string journalError: ""
    property bool ownsDnd: false
    property bool previousDnd: false
    property bool ownsGame: false
    property bool previousGame: false
    readonly property string effectiveMode: requestedMode === "auto" ? (RuntimeState.gameMode ? "gaming" : (labConnected || tunnelLost) ? "lab" : "default") : requestedMode
    readonly property bool minimalBar: effectiveMode === "focus" || effectiveMode === "gaming"
    readonly property string helper: Quickshell.shellPath("utils/desktop_context.py")

    function setMode(mode: string): string {
        if (!["auto", "default", "lab", "focus", "gaming"].includes(mode))
            return "Invalid mode";
        if (mode === requestedMode && !(mode === "auto" && tunnelLost))
            return effectiveMode;
        tunnelLost = false;
        if (ownsDnd && PersistentState.doNotDisturb)
            PersistentState.doNotDisturb = previousDnd;
        if (ownsGame && RuntimeState.gameMode)
            RuntimeState.gameMode = previousGame;
        ownsDnd = false;
        ownsGame = false;
        requestedMode = mode;
        if (mode === "focus") {
            previousDnd = PersistentState.doNotDisturb;
            ownsDnd = true;
            PersistentState.doNotDisturb = true;
        }
        if (mode === "gaming") {
            previousGame = RuntimeState.gameMode;
            ownsGame = true;
            RuntimeState.gameMode = true;
        }
        refresh();
        return effectiveMode;
    }

    // Restore only the settings this profile applied, not unrelated settings.
    Component.onDestruction: {
        if (ownsDnd && PersistentState.doNotDisturb)
            PersistentState.doNotDisturb = previousDnd;
        if (ownsGame && RuntimeState.gameMode)
            RuntimeState.gameMode = previousGame;
    }

    function rate(value): string {
        if (typeof value !== "number" || !Number.isFinite(value))
            return "—";
        return value >= 1048576 ? (value / 1048576).toFixed(1) + "M" : (value / 1024).toFixed(1) + "K";
    }

    function raiseAlert(kind: string, title: string, detail: string): void {
        const item = { kind: kind, title: title, detail: detail, time: Date.now() };
        alerts = [item, ...alerts].slice(0, 20);
        Toaster.toast(title, detail, kind === "network" ? "vpn_key_off" : kind === "firewall" ? "shield" : "computer", Toast.Warning);
    }

    function acknowledge(): void {
        alerts = [];
        if (!labConnected)
            tunnelLost = false;
    }

    function setLabWorkspace(number: int): string {
        if (number < 0 || number > 99)
            return "Workspace must be 0–99";
        labWorkspace = number;
        return number ? "Lab workspace " + number : "Workspace shortcut disabled";
    }

    function refreshTunnel(): void {
        if (tunnelPoll.running)
            return;
        tunnelPoll.exec(["python3", helper, "tunnel"]);
    }

    function acceptTunnel(value): void {
        const old = previousTunnel;
        const wasConnected = labConnected;
        const wasLab = effectiveMode === "lab";
        tunnel = value;
        tunnelKnown = !!value.known;
        if (value.known) {
            const disconnected = wasConnected && !value.connected && wasLab;
            if (disconnected && requestedMode === "auto")
                tunnelLost = true;
            labConnected = !!value.connected;
            if (labConnected)
                tunnelLost = false;
            if (disconnected) {
                raiseAlert("network", "Lab tunnel disconnected", "tun0 lost its IPv4 address. Check the VPN before continuing.");
            }
        }
        tunnelRates = ({});
        if (value.known && value.connected && old?.known && old?.connected && value.counters && old.counters && value.counters.ifindex === old.counters.ifindex) {
            const dt = value.monotonic - old.monotonic;
            if (dt > 0 && value.counters.rx >= old.counters.rx && value.counters.tx >= old.counters.tx)
                tunnelRates = {rx: (value.counters.rx - old.counters.rx) / dt, tx: (value.counters.tx - old.counters.tx) / dt};
        }
        previousTunnel = value;
    }

    function refresh(): void {
        if (poll.running)
            return;
        pollMode = effectiveMode;
        poll.exec(["python3", helper, "poll", pollMode, JSON.stringify(Quickshell.screens.map(s => s.name))]);
    }

    Component.onCompleted: Qt.callLater(() => { root.refreshTunnel(); root.refresh(); })
    onEffectiveModeChanged: Qt.callLater(root.refresh)
    Timer {
        interval: root.effectiveMode === "gaming" ? 60000 : root.effectiveMode === "lab" ? 5000 : 15000
        repeat: true
        running: true
        onTriggered: root.refresh()
    }
    Timer {
        interval: root.effectiveMode === "gaming" ? 15000 : root.effectiveMode === "lab" || root.requestedMode === "auto" ? 2000 : 15000
        repeat: true
        running: true
        onTriggered: root.refreshTunnel()
    }
    Process {
        id: tunnelPoll
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const value = JSON.parse(text);
                    if (value.error) throw new Error(value.error);
                    root.acceptTunnel(value);
                } catch (error) {
                    root.tunnelKnown = false;
                    root.tunnelRates = ({});
                    root.previousTunnel = null;
                }
            }
        }
    }
    Process {
        id: poll
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const value = JSON.parse(text);
                    if (value.error)
                        throw new Error(value.error);
                    root.events = value.events || [];
                    root.infrastructure = value.infrastructure || ({});
                    if (root.pollReady && root.pollMode === "lab" && root.effectiveMode === "lab") {
                        for (const alert of value.alerts || [])
                            root.raiseAlert(alert.kind, alert.title, alert.detail);
                    }
                    root.pollReady = true;
                    root.journalError = "";
                } catch (error) {
                    root.journalError = String(error);
                }
            }
        }
    }
    IpcHandler {
        target: "desktopContext"
        function mode(): string { return root.effectiveMode; }
        function setMode(mode: string): string { return root.setMode(mode); }
        function refresh(): void { root.refreshTunnel(); root.refresh(); }
        function acknowledge(): void { root.acknowledge(); }
        function setLabWorkspace(number: int): string { return root.setLabWorkspace(number); }
    }
}
