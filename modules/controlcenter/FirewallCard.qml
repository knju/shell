pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

StyledRect {
    id: root
    required property var firewall
    property bool loaded: false
    property bool topology: false
    property string selectedHook: ""
    property var inspectedFirewall: ({})

    function inspectHook(hook: string): void {
        if (!readable)
            return;
        inspectedFirewall = firewall;
        selectedHook = hook;
    }
    readonly property bool readable: !!firewall.readable
    readonly property bool hasChains: (firewall.base_chain_count || 0) > 0
    readonly property var hooks: firewall.hooks || []
    readonly property var graphRows: {
        const rows = ["input", "forward", "output"].map(h => hooks.find(v => v.hook === h) || { hook: h, chains: 0, rules: 0, policy: "" });
        return rows.concat(hooks.filter(v => !["input", "forward", "output"].includes(v.hook)));
    }
    readonly property real scaleMax: Math.max(1, ...graphRows.map(v => v.rules || 0))
    readonly property string status: !loaded ? "Connecting" : !readable ? (firewall.service === "active" ? "Service active · rules unverified" : "Rules unverified") : hasChains ? "Base chains installed" : firewall.loaded ? "No hooked base chains" : "Empty ruleset"
    implicitHeight: content.implicitHeight + 36
    color: Colours.palette.m3surfaceContainer
    border.width: 1
    border.color: Qt.alpha(Colours.palette.m3outlineVariant, 0.7)
    radius: 12

    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                StyledText { text: "Firewall"; font.pixelSize: 24; font.weight: Font.Light }
                StyledText {
                    Layout.fillWidth: true
                    text: root.status
                    wrapMode: Text.Wrap
                    color: Colours.palette.m3onSurfaceVariant
                }
            }
            StyledRect {
                implicitWidth: 98
                implicitHeight: 32
                radius: 6
                color: Colours.palette.m3surfaceContainerHigh
                StyledText { anchors.centerIn: parent; text: root.topology ? "BARS" : "TOPOLOGY" }
                StateLayer { onClicked: root.topology = !root.topology }
            }
            Rectangle {
                implicitWidth: 40
                implicitHeight: 40
                radius: 20
                color: Colours.palette.m3surfaceContainerHigh
                MaterialIcon { anchors.centerIn: parent; text: "shield"; color: root.readable && root.hasChains ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: [
                    { label: "TABLES", value: root.firewall.table_count },
                    { label: "BASE CHAINS", value: root.firewall.base_chain_count },
                    { label: "TOTAL RULES", value: root.firewall.rule_count }
                ]
                delegate: ColumnLayout {
                    id: metric
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 2
                    StyledText { text: root.readable ? String(metric.modelData.value ?? 0) : "—"; font.pixelSize: 30; font.weight: Font.Light; color: Colours.palette.m3primary }
                    StyledText { text: metric.modelData.label; color: Colours.palette.m3onSurfaceVariant; font.pixelSize: 10; font.letterSpacing: 1 }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Colours.palette.m3outlineVariant }
        StyledText {
            visible: !root.topology
            text: "RULE DISTRIBUTION  /  NETFILTER HOOKS"
            font.pixelSize: 10
            font.letterSpacing: 1.3
            color: Colours.palette.m3onSurfaceVariant
        }
        Repeater {
            model: root.graphRows
            delegate: ColumnLayout {
                id: line
                visible: !root.topology
                required property var modelData
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    StyledText { text: line.modelData.hook.toUpperCase(); font.pixelSize: 11; font.letterSpacing: 1 }
                    Item { Layout.fillWidth: true }
                    StyledText {
                        text: !root.readable ? "—" : line.modelData.chains === 0 ? "NO BASE CHAIN" : line.modelData.rules + " rules  ·  " + (line.modelData.policy || "NO POLICY")
                        font.pixelSize: 11
                        color: Colours.palette.m3onSurfaceVariant
                    }
                }
                Rectangle {
                    id: track
                    Layout.fillWidth: true
                    implicitHeight: 13
                    radius: 3
                    color: Colours.palette.m3surfaceContainerHighest
                    Rectangle {
                        width: root.readable ? track.width * (line.modelData.rules || 0) / root.scaleMax : 0
                        height: track.height
                        radius: 3
                        color: Colours.palette.m3primary
                        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    }
                    Row {
                        anchors.fill: parent
                        Repeater {
                            model: 20
                            delegate: Item {
                                width: track.width / 20
                                height: track.height
                                Rectangle {
                                    anchors.right: parent.right
                                    width: 1
                                    height: parent.height
                                    color: Qt.alpha(Colours.palette.m3surface, 0.45)
                                }
                            }
                        }
                    }
                }
            }
        }
        FirewallTopology {
            Layout.fillWidth: true
            visible: root.topology
            firewall: root.firewall
            selectedHook: root.selectedHook
            onInspect: hook => root.inspectHook(hook)
        }
        FirewallInspector {
            Layout.fillWidth: true
            visible: root.topology && root.selectedHook.length > 0
            firewall: root.inspectedFirewall
            selectedHook: root.selectedHook
            onDismiss: root.selectedHook = ""
        }
        StyledText {
            visible: !root.topology
            Layout.fillWidth: true
            text: root.readable ? "Direct rules in hooked chains. Rules in jumped chains are included in the total, not the bars." : root.loaded ? "Cannot inspect kernel rules. Read access is required; service status alone is not proof of filtering." : "Waiting for ruleset snapshot."
            color: Colours.palette.m3onSurfaceVariant
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }
    }
}
