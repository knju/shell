pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.components
import qs.services

ColumnLayout {
    id: root
    signal navigate(string view, string iface)
    signal workspace()
    spacing: 14

    RowLayout {
        Layout.fillWidth: true
        ColumnLayout {
            Layout.fillWidth: true
            StyledText {
                text: !DesktopContext.tunnelKnown ? "Tunnel unverified" : DesktopContext.labConnected ? "Tunnel connected" : "Tunnel disconnected"
                font.pixelSize: 26
                font.weight: Font.Light
                color: !DesktopContext.tunnelKnown ? Colours.palette.m3onSurfaceVariant : DesktopContext.labConnected ? Colours.palette.m3success : Colours.palette.m3error
            }
            StyledText {
                text: "tun0  /  " + (DesktopContext.tunnel.addresses || []).join(", ")
                font.family: "monospace"
                color: Colours.palette.m3onSurfaceVariant
            }
            StyledText {
                text: "TARGET  /  " + (DesktopContext.tunnel.target || "Not set")
                color: Colours.palette.m3onSurfaceVariant
            }
        }
        Chip { label: "Network details"; onClicked: root.navigate("network", "tun0") }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: width < 500 ? 2 : 4
        columnSpacing: 8
        rowSpacing: 8
        Metric { label: "TUNNEL RX"; value: DesktopContext.rate(DesktopContext.tunnelRates.rx); detail: "KiB/s or MiB/s" }
        Metric { label: "TUNNEL TX"; value: DesktopContext.rate(DesktopContext.tunnelRates.tx); detail: "KiB/s or MiB/s" }
        Metric { label: "VIRTUAL MACHINES"; value: DesktopContext.vmKnown ? String(DesktopContext.runningVms) + (DesktopContext.vmPartial ? "+" : "") : "—"; detail: DesktopContext.vmPartial ? "Partial visibility" : "Running" }
        Metric { label: "CONTAINERS"; value: DesktopContext.infrastructure.containers_known ? String(DesktopContext.runningContainers) : "—"; detail: "Running / current user" }
    }
    StyledText {
        Layout.fillWidth: true
        text: !DesktopContext.infrastructure.firewall_readable ? "Firewall · rules unverified" : DesktopContext.infrastructure.firewall_hooked ? "Firewall · " + DesktopContext.infrastructure.firewall_rules + " rules / base chains installed" : "Firewall · no hooked base chains"
        font.pixelSize: 16
        color: Colours.palette.m3onSurfaceVariant
        wrapMode: Text.Wrap
    }

    StyledText {
        Layout.fillWidth: true
        visible: DesktopContext.journalError.length > 0
        text: "Infrastructure refresh failed · last observed state may be stale"
        color: Colours.palette.m3error
        wrapMode: Text.Wrap
    }

    RowLayout {
        Layout.fillWidth: true
        StyledText { Layout.fillWidth: true; text: "Infrastructure"; font.pixelSize: 21; font.weight: Font.Light }
        Chip { label: "Firewall / lab controls"; onClicked: root.navigate("", "") }
    }
    Repeater {
        model: (DesktopContext.infrastructure.vms || []).map(v => ({name: v.name, state: v.state, detail: v.uri, icon: "computer"}))
            .concat((DesktopContext.infrastructure.containers || []).map(c => ({name: c.name, state: c.state, detail: "Podman", icon: "inventory_2"})))
        delegate: RowLayout {
            id: resource
            required property var modelData
            Layout.fillWidth: true
            MaterialIcon { text: resource.modelData.icon; color: resource.modelData.state === "running" ? Colours.palette.m3success : Colours.palette.m3onSurfaceVariant }
            ColumnLayout {
                Layout.fillWidth: true
                StyledText { Layout.fillWidth: true; text: resource.modelData.name; elide: Text.ElideRight }
                StyledText { Layout.fillWidth: true; text: resource.modelData.detail; color: Colours.palette.m3onSurfaceVariant; font.pixelSize: 11; elide: Text.ElideRight }
            }
            StyledText { text: resource.modelData.state.toUpperCase(); color: resource.modelData.state === "running" ? Colours.palette.m3success : Colours.palette.m3onSurfaceVariant }
        }
    }

    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Colours.palette.m3outlineVariant }
    RowLayout {
        Layout.fillWidth: true
        StyledText { Layout.fillWidth: true; text: "Priority alerts"; font.pixelSize: 21; font.weight: Font.Light }
        Chip { label: "Journal"; onClicked: root.navigate("journal", "") }
        Chip { label: "Acknowledge"; enabled: DesktopContext.alerts.length > 0 || DesktopContext.tunnelLost; onClicked: DesktopContext.acknowledge() }
    }
    StyledText {
        Layout.fillWidth: true
        visible: DesktopContext.alerts.length === 0
        text: "No unacknowledged alerts"
        color: Colours.palette.m3onSurfaceVariant
    }
    Repeater {
        model: DesktopContext.alerts
        delegate: StyledRect {
            id: alertCard
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: alertContent.implicitHeight + 20
            radius: 7
            color: Colours.palette.m3surfaceContainerHigh
            RowLayout {
                id: alertContent
                anchors.fill: parent
                anchors.margins: 10
                MaterialIcon { text: "warning"; color: Colours.palette.m3error }
                ColumnLayout {
                    Layout.fillWidth: true
                    StyledText { Layout.fillWidth: true; text: alertCard.modelData.title; font.pixelSize: 15; wrapMode: Text.Wrap }
                    StyledText { Layout.fillWidth: true; text: alertCard.modelData.detail; color: Colours.palette.m3onSurfaceVariant; wrapMode: Text.Wrap }
                }
                ColumnLayout {
                    StyledText { text: Qt.formatDateTime(new Date(alertCard.modelData.time), "HH:mm:ss"); color: Colours.palette.m3onSurfaceVariant }
                    Chip { label: "Inspect"; onClicked: root.navigate(alertCard.modelData.kind === "network" ? "network" : "", alertCard.modelData.kind === "network" ? "tun0" : "") }
                }
            }
        }
    }

    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Colours.palette.m3outlineVariant }
    RowLayout {
        Layout.fillWidth: true
        ColumnLayout {
            Layout.fillWidth: true
            StyledText { text: "Lab workspace"; font.pixelSize: 18 }
            StyledText { Layout.fillWidth: true; text: "Optional shortcut only · 0 disables"; color: Colours.palette.m3onSurfaceVariant; wrapMode: Text.Wrap }
        }
        SpinBox {
            from: 0
            to: 99
            value: DesktopContext.labWorkspace
            onValueModified: DesktopContext.setLabWorkspace(value)
        }
        Chip { label: "Jump"; enabled: DesktopContext.labWorkspace > 0; onClicked: root.workspace() }
    }
    StyledText {
        Layout.fillWidth: true
        text: "Local observations, not remote reachability or proof of filtering. Stops may be intentional. No automatic changes to the VPN, firewall or virtual machines."
        font.pixelSize: 11
        color: Colours.palette.m3onSurfaceVariant
        wrapMode: Text.Wrap
    }

    component Metric: StyledRect {
        id: metric
        required property string label
        required property string value
        required property string detail
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: 88
        radius: 8
        color: Colours.palette.m3surfaceContainer
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            StyledText { Layout.fillWidth: true; text: metric.label; font.pixelSize: 10; font.letterSpacing: 1; elide: Text.ElideRight }
            StyledText { text: metric.value; font.pixelSize: 26; font.weight: Font.Light; color: Colours.palette.m3primary }
            StyledText { Layout.fillWidth: true; text: metric.detail; font.pixelSize: 10; color: Colours.palette.m3onSurfaceVariant; elide: Text.ElideRight }
        }
    }

    component Chip: StyledRect {
        id: chip
        required property string label
        signal clicked()
        implicitWidth: chipText.implicitWidth + 24
        implicitHeight: 34
        radius: 6
        opacity: enabled ? 1 : 0.45
        color: Colours.palette.m3surfaceContainerHigh
        StyledText { id: chipText; anchors.centerIn: parent; text: chip.label }
        StateLayer { disabled: !chip.enabled; onClicked: chip.clicked() }
    }
}
