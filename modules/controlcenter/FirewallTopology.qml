pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

Item {
    id: root
    required property var firewall
    signal inspect(string hook)
    readonly property var hooks: firewall.hooks || []
    function summary(h: string): string {
        if (!firewall.readable)
            return "UNVERIFIED";
        const entry = hooks.find(v => v.hook === h);
        return entry ? entry.chains + " chains  /  " + (entry.policy || "—") : "NO BASE CHAIN";
    }
    implicitHeight: graph.implicitHeight

    ColumnLayout {
        id: graph
        width: parent.width
        spacing: 8

        StyledText {
            Layout.fillWidth: true
            text: "PACKET PATHS  /  SELECT A HOOK TO INSPECT"
            font.pixelSize: 10
            font.letterSpacing: 1.1
            color: Colours.palette.m3onSurfaceVariant
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 3
            columnSpacing: 6
            rowSpacing: 6
            Node { Layout.column: 1; Layout.fillWidth: true; title: "Network"; detail: "Ingress"; symbol: "public"; clickable: false }
            Arrow { Layout.column: 1; Layout.fillWidth: true; label: "↓" }
            Node { Layout.column: 1; Layout.fillWidth: true; title: "Prerouting"; detail: root.summary("prerouting"); symbol: "alt_route"; onClicked: root.inspect("prerouting") }
            Arrow { Layout.column: 0; Layout.fillWidth: true; label: "↙" }
            Arrow { Layout.column: 1; Layout.fillWidth: true; label: "↓" }
            Node { Layout.column: 0; Layout.fillWidth: true; title: "Input"; detail: root.summary("input"); symbol: "south_west"; onClicked: root.inspect("input") }
            Node { Layout.column: 1; Layout.fillWidth: true; title: "Forward"; detail: root.summary("forward"); symbol: "swap_horiz"; onClicked: root.inspect("forward") }
            Node { Layout.column: 2; Layout.fillWidth: true; title: "Output"; detail: root.summary("output"); symbol: "north_east"; onClicked: root.inspect("output") }
            Arrow { Layout.column: 0; Layout.fillWidth: true; label: "↓" }
            Arrow { Layout.column: 1; Layout.fillWidth: true; label: "↓" }
            Arrow { Layout.column: 2; Layout.fillWidth: true; label: "↓" }
            Node { Layout.column: 0; Layout.fillWidth: true; title: "Local host"; detail: "Destination"; symbol: "computer"; clickable: false }
            Node { Layout.column: 1; Layout.columnSpan: 2; Layout.fillWidth: true; title: "Postrouting"; detail: root.summary("postrouting"); symbol: "alt_route"; onClicked: root.inspect("postrouting") }
            Arrow { Layout.column: 1; Layout.columnSpan: 2; Layout.fillWidth: true; label: "↓" }
            Node { Layout.column: 1; Layout.columnSpan: 2; Layout.fillWidth: true; title: "Network"; detail: "Egress"; symbol: "public"; clickable: false }
        }
        // Extra hooks (ingress, egress, bridge, etc.) remain accessible.
        Flow {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: root.hooks.filter(h => !["prerouting", "input", "forward", "output", "postrouting"].includes(h.hook))
                delegate: StyledRect {
                    id: extra
                    required property var modelData
                    implicitWidth: extraText.implicitWidth + 18
                    implicitHeight: 28
                    radius: 5
                    color: Colours.palette.m3surfaceContainerHigh
                    StyledText { id: extraText; anchors.centerIn: parent; text: extra.modelData.hook.toUpperCase() }
                    StateLayer { onClicked: root.inspect(extra.modelData.hook) }
                }
            }
        }
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: 30
            radius: 5
            color: Colours.palette.m3surfaceContainerHigh
            StyledText { anchors.centerIn: parent; text: "INSPECT ALL CHAINS  →" }
            StateLayer { onClicked: root.inspect("*") }
        }
        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Colours.palette.m3onSurfaceVariant
            font.pixelSize: 10
            text: "Logical Linux packet paths, not a live network map. Local traffic originates at Output; actual verdicts depend on the complete ordered ruleset."
        }
    }

    component Arrow: Item {
        required property string label
        implicitHeight: 13
        StyledText { anchors.centerIn: parent; text: parent.label; color: Colours.palette.m3primary; font.pixelSize: 14 }
    }

    component Node: StyledRect {
        id: node
        required property string title
        required property string detail
        required property string symbol
        property bool clickable: true
        signal clicked()
        implicitHeight: 66
        Layout.minimumWidth: 0
        radius: 7
        color: Colours.palette.m3surfaceContainerHigh
        border.width: 1
        border.color: Qt.alpha(Colours.palette.m3outlineVariant, 0.6)
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 5
            spacing: 2
            MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: node.symbol; color: Colours.palette.m3primary }
            StyledText { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: node.title; elide: Text.ElideRight }
            StyledText { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: node.detail; font.pixelSize: 9; color: Colours.palette.m3onSurfaceVariant; elide: Text.ElideRight }
        }
        StateLayer { disabled: !node.clickable || !root.firewall.readable; onClicked: node.clicked() }
    }
}
