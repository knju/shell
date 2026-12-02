pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

Item {
    id: root
    required property var firewall
    property string selectedHook: ""
    signal inspect(string hook)
    readonly property var hooks: firewall.hooks || []
    function entry(h: string): var {
        return hooks.find(v => v.hook === h) || null;
    }
    function summary(h: string): string {
        if (!firewall.readable)
            return "UNVERIFIED";
        const value = entry(h);
        return value ? value.chains + (value.chains === 1 ? " chain" : " chains") + " · " + (value.policy || "—") : "No base chain";
    }
    implicitHeight: graph.implicitHeight

    ColumnLayout {
        id: graph
        width: parent.width
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            StyledText {
                Layout.fillWidth: true
                text: "NETFILTER  /  PACKET FLOW"
                font.pixelSize: 10
                font.letterSpacing: 1.2
                color: Colours.palette.m3onSurfaceVariant
            }
            StyledText {
                text: "SELECT A NODE"
                font.pixelSize: 10
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        Item {
            id: map
            Layout.fillWidth: true
            implicitHeight: width < 430 ? 250 : 242
            readonly property real topY: 28
            readonly property real midY: height / 2 - 8
            readonly property real bottomY: height - 57

            Canvas {
                id: wiring
                anchors.fill: parent
                readonly property color ink: Colours.palette.m3onSurfaceVariant
                readonly property color accent: Colours.palette.m3primary
                onInkChanged: requestPaint()
                onAccentChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onAvailableChanged: { if (available) requestPaint(); }

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    ctx.lineWidth = 1;
                    ctx.strokeStyle = Qt.alpha(ink, 0.14);
                    for (let x = 10; x < width; x += 16) {
                        for (let y = 10; y < height; y += 16)
                            ctx.strokeRect(x, y, 0.6, 0.6);
                    }

                    function path(points) {
                        ctx.strokeStyle = Qt.alpha(accent, 0.65);
                        ctx.fillStyle = Qt.alpha(accent, 0.8);
                        ctx.lineWidth = 1.35;
                        ctx.lineJoin = "round";
                        ctx.beginPath();
                        ctx.moveTo(points[0][0], points[0][1]);
                        for (let i = 1; i < points.length; i++)
                            ctx.lineTo(points[i][0], points[i][1]);
                        ctx.stroke();
                        const end = points[points.length - 1], prev = points[points.length - 2];
                        const angle = Math.atan2(end[1] - prev[1], end[0] - prev[0]);
                        ctx.beginPath();
                        ctx.moveTo(end[0], end[1]);
                        ctx.lineTo(end[0] - 6 * Math.cos(angle - 0.45), end[1] - 6 * Math.sin(angle - 0.45));
                        ctx.lineTo(end[0] - 6 * Math.cos(angle + 0.45), end[1] - 6 * Math.sin(angle + 0.45));
                        ctx.closePath();
                        ctx.fill();
                    }
                    const x = f => width * f;
                    const t = map.topY, m = map.midY, b = map.bottomY;
                    // Inbound traffic: prerouting branches to input or forwarding.
                    path([[x(.085)+15,t],[x(.29)-19,t]]);
                    path([[x(.29)+19,t],[x(.51)-19,t]]);
                    path([[x(.51)+19,t],[x(.78)-15,t]]);
                    path([[x(.29)+19,t],[x(.40),t],[x(.40),m],[x(.51)-19,m]]);
                    // Forward and local output merge at postrouting.
                    path([[x(.51)+19,m],[x(.73)-19,m]]);
                    path([[x(.085)+15,b],[x(.51)-19,b]]);
                    path([[x(.51)+19,b],[x(.62),b],[x(.62),m],[x(.73)-19,m]]);
                    path([[x(.73)+19,m],[x(.925)-15,m]]);
                }
            }

            Node { cx: .085; cy: map.topY; title: "Network"; detail: "Ingress"; symbol: "public"; hook: "" }
            Node { cx: .29; cy: map.topY; title: "Prerouting"; detail: root.summary("prerouting"); symbol: "alt_route"; hook: "prerouting" }
            Node { cx: .51; cy: map.topY; title: "Input"; detail: root.summary("input"); symbol: "south_west"; hook: "input" }
            Node { cx: .78; cy: map.topY; title: "Local host"; detail: "Destination"; symbol: "computer"; hook: "" }
            Node { cx: .51; cy: map.midY; title: "Forward"; detail: root.summary("forward"); symbol: "swap_horiz"; hook: "forward" }
            Node { cx: .73; cy: map.midY; title: "Postrouting"; detail: root.summary("postrouting"); symbol: "alt_route"; hook: "postrouting" }
            Node { cx: .925; cy: map.midY; title: "Network"; detail: "Egress"; symbol: "public"; hook: "" }
            Node { cx: .085; cy: map.bottomY; title: "Local host"; detail: "Origin"; symbol: "computer"; hook: "" }
            Node { cx: .51; cy: map.bottomY; title: "Output"; detail: root.summary("output"); symbol: "north_east"; hook: "output" }
        }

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
                    color: root.selectedHook === extra.modelData.hook ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHigh
                    StyledText { id: extraText; anchors.centerIn: parent; text: extra.modelData.hook.toUpperCase() }
                    StateLayer { disabled: !root.firewall.readable; onClicked: root.inspect(extra.modelData.hook) }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            StyledText {
                Layout.fillWidth: true
                text: "Logical packet paths · not a verdict simulation"
                font.pixelSize: 10
                color: Colours.palette.m3onSurfaceVariant
                wrapMode: Text.Wrap
            }
            StyledRect {
                implicitWidth: allText.implicitWidth + 18
                implicitHeight: 30
                radius: 5
                color: root.selectedHook === "*" ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHigh
                StyledText { id: allText; anchors.centerIn: parent; text: "ALL CHAINS  →" }
                StateLayer { disabled: !root.firewall.readable; onClicked: root.inspect("*") }
            }
        }
    }

    component Node: Item {
        id: node
        required property real cx
        required property real cy
        required property string title
        required property string detail
        required property string symbol
        required property string hook
        readonly property bool endpoint: hook.length === 0
        readonly property bool selected: !endpoint && root.selectedHook === hook
        readonly property bool installed: !endpoint && !!root.entry(hook)
        width: map.width * 0.19
        height: 66
        x: map.width * cx - width / 2
        y: cy - 19

        Rectangle {
            id: ring
            anchors.horizontalCenter: parent.horizontalCenter
            width: node.endpoint ? 30 : 38
            height: width
            y: 19 - height / 2
            radius: width / 2
            color: node.selected ? Colours.palette.m3primary : Colours.palette.m3surfaceContainer
            border.width: node.selected || hit.containsMouse ? 2 : 1
            border.color: node.selected || node.installed || hit.containsMouse ? Colours.palette.m3primary : Colours.palette.m3outlineVariant
            Rectangle {
                anchors.centerIn: parent
                width: parent.width - 8
                height: width
                radius: width / 2
                color: node.selected ? Qt.alpha(Colours.palette.m3onPrimary, 0.12) : Qt.alpha(Colours.palette.m3primary, node.installed ? 0.12 : 0.04)
            }
            MaterialIcon {
                anchors.centerIn: parent
                text: node.symbol
                color: node.selected ? Colours.palette.m3onPrimary : node.installed ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
            }
        }
        StyledText {
            id: titleText
            anchors.top: ring.bottom
            anchors.topMargin: 4
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: node.title
            font.pixelSize: 12
            font.weight: node.selected ? Font.DemiBold : Font.Normal
            color: node.selected ? Colours.palette.m3primary : Colours.palette.m3onSurface
            elide: Text.ElideRight
        }
        StyledText {
            anchors.top: titleText.bottom
            anchors.topMargin: 2
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: node.detail
            font.pixelSize: 9
            color: Colours.palette.m3onSurfaceVariant
            elide: Text.ElideRight
        }
        MouseArea {
            id: hit
            anchors.fill: parent
            enabled: !node.endpoint && root.firewall.readable
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.inspect(node.hook)
        }
    }
}
