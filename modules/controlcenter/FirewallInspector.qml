pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.components
import qs.services

StyledRect {
    id: root
    required property var firewall
    required property string selectedHook
    signal dismiss()
    readonly property var selectedChains: {
        const all = firewall.chains || [];
        if (selectedHook === "*")
            return all;
        const result = all.filter(c => c.hook === selectedHook).sort((a,b) => (a.priority ?? 0) - (b.priority ?? 0));
        const seen = new Set(result.map(c => JSON.stringify([c.family, c.table, c.name])));
        for (let i = 0; i < result.length; ++i) {
            const c = result[i];
            for (const rule of c.rules || []) {
                for (const name of rule.targets || []) {
                    const key = JSON.stringify([c.family,c.table,name]);
                    if (seen.has(key))
                        continue;
                    const target = all.find(x => x.family === c.family && x.table === c.table && x.name === name);
                    if (target) { seen.add(key); result.push(target); }
                }
            }
        }
        return result;
    }
    implicitHeight: content.implicitHeight + 20
    radius: 8
    color: Colours.palette.m3surfaceContainerHigh

    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            StyledText {
                Layout.fillWidth: true
                text: root.selectedHook === "*" ? "All chains" : root.selectedHook.toUpperCase() + " / rules"
                font.pixelSize: 18
            }
            StyledRect {
                implicitWidth: 28; implicitHeight: 28; radius: 14
                color: Colours.palette.m3surfaceContainer
                MaterialIcon { anchors.centerIn: parent; text: "close" }
                StateLayer { onClicked: root.dismiss() }
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: "Snapshot at selection · ordered statements; later chains may change the result. Select a rule to expand its original expressions."
            color: Colours.palette.m3onSurfaceVariant
            font.pixelSize: 10
            wrapMode: Text.Wrap
        }
        StyledText {
            visible: root.selectedChains.length === 0
            Layout.fillWidth: true
            text: root.firewall.readable ? "No chains for this hook" : "Rules unavailable"
        }
        ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(360, ruleStack.implicitHeight)
            visible: root.selectedChains.length > 0
            contentWidth: availableWidth
            contentHeight: ruleStack.implicitHeight
            clip: true
            ColumnLayout {
                id: ruleStack
                width: parent.width
                spacing: 8
                Repeater {
                    model: root.selectedChains
                    delegate: ColumnLayout {
                        id: chain
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 4
                        StyledText {
                            Layout.fillWidth: true
                            text: chain.modelData.family + " / " + chain.modelData.table + " / " + chain.modelData.name
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            wrapMode: Text.Wrap
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: chain.modelData.hook ? chain.modelData.hook.toUpperCase() + " · " + (chain.modelData.type || "chain") + " · priority " + (chain.modelData.priority ?? "—") + " · default " + (chain.modelData.policy || "—").toUpperCase() : "Regular chain / referenced rules"
                            font.pixelSize: 10
                            wrapMode: Text.Wrap
                            color: Colours.palette.m3onSurfaceVariant
                        }
                        Repeater {
                            model: chain.modelData.rules || []
                            delegate: StyledRect {
                                id: rule
                                required property int index
                                required property var modelData
                                property bool expanded: false
                                Layout.fillWidth: true
                                implicitHeight: ruleContent.implicitHeight + 14
                                radius: 5
                                color: Colours.palette.m3surfaceContainer
                                ColumnLayout {
                                    id: ruleContent
                                    anchors.fill: parent
                                    anchors.margins: 7
                                    spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true
                                        StyledText { text: String(rule.index + 1).padStart(2, "0"); color: Colours.palette.m3onSurfaceVariant; font.family: "monospace" }
                                        StyledText {
                                            Layout.fillWidth: true
                                            text: rule.modelData.kind.toUpperCase()
                                            color: /drop|reject/.test(rule.modelData.kind) ? Colours.palette.m3error : /accept/.test(rule.modelData.kind) ? Colours.palette.m3success : Colours.palette.m3primary
                                            font.weight: Font.Medium
                                            wrapMode: Text.Wrap
                                        }
                                        MaterialIcon { text: rule.expanded ? "expand_less" : "expand_more" }
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: (rule.modelData.conditions || []).join("  ·  ") || "No explicit match expression"
                                        wrapMode: Text.Wrap
                                        font.family: "monospace"
                                        font.pixelSize: 11
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: (rule.modelData.statements || []).join("  →  ") || "No statement"
                                        color: Colours.palette.m3onSurfaceVariant
                                        wrapMode: Text.Wrap
                                        font.pixelSize: 11
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        visible: rule.expanded
                                        text: (rule.modelData.comment ? rule.modelData.comment + "\n\n" : "") + JSON.stringify(rule.modelData.raw, null, 2)
                                        font.family: "monospace"
                                        font.pixelSize: 10
                                        wrapMode: Text.WrapAnywhere
                                    }
                                }
                                StateLayer { onClicked: rule.expanded = !rule.expanded }
                            }
                        }
                    }
                }
            }
        }
    }
}
