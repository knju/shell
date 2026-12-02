pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root

    property var snapshot: ({})
    property bool active: false
    property string copiedValue: ""

    function copyAddress(value: string): void {
        Quickshell.execDetached(["wl-copy", value]);
        copiedValue = value;
        copiedTimer.restart();
    }

    color: Colours.palette.m3surfaceContainer
    radius: 2
    border.width: 1
    border.color: Colours.palette.m3outlineVariant

    implicitHeight: content.implicitHeight + Tokens.padding.large * 2

    onActiveChanged: {
        if (!active)
            copiedValue = "";
    }

    Timer {
        id: copiedTimer

        interval: 1100
        repeat: false
        running: root.active && root.copiedValue.length > 0
        onTriggered: root.copiedValue = ""
    }

    ColumnLayout {
        id: content

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                text: "01 / LIVE TELEMETRY"
                font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                color: Colours.palette.m3onSurface
            }

            Item {
                Layout.fillWidth: true
            }

            StyledText {
                text: "READ ONLY"
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: Tokens.spacing.small
            rowSpacing: Tokens.spacing.small

            Repeater {
                model: [
                    {
                        title: "CPU PACKAGE",
                        value: root.snapshot.cpu && root.snapshot.cpu.watts !== null
                            ? Number(root.snapshot.cpu.watts).toFixed(1) + " W"
                            : "—",
                        detail: "Intel RAPL"
                    },
                    {
                        title: "GPU POWER",
                        value: root.snapshot.gpu ? root.snapshot.gpu.watts + " W" : "—",
                        detail: "NVIDIA"
                    },
                    {
                        title: "GPU TEMPERATURE",
                        value: root.snapshot.gpu ? root.snapshot.gpu.temperature + " °C" : "—",
                        detail: "GPU core"
                    },
                    {
                        title: "VRAM",
                        value: root.snapshot.gpu
                            ? root.snapshot.gpu.memory_used + " / " + root.snapshot.gpu.memory_total + " MiB"
                            : "—",
                        detail: "Used / total"
                    }
                ]

                delegate: StyledRect {
                    required property var modelData

                    Layout.fillWidth: true
                    implicitHeight: 78
                    radius: 2
                    color: Colours.palette.m3surfaceContainerHigh

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.medium
                        spacing: Tokens.spacing.extraSmall

                        StyledText {
                            text: modelData.title
                            font: Tokens.font.body.small
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        StyledText {
                            text: modelData.value
                            font: Tokens.font.body.large
                            color: Colours.palette.m3primary
                        }

                        StyledText {
                            text: modelData.detail
                            font: Tokens.font.body.small
                            color: Colours.palette.m3onSurfaceVariant
                        }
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
                text: "NETWORK INTERFACES"
                font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                color: Colours.palette.m3onSurface
            }

            Item {
                Layout.fillWidth: true
            }

            StyledText {
                text: "IPv4"
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        StyledText {
            visible: !root.snapshot.network || (root.snapshot.network.interfaces || []).length === 0
            text: "NO ACTIVE IPv4 INTERFACES / AWAITING DATA"
            font: Tokens.font.body.small
            color: Colours.palette.m3onSurfaceVariant
            Layout.fillWidth: true
            wrapMode: Text.Wrap
        }

        Repeater {
            model: root.snapshot.network ? (root.snapshot.network.interfaces || []) : []

            delegate: RowLayout {
                id: interfaceRow

                required property var modelData
                readonly property string firstAddress: (modelData.addresses || []).length > 0
                    ? modelData.addresses[0].split("/")[0]
                    : ""

                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                MaterialIcon {
                    text: modelData.vpn ? "vpn_lock" : (modelData.virtual ? "lan" : "wifi")
                    color: modelData.vpn ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                }

                StyledText {
                    text: modelData.name
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurface
                }

                Item {
                    Layout.fillWidth: true
                }

                StyledText {
                    text: (modelData.addresses || []).join(", ")
                    font.family: "monospace"
                    font.pixelSize: 11
                    color: Colours.palette.m3onSurfaceVariant
                }

                StyledRect {
                    implicitWidth: copyText.implicitWidth + Tokens.padding.small * 2
                    implicitHeight: copyText.implicitHeight + Tokens.padding.small
                    radius: 1
                    color: Colours.palette.m3surfaceContainerHigh

                    StateLayer {
                        color: Colours.palette.m3onSurface
                        disabled: !modelData.addresses || modelData.addresses.length === 0
                        onClicked: {
                            if (modelData.addresses && modelData.addresses.length > 0)
                                root.copyAddress(modelData.addresses[0].split("/")[0]);
                        }
                    }

                    StyledText {
                        id: copyText

                        anchors.centerIn: parent
                        text: root.copiedValue.length > 0 && root.copiedValue === interfaceRow.firstAddress
                            ? "COPIED"
                            : "COPY"
                        font: Tokens.font.body.small
                        color: root.copiedValue.length > 0 && root.copiedValue === interfaceRow.firstAddress
                            ? Colours.palette.m3primary
                            : Colours.palette.m3onSurface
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
                text: "NFTABLES"
                font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                color: Colours.palette.m3onSurface
            }

            Item {
                Layout.fillWidth: true
            }

            StyledText {
                text: root.snapshot.firewall && root.snapshot.firewall.readable
                    ? (root.snapshot.firewall.active
                        ? "● RULES ACTIVE"
                        : (root.snapshot.firewall.service === "active"
                            ? "● SERVICE ACTIVE / NO BASE CHAINS"
                            : "● INACTIVE"))
                    : root.snapshot.firewall && root.snapshot.firewall.service === "active"
                        ? "● SERVICE ACTIVE / RULES UNKNOWN"
                        : root.snapshot.firewall && root.snapshot.firewall.service === "inactive"
                            ? "● INACTIVE"
                            : "● STATUS UNKNOWN"
                font: Tokens.font.body.small
                color: root.snapshot.firewall && root.snapshot.firewall.active
                    ? Colours.palette.m3success
                    : root.snapshot.firewall && root.snapshot.firewall.service === "active"
                        ? Colours.palette.m3tertiary
                        : Colours.palette.m3onSurfaceVariant
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.large

            StyledText {
                text: "INPUT  " + (
                    root.snapshot.firewall && root.snapshot.firewall.policies
                        ? (root.snapshot.firewall.policies.input || "—").toUpperCase()
                        : "—"
                )
                font.family: "monospace"
                font.pixelSize: 11
                color: Colours.palette.m3onSurfaceVariant
            }

            StyledText {
                text: "OUTPUT  " + (
                    root.snapshot.firewall && root.snapshot.firewall.policies
                        ? (root.snapshot.firewall.policies.output || "—").toUpperCase()
                        : "—"
                )
                font.family: "monospace"
                font.pixelSize: 11
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        StyledText {
            text: root.snapshot.firewall
                ? ("nftables.service: " + (root.snapshot.firewall.service || "unknown"))
                : "Firewall state unavailable"
            font: Tokens.font.body.small
            color: Colours.palette.m3onSurfaceVariant
            wrapMode: Text.Wrap
        }
    }
}
