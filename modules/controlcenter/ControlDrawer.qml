pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.services

StyledWindow {
    id: root

    required property var screenState
    readonly property bool opened: screenState ? screenState.controlcenter : false
    readonly property string helperPath: Quickshell.shellPath("utils/controlcenter.py")
    property bool closing: false
    property int generation: 0
    property int requestGeneration: -1
    property bool received: false
    property string detailView: ""
    property string detailInterface: ""
    property string snapshotStatus: "Connecting"
    property var historySample: ({})
    property var gpuHistorySample: null
    property int historyGeneration: -1
    property int gpuGeneration: -1
    property var snapshot: ({
        cpu: { watts: null },
        gpu: null,
        network: { interfaces: [], tun0: "" },
        firewall: { readable: false, service: "unknown", hooks: [] },
        htb: { local: "", target: "", hostname: "" },
        containers: [],
        vms: []
    })

    function refresh(): void {
        if (!opened || snapshotProcess.running)
            return;
        requestGeneration = generation;
        if (!received)
            snapshotStatus = "Connecting";
        snapshotProcess.exec(["python3", helperPath, "snapshot"]);
    }

    function sampleHistory(): void {
        if (!opened || historyProcess.running)
            return;
        historyGeneration = generation;
        historyProcess.exec(["python3", helperPath, "history"]);
    }

    function sampleGpu(): void {
        if (!opened || gpuProcess.running)
            return;
        gpuGeneration = generation;
        gpuProcess.exec(["python3", helperPath, "gpu-history"]);
    }

    function close(): void {
        if (screenState)
            screenState.controlcenter = false;
    }

    name: "controlcenter"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    visible: opened || closing
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Component.onCompleted: {
        if (screenState)
            screenState.controlcenter = false;
    }

    onOpenedChanged: {
        generation++;
        if (opened) {
            detailView = "";
            detailInterface = "";
            hideTimer.stop();
            closing = false;
            Qt.callLater(() => {
                if (opened) {
                    panel.forceActiveFocus();
                    refresh();
                    sampleHistory();
                    sampleGpu();
                }
            });
        } else {
            if (snapshotProcess.running)
                snapshotProcess.running = false;
            if (historyProcess.running)
                historyProcess.running = false;
            if (gpuProcess.running)
                gpuProcess.running = false;
            historySample = ({});
            gpuHistorySample = null;
            closing = true;
            hideTimer.restart();
        }
    }

    Timer {
        id: hideTimer
        interval: 260
        onTriggered: root.closing = false
    }

    Connections {
        target: root.screenState
        function onControlcenterRefreshNonceChanged(): void { root.refresh(); }
        function onControlcenterRequestChanged(): void {
            const request = root.screenState.controlcenterRequest;
            if (root.opened && request.length) {
                root.detailView = request;
                root.screenState.controlcenterRequest = "";
            }
        }
    }

    Process {
        id: snapshotProcess
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.opened || root.requestGeneration !== root.generation)
                    return;
                try {
                    const value = JSON.parse(text);
                    if (value.error)
                        throw new Error(value.error);
                    root.snapshot = value;
                    root.received = true;
                    root.snapshotStatus = "Live";
                } catch (error) {
                    root.snapshotStatus = root.received ? "Stale data" : "Data unavailable";
                    console.warn("Control Center:", error);
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim().length > 0)
                    console.warn("Control Center:", text.trim());
            }
        }
    }

    Timer {
        interval: 2500
        repeat: true
        running: root.opened
        onTriggered: root.refresh()
    }

    Process {
        id: historyProcess
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.opened || root.historyGeneration !== root.generation)
                    return;
                try {
                    const value = JSON.parse(text);
                    if (value.resources)
                        root.historySample = value;
                } catch (error) {
                    console.warn("Control Center history:", error);
                }
            }
        }
    }

    Process {
        id: gpuProcess
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.opened || root.gpuGeneration !== root.generation)
                    return;
                try {
                    const value = JSON.parse(text);
                    root.gpuHistorySample = value.gpu ?? null;
                } catch (error) {
                    root.gpuHistorySample = null;
                }
            }
        }
    }

    Timer {
        interval: 500
        repeat: true
        running: root.opened
        onTriggered: root.sampleHistory()
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.opened
        onTriggered: root.sampleGpu()
    }

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    HyprlandFocusGrab {
        active: root.opened
        windows: [root]
        onCleared: { if (root.opened) root.close(); }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.opened
        onActivated: { if (root.detailView.length) root.detailView = ""; else root.close(); }
    }

    FocusScope {
        id: panel
        width: parent.width
        height: parent.height
        y: root.opened ? 0 : -height
        opacity: root.opened ? 1 : 0
        Behavior on y { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 180 } }

        StyledRect {
            anchors.fill: parent
            radius: 0
            color: Colours.palette.m3surface
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Math.max(16, Math.min(42, panel.width * 0.025))
            spacing: 18

            RowLayout {
                Layout.fillWidth: true
                spacing: 16

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5
                    StyledText {
                        text: "C A E L E S T I A     /     S Y S T E M S"
                        color: Colours.palette.m3onSurfaceVariant
                        font.pixelSize: 11
                    }
                    StyledText {
                        text: "Control center"
                        font.pixelSize: panel.width < 700 ? 30 : 46
                        font.weight: Font.Light
                        font.letterSpacing: 0.7
                    }
                }
                Item { Layout.fillWidth: true }
                RowLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 12
                    ContextButton { label: DesktopContext.effectiveMode.toUpperCase(); symbol: "tune"; onClicked: root.detailView = "modes" }
                    ContextButton {
                        visible: DesktopContext.labVisible || DesktopContext.alerts.length > 0
                        label: DesktopContext.labVisible ? (DesktopContext.alerts.length ? "Lab (" + DesktopContext.alerts.length + ")" : "Lab") : "Alerts (" + DesktopContext.alerts.length + ")"
                        symbol: DesktopContext.labVisible ? "science" : "notifications"
                        onClicked: root.detailView = "lab"
                    }
                    ContextButton { label: "Activity"; symbol: "history"; onClicked: root.detailView = "journal" }
                    ContextButton { label: "Network"; symbol: "lan"; onClicked: { root.detailInterface = ""; root.detailView = "network"; } }
                }
                ColumnLayout {
                    spacing: 4
                    StyledText {
                        Layout.alignment: Qt.AlignRight
                        text: Qt.formatDateTime(clock.date, "HH:mm:ss")
                        font.pixelSize: panel.width < 700 ? 20 : 32
                        font.weight: Font.Light
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignRight
                        text: Qt.formatDateTime(clock.date, "ddd  /  dd MMM yyyy").toUpperCase()
                        color: Colours.palette.m3onSurfaceVariant
                        font.pixelSize: 11
                    }
                }
                StyledRect {
                    implicitWidth: 42
                    implicitHeight: 42
                    radius: 21
                    color: Colours.palette.m3surfaceContainerHigh
                    MaterialIcon { anchors.centerIn: parent; text: "close" }
                    StateLayer { onClicked: root.close() }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Colours.palette.m3outlineVariant
                Rectangle {
                    width: Math.min(parent.width, 160)
                    height: 3
                    y: -1
                    color: Colours.palette.m3primary
                }
            }

            Flickable {
                id: viewport
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: board.height
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                GridLayout {
                    id: board
                    width: viewport.width
                    height: Math.max(viewport.height, implicitHeight)
                    columns: width >= 1250 ? 3 : (width >= 790 ? 2 : 1)
                    columnSpacing: 18
                    rowSpacing: 18

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: board.columns === 3
                        Layout.alignment: Qt.AlignTop
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: board.width * 0.29
                        spacing: 14

                        TelemetryCard {
                            Layout.fillWidth: true
                            active: root.opened
                            snapshot: root.snapshot
                            onInspectInterface: name => { root.detailInterface = name; root.detailView = "network"; }
                        }
                        QuickStrip {
                            Layout.fillWidth: true
                        }
                        HistoryCard {
                            Layout.fillWidth: true
                            Layout.fillHeight: board.columns === 3
                            sample: root.historySample
                            gpuSample: root.gpuHistorySample
                            active: root.opened
                            network: false
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: board.columns === 3
                        Layout.alignment: Qt.AlignTop
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: board.width * 0.39
                        spacing: 14
                        FirewallCard {
                            Layout.fillWidth: true
                            firewall: root.snapshot.firewall || ({})
                            loaded: root.received
                        }
                        LabDeckCard {
                            Layout.fillWidth: true
                            snapshot: root.snapshot
                            helperPath: root.helperPath
                            onActionCompleted: root.refresh()
                        }
                        HistoryCard {
                            Layout.fillWidth: true
                            Layout.fillHeight: board.columns === 3
                            sample: root.historySample
                            gpuSample: root.gpuHistorySample
                            active: root.opened
                            network: true
                        }
                    }
                    ScratchpadCard {
                        id: scratchpad
                        Layout.columnSpan: board.columns === 2 ? 2 : 1
                        Layout.fillWidth: true
                        Layout.fillHeight: board.columns === 3
                        Layout.alignment: Qt.AlignTop
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: board.width * 0.32
                        active: root.opened
                        tun0: root.snapshot.network?.tun0 || root.snapshot.htb?.local || ""
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Rectangle {
                    width: 7
                    height: 7
                    radius: 3.5
                    color: root.snapshotStatus === "Live" ? Colours.palette.m3success : Colours.palette.m3onSurfaceVariant
                }
                StyledText {
                    text: root.snapshotStatus.toUpperCase()
                    color: Colours.palette.m3onSurfaceVariant
                    font.pixelSize: 11
                    font.letterSpacing: 1.4
                }
                Item { Layout.fillWidth: true }
                StyledText {
                    text: "ESC   /   CLOSE"
                    color: Colours.palette.m3onSurfaceVariant
                    font.pixelSize: 11
                    font.letterSpacing: 1.5
                }
            }
        }
        ContextOverlay {
            anchors.fill: parent
            visible: root.detailView.length > 0
            active: root.opened && visible
            view: root.detailView
            interfaceName: root.detailInterface
            historySample: root.historySample
            onDismiss: root.detailView = ""
            onNavigate: (view, iface) => { root.detailInterface = iface; root.detailView = view; }
            onWorkspace: {
                const workspace = DesktopContext.labWorkspace;
                root.detailView = "";
                root.close();
                if (workspace > 0)
                    Qt.callLater(() => Hypr.focusWorkspace(workspace));
            }
        }
    }

    component ContextButton: StyledRect {
        id: chip
        required property string label
        required property string symbol
        signal clicked()
        implicitWidth: 24 + 22 + 8 + labelText.implicitWidth
        implicitHeight: 40
        Layout.preferredHeight: 40
        Layout.minimumHeight: 40
        Layout.maximumHeight: 40
        Layout.alignment: Qt.AlignVCenter
        radius: 8
        color: Colours.palette.m3surfaceContainerHigh

        Item {
            id: iconSlot
            x: 12
            width: 22
            height: parent.height
            MaterialIcon {
                anchors.centerIn: parent
                text: chip.symbol
                color: Colours.palette.m3primary
            }
        }
        StyledText {
            id: labelText
            anchors.left: iconSlot.right
            anchors.leftMargin: 8
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            verticalAlignment: Text.AlignVCenter
            text: chip.label
        }
        StateLayer { onClicked: chip.clicked() }
    }
}
