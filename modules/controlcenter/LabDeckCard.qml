pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root

    property var data: ({})
    required property string helperPath
    property string lastMessage: ""

    signal actionCompleted()

    function stateColour(state: string): color {
        return (state || "").toLowerCase().includes("running")
            ? Colours.palette.m3success
            : Colours.palette.m3onSurfaceVariant;
    }

    function runAction(kind: string, operation: string, name: string): void {
        if (actionProcess.running || !name)
            return;

        lastMessage = operation.toUpperCase() + " " + name;
        actionProcess.exec(["python3", helperPath, "action", kind, operation, name]);
    }

    color: Colours.palette.m3surfaceContainer
    radius: Tokens.rounding.large
    border.width: 1
    border.color: Colours.palette.m3outlineVariant

    implicitHeight: content.implicitHeight + Tokens.padding.large * 2

    Process {
        id: actionProcess

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    root.lastMessage = result.message || (result.ok ? "Action completed" : "Action failed");
                    if (result.ok)
                        root.actionCompleted();
                } catch (error) {
                    root.lastMessage = "Could not read action result";
                }
            }
        }

        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim().length > 0)
                    root.lastMessage = text.trim();
            }
        }
    }

    ColumnLayout {
        id: content

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        StyledText {
            text: "02 / LAB COMMAND DECK"
            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
            color: Colours.palette.m3onSurface
        }

        StyledRect {
            Layout.fillWidth: true
            radius: Tokens.rounding.large
            color: Colours.palette.m3surfaceContainerHigh
            implicitHeight: targetContent.implicitHeight + Tokens.padding.medium * 2

            ColumnLayout {
                id: targetContent

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small

                StyledText {
                    text: "ACTIVE HTB TARGET"
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                }

                RowLayout {
                    Layout.fillWidth: true

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.extraSmall

                        StyledText {
                            text: root.data.htb ? (root.data.htb.target || "NO TARGET") : "NO TARGET"
                            font.family: "monospace"
                            font.pixelSize: 16
                            color: Colours.palette.m3error
                        }

                        StyledText {
                            visible: !!(root.data.htb && root.data.htb.hostname)
                            text: root.data.htb ? (root.data.htb.hostname || "") : ""
                            font: Tokens.font.body.small
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        StyledText {
                            text: root.data.network && root.data.network.tun0
                                ? root.data.network.tun0
                                : (root.data.htb ? (root.data.htb.local || "TUN0 NOT CONNECTED") : "TUN0 NOT CONNECTED")
                            font.family: "monospace"
                            font.pixelSize: 11
                            color: Colours.palette.m3success
                        }
                    }

                    ActionChip {
                        label: "COPY TARGET"
                        enabled: !!(root.data.htb && root.data.htb.target)
                        onClicked: Quickshell.execDetached(["wl-copy", root.data.htb.target])
                    }

                    ActionChip {
                        label: "COPY TUN0"
                        enabled: !!((root.data.network && root.data.network.tun0) || (root.data.htb && root.data.htb.local))
                        onClicked: Quickshell.execDetached([
                            "wl-copy",
                            (root.data.network && root.data.network.tun0)
                                ? root.data.network.tun0
                                : root.data.htb.local
                        ])
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                text: "PODMAN CONTAINERS"
                font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                color: Colours.palette.m3onSurface
            }

            Item {
                Layout.fillWidth: true
            }

            StyledText {
                text: (root.data.containers || []).length + " TOTAL"
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        Repeater {
            model: root.data.containers || []

            delegate: ColumnLayout {
                required property var modelData

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        text: "inventory_2"
                        color: root.stateColour(modelData.state)
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: modelData.name
                        font.family: "monospace"
                        font.pixelSize: 11
                        color: Colours.palette.m3onSurface
                        elide: Text.ElideRight
                    }

                    StyledText {
                        text: (modelData.state || "unknown").toUpperCase()
                        font: Tokens.font.body.small
                        color: root.stateColour(modelData.state)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    ActionChip {
                        label: "START"
                        enabled: modelData.state !== "running"
                        onClicked: root.runAction("container", "start", modelData.name)
                    }

                    ActionChip {
                        label: "STOP"
                        enabled: modelData.state === "running"
                        onClicked: root.runAction("container", "stop", modelData.name)
                    }

                    ActionChip {
                        label: "RESTART"
                        enabled: modelData.state === "running"
                        onClicked: root.runAction("container", "restart", modelData.name)
                    }
                }
            }
        }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Colours.palette.m3outlineVariant
        }

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                text: "LIBVIRT VIRTUAL MACHINES"
                font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                color: Colours.palette.m3onSurface
            }

            Item {
                Layout.fillWidth: true
            }

            StyledText {
                text: (root.data.vms || []).length + " TOTAL"
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        Repeater {
            model: root.data.vms || []

            delegate: ColumnLayout {
                required property var modelData

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        text: "computer"
                        color: root.stateColour(modelData.state)
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: modelData.name
                        font.family: "monospace"
                        font.pixelSize: 11
                        color: Colours.palette.m3onSurface
                        elide: Text.ElideRight
                    }

                    StyledText {
                        text: (modelData.state || "unknown").toUpperCase()
                        font: Tokens.font.body.small
                        color: root.stateColour(modelData.state)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    ActionChip {
                        label: "START"
                        enabled: modelData.state !== "running"
                        onClicked: root.runAction("vm", "start", modelData.name)
                    }

                    ActionChip {
                        label: "STOP"
                        enabled: modelData.state === "running"
                        onClicked: root.runAction("vm", "stop", modelData.name)
                    }

                    ActionChip {
                        label: "RESTART"
                        enabled: modelData.state === "running"
                        onClicked: root.runAction("vm", "restart", modelData.name)
                    }
                }
            }
        }

        StyledText {
            visible: root.lastMessage.length > 0
            Layout.fillWidth: true
            text: root.lastMessage
            font: Tokens.font.body.small
            color: Colours.palette.m3onSurfaceVariant
            wrapMode: Text.Wrap
        }
    }

    component ActionChip: StyledRect {
        id: chip

        required property string label

        signal clicked()

        implicitWidth: chipText.implicitWidth + Tokens.padding.medium * 2
        implicitHeight: chipText.implicitHeight + Tokens.padding.small * 2
        radius: Tokens.rounding.full
        color: Colours.palette.m3surfaceContainerHigh
        opacity: enabled ? 1 : 0.4

        StateLayer {
            color: Colours.palette.m3onSurface
            disabled: !chip.enabled
            onClicked: chip.clicked()
        }

        StyledText {
            id: chipText

            anchors.centerIn: parent
            text: chip.label
            font: Tokens.font.body.small
            color: Colours.palette.m3onSurface
        }
    }
}
