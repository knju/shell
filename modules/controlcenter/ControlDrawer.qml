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
            Qt.callLater(() => {
                if (!opened)
                    return;
                refresh();
                scratchpad.forceEditorFocus();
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

    Item {
        id: movingPanel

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
            color: "#d7d2bd"
            radius: 2
            border.width: 1
            border.color: "#a09a85"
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
                        color: "#38372f"
                    }

                    StyledText {
                        text: "01 SYSTEM     /     02 LAB     /     03 ARCHIVE"
                        font: Tokens.font.body.small
                        color: "#625f52"
                    }
                }

                Item { Layout.fillWidth: true }

                StyledText {
                    text: root.snapshotStatus
                    font.family: "monospace"
                    font.pixelSize: 12
                    color: "#625f52"
                    Layout.maximumWidth: 300
                    elide: Text.ElideRight
                }

                StyledRect {
                    implicitWidth: closeIcon.implicitWidth + Tokens.padding.medium * 2
                    implicitHeight: closeIcon.implicitHeight + Tokens.padding.medium
                    radius: 1
                    color: "#cbc5ae"

                    StateLayer {
                        color: "#38372f"
                        onClicked: root.close()
                    }

                    MaterialIcon {
                        id: closeIcon

                        anchors.centerIn: parent
                        text: "close"
                        color: "#38372f"
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 5
                color: "#575547"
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

                    TelemetryCard {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        active: root.opened
                        snapshot: root.snapshot
                    }

                    LabDeckCard {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        snapshot: root.snapshot
                        helperPath: root.helperPath

                        onActionCompleted: root.refresh()
                    }

                    ScratchpadCard {
                        id: scratchpad

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        active: root.opened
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
                    color: "#625f52"
                }

                Item {
                    Layout.fillWidth: true
                }

                StyledText {
                    text: "ESC TO CLOSE"
                    font: Tokens.font.body.small
                    color: "#625f52"
                }
            }
        }
    }
}
