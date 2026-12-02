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
        snapshotProcess.exec(["python3", helperPath, "snapshot"]);
    }

    function close(): void {
        if (screenState)
            screenState.controlcenter = false;
    }

    name: "controlcenter"
    implicitWidth: 560

    anchors.top: true
    anchors.bottom: true
    anchors.right: true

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
                    if (!value.error)
                        root.snapshot = value;
                } catch (error) {
                    console.warn("Control Center: invalid telemetry JSON", error);
                }
            }
        }

        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim().length > 0)
                    console.warn("Control Center telemetry:", text.trim());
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

        anchors.fill: parent
        x: root.opened ? 0 : width
        opacity: root.opened ? 1 : 0
        clip: true

        onXChanged: {
            if (!root.opened && x >= width)
                root.closing = false;
        }

        Behavior on x {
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
            radius: Tokens.rounding.large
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
                        text: "CONTROL CENTER"
                        font: Tokens.font.body.large
                        color: Colours.palette.m3onSurface
                    }

                    StyledText {
                        text: "SYSTEM  /  LAB  /  SCRATCHPAD"
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                    }
                }

                StyledRect {
                    implicitWidth: closeIcon.implicitWidth + Tokens.padding.medium * 2
                    implicitHeight: closeIcon.implicitHeight + Tokens.padding.medium
                    radius: Tokens.rounding.full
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

            Flickable {
                id: content

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: cards.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {}

                ColumnLayout {
                    id: cards

                    width: content.width
                    spacing: Tokens.spacing.medium

                    TelemetryCard {
                        Layout.fillWidth: true
                        active: root.opened
                        data: root.snapshot
                    }

                    LabDeckCard {
                        Layout.fillWidth: true
                        data: root.snapshot
                        helperPath: root.helperPath

                        onActionCompleted: root.refresh()
                    }

                    ScratchpadCard {
                        id: scratchpad

                        Layout.fillWidth: true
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
                    text: "CAELESTIA  /  QUICKSHELL"
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                }

                Item {
                    Layout.fillWidth: true
                }

                StyledText {
                    text: "ESC TO CLOSE"
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                }
            }
        }
    }
}
