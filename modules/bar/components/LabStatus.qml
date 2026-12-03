pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

Item {
    id: root
    signal open()
    implicitWidth: 34
    implicitHeight: body.implicitHeight + 10

    StyledRect {
        anchors.fill: parent
        radius: 8
        color: Colours.palette.m3surfaceContainerHigh
        border.width: 1
        border.color: DesktopContext.alerts.length ? Colours.palette.m3error : Colours.palette.m3outlineVariant
        ColumnLayout {
            id: body
            anchors.centerIn: parent
            width: parent.width - 6
            spacing: 5
            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "science"
                color: Colours.palette.m3primary
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: "LAB"
                font.pixelSize: 9
                font.weight: Font.Medium
                color: Colours.palette.m3primary
            }
            Indicator {
                symbol: "vpn_key"
                value: !DesktopContext.tunnelKnown ? "?" : DesktopContext.labConnected ? "ON" : "OFF"
                ink: !DesktopContext.tunnelKnown ? Colours.palette.m3onSurfaceVariant : DesktopContext.labConnected ? Colours.palette.m3success : Colours.palette.m3error
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                visible: DesktopContext.labConnected
                text: "↓" + DesktopContext.rate(DesktopContext.tunnelRates.rx)
                font.pixelSize: 8
                color: Colours.palette.m3primary
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                visible: DesktopContext.labConnected
                text: "↑" + DesktopContext.rate(DesktopContext.tunnelRates.tx)
                font.pixelSize: 8
                color: Colours.palette.m3tertiary
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Colours.palette.m3outlineVariant }
            Indicator {
                symbol: "shield"
                value: DesktopContext.journalError || !DesktopContext.infrastructure.firewall_readable ? "?" : DesktopContext.infrastructure.firewall_hooked ? "ON" : "OFF"
                ink: DesktopContext.journalError || !DesktopContext.infrastructure.firewall_readable ? Colours.palette.m3onSurfaceVariant : DesktopContext.infrastructure.firewall_hooked ? Colours.palette.m3primary : Colours.palette.m3error
            }
            Indicator {
                symbol: "computer"
                value: !DesktopContext.journalError && DesktopContext.vmKnown ? String(DesktopContext.runningVms) + (DesktopContext.vmPartial ? "+" : "") : "?"
                ink: Colours.palette.m3onSurface
            }
            Indicator {
                symbol: "inventory_2"
                value: !DesktopContext.journalError && DesktopContext.infrastructure.containers_known ? String(DesktopContext.runningContainers) : "?"
                ink: Colours.palette.m3onSurface
            }
            Indicator {
                visible: DesktopContext.alerts.length > 0
                symbol: "warning"
                value: String(DesktopContext.alerts.length)
                ink: Colours.palette.m3error
            }
        }
        StateLayer { onClicked: root.open() }
    }

    component Indicator: ColumnLayout {
        id: indicator
        required property string symbol
        required property string value
        required property color ink
        Layout.fillWidth: true
        spacing: 0
        MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: indicator.symbol; color: indicator.ink; font.pixelSize: 15 }
        StyledText { Layout.alignment: Qt.AlignHCenter; text: indicator.value; font.pixelSize: 9; color: indicator.ink }
    }
}
