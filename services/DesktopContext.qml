pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.State

Singleton {
    id: root
    property string requestedMode: "auto"
    property bool labConnected: false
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

    function refresh(): void {
        if (poll.running)
            return;
        poll.exec(["python3", helper, "poll", effectiveMode, JSON.stringify(Quickshell.screens.map(s => s.name))]);
    }

    Component.onCompleted: Qt.callLater(root.refresh)
    onEffectiveModeChanged: Qt.callLater(root.refresh)
    Timer {
        interval: root.effectiveMode === "gaming" ? 60000 : 15000
        repeat: true
        running: true
        onTriggered: root.refresh()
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
                    if (typeof value.lab_connected === "boolean")
                        root.labConnected = value.lab_connected;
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
        function refresh(): void { root.refresh(); }
    }
}
