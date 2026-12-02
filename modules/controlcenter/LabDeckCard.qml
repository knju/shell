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

    property var snapshot: ({})
    required property string helperPath
    property string lastMessage: ""

    signal actionCompleted()

    function stateColour(state: string): color {
        return (state || "").toLowerCase().includes("running")
            ? Colours.palette.m3success
            : Colours.palette.m3onSurfaceVariant;
    }

    function runAction(kind: string, operation: string, name: string, uri = ""): void {
        if (actionProcess.running || !name)
            return;

        lastMessage = operation.toUpperCase() + " " + name;
        const args = ["python3", helperPath, "action", kind, operation, name];
        if (kind === "vm")
            args.push(uri);
        actionProcess.exec(args);
    }

    color: Colours.palette.m3surfaceContainer
    radius: 12
    border.width: 1
    border.color: Qt.alpha(Colours.palette.m3outlineVariant, 0.7)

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
            text: "Lab operations"
            font.pixelSize: 21
            font.weight: Font.Light
            color: Colours.palette.m3onSurface
        }

        StyledRect {
            Layout.fillWidth: true
            radius: 6
            color: Colours.palette.m3surfaceContainerHigh
            implicitHeight: targetContent.implicitHeight + Tokens.padding.medium * 2

            ColumnLayout {
                id: targetContent

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small

                StyledText {
                    text: "ACTIVE TARGET"
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                }

                ColumnLayout {
                    Layout.fillWidth: true

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.extraSmall

                        StyledText {
                            text: root.snapshot.htb ? (root.snapshot.htb.target || "NO TARGET") : "NO TARGET"
                            font.family: "monospace"
                            font.pixelSize: 16
                            color: Colours.palette.m3error
                        }

                        StyledText {
                            visible: !!(root.snapshot.htb && root.snapshot.htb.hostname)
                            text: root.snapshot.htb ? (root.snapshot.htb.hostname || "") : ""
                            font: Tokens.font.body.small
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        StyledText {
                            text: root.snapshot.network && root.snapshot.network.tun0
                                ? root.snapshot.network.tun0
                                : (root.snapshot.htb ? (root.snapshot.htb.local || "TUN0 NOT CONNECTED") : "TUN0 NOT CONNECTED")
                            font.family: "monospace"
                            font.pixelSize: 11
                            color: Colours.palette.m3success
                        }
                    }

                    ActionChip {
                        label: "COPY TARGET"
                        enabled: !!(root.snapshot.htb && root.snapshot.htb.target)
                        onClicked: Quickshell.execDetached(["wl-copy", root.snapshot.htb.target])
                    }

                    ActionChip {
                        label: "COPY TUN0"
                        enabled: !!((root.snapshot.network && root.snapshot.network.tun0) || (root.snapshot.htb && root.snapshot.htb.local))
                        onClicked: Quickshell.execDetached([
                            "wl-copy",
                            (root.snapshot.network && root.snapshot.network.tun0)
                                ? root.snapshot.network.tun0
                                : root.snapshot.htb.local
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
                text: (root.snapshot.containers || []).length + " TOTAL"
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        StyledText {
            visible: (root.snapshot.containers || []).length === 0
            text: "No containers reported"
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }

        Repeater {
            model: root.snapshot.containers || []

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
                text: "VIRTUAL MACHINES"
                font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                color: Colours.palette.m3onSurface
            }

            Item {
                Layout.fillWidth: true
            }

            StyledText {
                text: (root.snapshot.vms || []).length + " TOTAL"
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        StyledText {
            visible: (root.snapshot.vms || []).length === 0
            text: !root.snapshot.vm_connections ? "Checking libvirt connections…" : Object.values(root.snapshot.vm_connections).some(s => s === "ok") ? "No virtual machines on accessible connections" : "Cannot access libvirt connections"
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }

        Repeater {
            model: Object.entries(root.snapshot.vm_connections || {}).filter(pair => pair[1] !== "ok")
            delegate: StyledText {
                required property var modelData
                Layout.fillWidth: true
                text: modelData[0] + ": " + modelData[1]
                font.pixelSize: 11
                color: Colours.palette.m3onSurfaceVariant
                wrapMode: Text.Wrap
            }
        }

        Repeater {
            model: root.snapshot.vms || []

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
                        text: modelData.name + "  /  " + (modelData.uri === "qemu:///system" ? "system" : "session")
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
                        enabled: modelData.state === "shut off" || modelData.state === "crashed"
                        onClicked: root.runAction("vm", "start", modelData.name, modelData.uri)
                    }

                    ActionChip {
                        label: "STOP"
                        enabled: modelData.state === "running"
                        onClicked: root.runAction("vm", "stop", modelData.name, modelData.uri)
                    }

                    ActionChip {
                        label: "RESTART"
                        enabled: modelData.state === "running"
                        onClicked: root.runAction("vm", "restart", modelData.name, modelData.uri)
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
        radius: 6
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
