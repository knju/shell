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
            spacing: 3

            Item {
                width: body.width
                height: 18
                MaterialIcon {
                    anchors.centerIn: parent
                    text: "radar"
                    fontStyle: Tokens.font.icon.builders.small.weight(Font.Bold).build()
                    fill: 1
                    color: Colours.palette.m3primary
                }
            }
            Readout { width: body.width; symbol: DesktopContext.tunnelKnown && !DesktopContext.labConnected ? "link_off" : "vpn_lock"; value: !DesktopContext.tunnelKnown ? "?" : DesktopContext.labConnected ? "ON" : "OFF"; ink: !DesktopContext.tunnelKnown ? Colours.palette.m3onSurfaceVariant : DesktopContext.labConnected ? Colours.palette.m3success : Colours.palette.m3error }
            Readout {
                width: body.width
                visible: DesktopContext.tunnelKnown && DesktopContext.labConnected
                symbol: "arrow_downward"
                value: root.compactRate(DesktopContext.tunnelRates.rx)
                ink: Colours.palette.m3primary
            }
            Readout {
                width: body.width
                visible: DesktopContext.tunnelKnown && DesktopContext.labConnected
                symbol: "arrow_upward"
                value: root.compactRate(DesktopContext.tunnelRates.tx)
                ink: Colours.palette.m3tertiary
            }
            Rectangle { width: body.width; height: 1; color: Colours.palette.m3outlineVariant }
            Readout {
                width: body.width
                symbol: "shield"
                value: DesktopContext.journalError || !DesktopContext.infrastructure.firewall_readable ? "?" : DesktopContext.infrastructure.firewall_hooked ? "ON" : "OFF"
                ink: DesktopContext.journalError || !DesktopContext.infrastructure.firewall_readable ? Colours.palette.m3onSurfaceVariant : DesktopContext.infrastructure.firewall_hooked ? Colours.palette.m3primary : Colours.palette.m3error
            }
            Readout {
                width: body.width
                symbol: "memory"
                value: !DesktopContext.journalError && DesktopContext.vmKnown ? String(DesktopContext.runningVms) + (DesktopContext.vmPartial ? "+" : "") : "?"
                ink: Colours.palette.m3onSurface
            }
            Readout {
                width: body.width
                symbol: "view_in_ar"
                value: !DesktopContext.journalError && DesktopContext.infrastructure.containers_known ? String(DesktopContext.runningContainers) : "?"
                ink: Colours.palette.m3onSurface
            }
            Readout {
                width: body.width
                visible: DesktopContext.alerts.length > 0
                symbol: "warning"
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
        ToolTip.text: "Lab operations\nVPN · receive / transmit (KiB/s or MiB/s) · firewall · virtual machines · containers\nClick for full details"
    }

    component Readout: Column {
        id: readout
        required property string symbol
        required property string value
        required property color ink
        readonly property bool traffic: symbol === "arrow_downward" || symbol === "arrow_upward"
        spacing: 0

        Item {
            id: iconSlot
            width: readout.width
            height: 17
            clip: true

            MaterialIcon {
                id: glyph
                anchors.centerIn: parent
                text: readout.symbol
                // Keep MaterialIcon's complete font binding, including the
                // symbol font and ligatures. Scale the item, not font.pixelSize.
                fontStyle: readout.traffic ? Tokens.font.icon.small : Tokens.font.icon.builders.small.weight(Font.Bold).build()
                fill: readout.traffic ? 0 : 1
                color: readout.ink
                scale: Math.min(1,
                    iconSlot.width / Math.max(1, implicitWidth),
                    iconSlot.height / Math.max(1, implicitHeight))
            }
        }
        StyledText {
            width: readout.width
            height: 12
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
