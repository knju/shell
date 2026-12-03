pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root
    signal open()

    implicitWidth: Tokens.sizes.bar.innerWidth
    implicitHeight: body.implicitHeight + 10
    clip: true

    function compactRate(value): string {
        if (typeof value !== "number" || !Number.isFinite(value))
            return "—";
        if (value >= 1048576)
            return Math.round(value / 1048576) + "M";
        return Math.round(value / 1024) + "K";
    }

    StyledRect {
        anchors.fill: parent
        radius: Math.min(8, width / 2)
        color: Colours.palette.m3surfaceContainerHigh
        border.width: 1
        border.color: DesktopContext.alerts.length ? Colours.palette.m3error : Colours.palette.m3outlineVariant
        clip: true

        Column {
            id: body
            anchors.top: parent.top
            anchors.topMargin: 5
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 3
            anchors.rightMargin: 3
            spacing: 4

            Item {
                width: body.width
                height: 18
                MaterialIcon {
                    anchors.centerIn: parent
                    text: "science"
                    fontStyle: Tokens.font.icon.small
                    color: Colours.palette.m3primary
                }
            }
            Readout { width: body.width; label: "VPN"; value: !DesktopContext.tunnelKnown ? "?" : DesktopContext.labConnected ? "ON" : "OFF"; ink: !DesktopContext.tunnelKnown ? Colours.palette.m3onSurfaceVariant : DesktopContext.labConnected ? Colours.palette.m3success : Colours.palette.m3error }
            Readout {
                width: body.width
                visible: DesktopContext.tunnelKnown && DesktopContext.labConnected
                label: "RX"
                value: root.compactRate(DesktopContext.tunnelRates.rx)
                ink: Colours.palette.m3primary
            }
            Readout {
                width: body.width
                visible: DesktopContext.tunnelKnown && DesktopContext.labConnected
                label: "TX"
                value: root.compactRate(DesktopContext.tunnelRates.tx)
                ink: Colours.palette.m3tertiary
            }
            Rectangle { width: body.width; height: 1; color: Colours.palette.m3outlineVariant }
            Readout {
                width: body.width
                label: "FW"
                value: DesktopContext.journalError || !DesktopContext.infrastructure.firewall_readable ? "?" : DesktopContext.infrastructure.firewall_hooked ? "ON" : "OFF"
                ink: DesktopContext.journalError || !DesktopContext.infrastructure.firewall_readable ? Colours.palette.m3onSurfaceVariant : DesktopContext.infrastructure.firewall_hooked ? Colours.palette.m3primary : Colours.palette.m3error
            }
            Readout {
                width: body.width
                label: "VM"
                value: !DesktopContext.journalError && DesktopContext.vmKnown ? String(DesktopContext.runningVms) + (DesktopContext.vmPartial ? "+" : "") : "?"
                ink: Colours.palette.m3onSurface
            }
            Readout {
                width: body.width
                label: "CT"
                value: !DesktopContext.journalError && DesktopContext.infrastructure.containers_known ? String(DesktopContext.runningContainers) : "?"
                ink: Colours.palette.m3onSurface
            }
            Readout {
                width: body.width
                visible: DesktopContext.alerts.length > 0
                label: "!"
                value: String(DesktopContext.alerts.length)
                ink: Colours.palette.m3error
            }
        }
        StateLayer {
            id: hit
            onClicked: root.open()
        }
        ToolTip.visible: hit.containsMouse
        ToolTip.delay: 500
        ToolTip.text: "Lab operations\nVPN · firewall · virtual machines · containers\nClick for full details"
    }

    component Readout: Column {
        id: readout
        required property string label
        required property string value
        required property color ink
        spacing: 0

        StyledText {
            width: readout.width
            height: 11
            text: readout.label
            font.pixelSize: 9
            minimumPixelSize: 6
            fontSizeMode: Text.Fit
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: Colours.palette.m3onSurfaceVariant
        }
        StyledText {
            width: readout.width
            height: 13
            text: readout.value
            font.pixelSize: 11
            minimumPixelSize: 6
            fontSizeMode: Text.Fit
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: readout.ink
        }
    }
}
