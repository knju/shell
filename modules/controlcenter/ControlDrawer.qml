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
    property int page: 0
    property string snapshotStatus: "AWAITING LINK"
    property int generation: 0
    property int requestGeneration: -1
    property var snapshot: ({
        cpu: { watts: null },
        gpu: null,
        network: { interfaces: [], tun0: "" },
        firewall: { readable: false, active: false, policies: {} },
        htb: { local: "", target: "", hostname: "" },
        containers: [],
        vms: []
    })

    function refresh(): void {
        if (!opened || snapshotProcess.running)
            return;

        requestGeneration = generation;
        snapshotStatus = "SYNCING";
        snapshotProcess.exec(["python3", helperPath, "snapshot"]);
    }

    function close(): void {
        if (screenState)
            screenState.controlcenter = false;
    }

    name: "controlcenter"
    implicitWidth: Math.min(1680, Math.round(screen.width * 0.94))
    implicitHeight: Math.min(950, Math.round(screen.height * 0.84))

    anchors.top: true
    margins.top: 12

    visible: opened || closing
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Component.onCompleted: {
        // Do not restore an open overlay after a shell restart/reload.
        if (screenState)
            screenState.controlcenter = false;
    }

    onOpenedChanged: {
        generation++;

        if (opened) {
            closing = false;
            page = 0;
            Qt.callLater(() => {
                if (!opened)
                    return;
                refresh();
                movingPanel.forceActiveFocus();
            });
        } else {
            if (snapshotProcess.running)
                snapshotProcess.running = false;
            closing = true;
        }
    }

    Connections {
        function onControlcenterRefreshNonceChanged(): void {
            root.refresh();
        }

        target: root.screenState
    }

    Process {
        id: snapshotProcess

        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.opened || root.requestGeneration !== root.generation)
                    return;

                try {
                    const value = JSON.parse(text);
                    if (!value.error) {
                        root.snapshot = value;
                        root.snapshotStatus = "LINK ESTABLISHED";
                    } else {
                        root.snapshotStatus = "TELEMETRY ERROR: " + value.error;
                    }
                } catch (error) {
                    root.snapshotStatus = "TELEMETRY UNAVAILABLE";
                    console.warn("Control Center: invalid telemetry JSON", error);
                }
            }
        }

        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim().length > 0) {
                    root.snapshotStatus = "TELEMETRY UNAVAILABLE";
                    console.warn("Control Center telemetry:", text.trim());
                }
            }
        }
    }

    Timer {
        id: refreshTimer

        interval: 2500
        repeat: true
        running: root.opened

        onTriggered: root.refresh()
    }

    HyprlandFocusGrab {
        active: root.opened
        windows: [root]

        onCleared: {
            if (root.opened)
                root.close();
        }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        onActivated: root.close()
    }

    Shortcut {
        sequence: "Ctrl+Right"
        enabled: root.opened
        onActivated: root.page = (root.page + 1) % 4
    }
    Shortcut {
        sequence: "Ctrl+Left"
        enabled: root.opened
        onActivated: root.page = (root.page + 3) % 4
    }

    Item {
        id: movingPanel

        focus: true
        width: parent.width
        height: parent.height
        y: root.opened ? 0 : -height
        opacity: root.opened ? 1 : 0
        clip: true

        onYChanged: {
            if (!root.opened && y <= -height)
                root.closing = false;
        }

        Behavior on y {
            NumberAnimation {
                duration: 230
                easing.type: Easing.OutCubic
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: 160
                easing.type: Easing.OutCubic
            }
        }

        StyledRect {
            anchors.fill: parent
            color: Colours.palette.m3surface
            radius: 2
            border.width: 1
            border.color: Colours.palette.m3outlineVariant
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    StyledText {
                        text: "CONTROL CENTER  /  HOME"
                        font.family: "Montserrat"
                        font.pixelSize: 28
                        font.weight: Font.DemiBold
                        font.letterSpacing: 3
                        color: Colours.palette.m3onSurface
                    }

                    StyledText {
                        text: "DESKTOP / COMMAND DECK"
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                    }
                }

                Item { Layout.fillWidth: true }

                StyledText {
                    text: root.snapshotStatus
                    font.family: "monospace"
                    font.pixelSize: 12
                    color: Colours.palette.m3onSurfaceVariant
                    Layout.maximumWidth: 300
                    elide: Text.ElideRight
                }

                StyledRect {
                    implicitWidth: closeIcon.implicitWidth + Tokens.padding.medium * 2
                    implicitHeight: closeIcon.implicitHeight + Tokens.padding.medium
                    radius: 1
                    color: Colours.palette.m3surfaceContainerHigh

                    StateLayer {
                        color: Colours.palette.m3onSurface
                        onClicked: root.close()
                    }

                    MaterialIcon {
                        id: closeIcon

                        anchors.centerIn: parent
                        text: "close"
                        color: Colours.palette.m3onSurface
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 5
                color: Colours.palette.m3primary
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: ["01  HOME", "02  SYSTEM", "03  LAB", "04  NOTES"]
                    delegate: Rectangle {
                        id: tab
                        required property int index
                        required property string modelData
                        Layout.fillWidth: true
                        implicitHeight: 40
                        color: root.page === index ? Colours.palette.m3primary : Colours.palette.m3surfaceContainerHigh
                        StyledText {
                            anchors.centerIn: parent
                            text: tab.modelData
                            font.letterSpacing: 1.5
                            color: root.page === tab.index ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        }
                        StateLayer { color: Colours.palette.m3onSurface; onClicked: root.page = tab.index }
                    }
                }
            }

            Flickable {
                id: content

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: cards.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {}

                GridLayout {
                    id: cards

                    width: content.width
                    columns: width >= 1050 ? 3 : (width >= 700 ? 2 : 1)
                    columnSpacing: 14
                    rowSpacing: 14

                    HomeCard {
                        visible: root.page === 0
                        Layout.fillWidth: true
                        Layout.columnSpan: cards.columns
                        screen: root.screen
                        onNavigate: page => root.page = page
                    }

                    TelemetryCard {
                        visible: root.page === 1
                        Layout.columnSpan: cards.columns
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        active: root.opened
                        snapshot: root.snapshot
                    }

                    LabDeckCard {
                        visible: root.page === 2
                        Layout.columnSpan: cards.columns
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        snapshot: root.snapshot
                        helperPath: root.helperPath

                        onActionCompleted: root.refresh()
                    }

                    ScratchpadCard {
                        visible: root.page === 3
                        Layout.columnSpan: cards.columns
                        id: scratchpad

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        active: root.opened && root.page === 3
                        tun0: root.snapshot.network
                            ? (root.snapshot.network.tun0 || root.snapshot.htb.local || "")
                            : (root.snapshot.htb.local || "")
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true

                StyledText {
                    text: "CAELESTIA  //  HOME TERMINAL"
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                }

                Item {
                    Layout.fillWidth: true
                }

                StyledText {
                    text: "CTRL + ← / →  •  ESC TO CLOSE"
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                }
            }
        }
    }
}
