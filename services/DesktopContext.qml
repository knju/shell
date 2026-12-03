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
    property var tunnel: ({})
    property var previousTunnel: null
    property var tunnelRates: ({})
    property string managedVpnRun: ""
    property int managedVpnStatus: -1
    property bool awaitingVpnExit: false
    property var infrastructure: ({})
    property var alerts: []
    property bool pollReady: false
    property string pollMode: ""
    property int labWorkspace: 0
    readonly property bool labVisible: effectiveMode === "lab"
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
    readonly property string effectiveMode: requestedMode === "auto" ? (RuntimeState.gameMode ? "gaming" : labConnected ? "lab" : "default") : requestedMode
    readonly property bool minimalBar: effectiveMode === "focus" || effectiveMode === "gaming"
    readonly property string helper: Quickshell.shellPath("utils/desktop_context.py")

    function setMode(mode: string): string {
        if (!["auto", "default", "lab", "focus", "gaming"].includes(mode))
            return "Invalid mode";
        if (mode === requestedMode)
            return effectiveMode;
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

    function raiseAlert(kind: string, title: string, detail: string, informational = false): void {
        const item = { kind: kind, title: title, detail: detail, time: Date.now() };
        alerts = [item, ...alerts].slice(0, 20);
        Toaster.toast(title, detail, kind === "network" ? "vpn_key_off" : kind === "firewall" ? "shield" : "computer", informational ? Toast.Info : Toast.Warning);
    }

    function acknowledge(): void {
        alerts = [];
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

    // The launching terminal owns the child exit status. A managed wrapper
    // reports it through IPC; interface polling alone cannot infer intent.
    function vpnStarted(token: string): void {
        if (!token.length)
            return;
        if (awaitingVpnExit)
            finishVpnDisconnect();
        vpnResultExpiry.stop();
        managedVpnRun = token;
        managedVpnStatus = -1;
    }

    function vpnExited(token: string, status: int): void {
        if (!managedVpnRun.length || token !== managedVpnRun)
            return;
        managedVpnStatus = status;
        if (awaitingVpnExit)
            finishVpnDisconnect();
        else
            vpnResultExpiry.restart();
    }

    function clearVpnRun(): void {
        vpnResultExpiry.stop();
        managedVpnRun = "";
        managedVpnStatus = -1;
    }

    function finishVpnDisconnect(): void {
        vpnExitWait.stop();
        awaitingVpnExit = false;
        const status = managedVpnStatus;
        clearVpnRun();
        if (status === 0)
            return; // A successful shutdown is not an alert.
        if (status > 0) {
            raiseAlert("network", "Lab VPN exited with an error", "OpenVPN exit status: " + status + ". tun0 no longer has an IPv4 address.");
            return;
        }
        // Unmanaged sessions (or a missing exit report) are not known failures.
        raiseAlert("network", "Lab tunnel disconnected", "tun0 no longer has an IPv4 address; exit status unavailable.", true);
    }

    function reportVpnDisconnect(): void {
        if (managedVpnRun.length && managedVpnStatus < 0) {
            awaitingVpnExit = true;
            vpnExitWait.restart();
        } else {
            finishVpnDisconnect();
        }
    }

    function acceptTunnel(value): void {
        const old = previousTunnel;
        const wasConnected = labConnected;
        const wasLab = effectiveMode === "lab";
        tunnel = value;
        tunnelKnown = !!value.known;
        if (value.known) {
            const disconnected = wasConnected && !value.connected && wasLab;
            labConnected = !!value.connected;
            if (disconnected) {
                // Both automatic Lab and a manually selected Lab session
                // return to automatic selection after a verified disconnect.
                if (requestedMode === "lab")
                    setMode("auto");
                reportVpnDisconnect();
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
    Timer {
        id: vpnExitWait
        interval: 5000
        onTriggered: root.finishVpnDisconnect()
    }
    Timer {
        id: vpnResultExpiry
        interval: 10000
        onTriggered: root.clearVpnRun()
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
        function vpnStarted(token: string): void { root.vpnStarted(token); }
        function vpnExited(token: string, status: int): void { root.vpnExited(token, status); }
        function setLabWorkspace(number: int): string { return root.setLabWorkspace(number); }
    }
}
