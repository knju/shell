pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

StyledRect {
    id: root
    required property var sample
    property var gpuSample: null
    property bool active: false
    property bool network: false
    property var previous: null
    property var a: []
    property var b: []
    property var c: []
    function push(series, v) { return series.concat([v]).slice(-60); }
    function valid(v) { return typeof v === "number" && Number.isFinite(v); }
    function latest(series) { return series.length ? series[series.length - 1] : null; }
    function rate(v) { return !valid(v) ? "—" : v >= 1048576 ? (v/1048576).toFixed(1) + " MiB/s" : (v/1024).toFixed(1) + " KiB/s"; }
    function percent(v) { return valid(v) ? Math.round(v) + "%" : "—"; }
    onActiveChanged: {
        previous = null;
        if (active) { a = []; b = []; c = []; }
    }
    onSampleChanged: {
        if (!active || !sample.resources)
            return;
        const r = sample.resources;
        const old = previous;
        previous = r;
        if (network) {
            let rx = null, tx = null;
            if (old && r.monotonic > old.monotonic && r.net_counters && old.net_counters) {
                rx = 0; tx = 0;
                let shared = 0;
                for (const name of Object.keys(r.net_counters)) {
                    const last = old.net_counters[name], now = r.net_counters[name];
                    if (!last || now.rx < last.rx || now.tx < last.tx)
                        continue;
                    rx += now.rx - last.rx; tx += now.tx - last.tx; shared++;
                }
                const elapsed = r.monotonic - old.monotonic;
                rx = shared ? rx / elapsed : null;
                tx = shared ? tx / elapsed : null;
            }
            a = push(a, rx); b = push(b, tx);
        } else {
            let cpu = null;
            if (old && valid(r.cpu_total) && valid(old.cpu_total) && valid(r.cpu_idle) && valid(old.cpu_idle) && r.cpu_total > old.cpu_total)
                cpu = Math.max(0, Math.min(100, 100 * (1 - (r.cpu_idle - old.cpu_idle) / (r.cpu_total - old.cpu_total))));
            a = push(a, cpu);
            b = push(b, valid(r.memory_percent) ? r.memory_percent : null);
            c = push(c, valid(gpuSample?.utilization) ? gpuSample.utilization : null);
        }
    }
    implicitHeight: network ? 220 : 320
    color: Colours.palette.m3surfaceContainer
    border.width: 1
    border.color: Qt.alpha(Colours.palette.m3outlineVariant, 0.7)
    radius: 12

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            StyledText { Layout.fillWidth: true; text: root.network ? "Network activity" : "Resource history"; font.pixelSize: 21; font.weight: Font.Light }
            StyledText { text: "LIVE / 30 SEC"; color: Colours.palette.m3onSurfaceVariant; font.pixelSize: 10; font.letterSpacing: 1 }
        }
        RowLayout {
            visible: root.network
            Layout.fillWidth: true
            Metric { Layout.fillWidth: true; label: root.network ? "RECEIVE" : "CPU"; value: root.network ? root.rate(root.latest(root.a)) : root.percent(root.latest(root.a)); ink: Colours.palette.m3primary }
            Metric { Layout.fillWidth: true; label: root.network ? "TRANSMIT" : "RAM"; value: root.network ? root.rate(root.latest(root.b)) : root.percent(root.latest(root.b)); ink: Colours.palette.m3tertiary }
            Metric { visible: !root.network; Layout.fillWidth: true; label: "GPU"; value: root.percent(root.latest(root.c)); ink: Colours.palette.m3secondary }
        }
        ColumnLayout {
            visible: !root.network
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 9
            UsageLane { Layout.fillWidth: true; Layout.fillHeight: true; label: "CPU"; history: root.a; ink: Colours.palette.m3primary; symbol: "memory" }
            UsageLane { Layout.fillWidth: true; Layout.fillHeight: true; label: "RAM"; history: root.b; ink: Colours.palette.m3tertiary; symbol: "storage" }
            UsageLane { Layout.fillWidth: true; Layout.fillHeight: true; label: "GPU"; history: root.c; ink: Colours.palette.m3secondary; symbol: "developer_board" }
        }
        Canvas {
            id: plot
            visible: root.network
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 92
            readonly property var palette: [Colours.palette.m3primary, Colours.palette.m3tertiary, Colours.palette.m3secondary, Colours.palette.m3outlineVariant]
            readonly property var series: [root.a, root.b, root.c]
            onSeriesChanged: requestPaint()
            onAvailableChanged: { if (available) requestPaint(); }
            onPaletteChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.strokeStyle = Qt.alpha(palette[3], 0.45);
                ctx.lineWidth = 1;
                for (let i = 0; i <= 4; i++) {
                    const y = 2 + i * (height-4)/4;
                    ctx.beginPath(); ctx.moveTo(0,y); ctx.lineTo(width,y); ctx.stroke();
                }
                const maximum = root.network ? Math.max(1024, ...root.a.filter(v => root.valid(v)), ...root.b.filter(v => root.valid(v))) : 100;
                for (let j = 0; j < (root.network ? 2 : 3); j++) {
                    const values = series[j];
                    ctx.strokeStyle = palette[j]; ctx.lineWidth = 1.8;
                    ctx.beginPath();
                    let pen = false;
                    for (let i = 0; i < values.length; i++) {
                        const v = values[i];
                        if (!root.valid(v)) { pen = false; continue; }
                        const x = width * i / Math.max(1, values.length - 1);
                        const y = height - 2 - (height - 4) * Math.max(0, Math.min(1, v / maximum));
                        if (pen) ctx.lineTo(x,y); else ctx.moveTo(x,y);
                        pen = true;
                    }
                    ctx.stroke();
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: root.network ? "All non-loopback interfaces · virtual traffic may be counted twice" : "CPU / RAM: 500 ms · GPU: 1 s · collected while open"
            color: Colours.palette.m3onSurfaceVariant
            font.pixelSize: 10
            wrapMode: Text.Wrap
        }
    }
    component UsageLane: ColumnLayout {
        id: lane
        required property string label
        required property string symbol
        required property var history
        required property color ink
        readonly property var current: root.latest(history)
        Layout.minimumHeight: 68
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            MaterialIcon { text: lane.symbol; color: lane.ink }
            StyledText { text: lane.label; font.pixelSize: 12; font.weight: Font.Medium; color: Colours.palette.m3onSurface }
            Item { Layout.fillWidth: true }
            StyledText { text: root.percent(lane.current); color: lane.ink; font.pixelSize: 19; font.weight: Font.Light }
        }
        Rectangle {
            id: gauge
            Layout.fillWidth: true
            implicitHeight: 5
            radius: 2
            color: Colours.palette.m3surfaceContainerHighest
            Rectangle {
                height: gauge.height
                width: root.valid(lane.current) ? gauge.width * Math.max(0, Math.min(1, lane.current / 100)) : 0
                radius: 2
                color: lane.ink
                Behavior on width { NumberAnimation { duration: 180 } }
            }
        }
        Canvas {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 32
            readonly property var values: lane.history
            readonly property color ink: lane.ink
            readonly property color gridInk: Colours.palette.m3outlineVariant
            onValuesChanged: requestPaint()
            onInkChanged: requestPaint()
            onGridInkChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onAvailableChanged: { if (available) requestPaint(); }
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.strokeStyle = Qt.alpha(gridInk, 0.30);
                ctx.lineWidth = 1;
                for (let i = 0; i <= 2; i++) {
                    const y = 2 + i * (height - 4) / 2;
                    ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(width, y); ctx.stroke();
                }
                ctx.strokeStyle = ink;
                ctx.lineWidth = 1.8;
                let pen = false;
                ctx.beginPath();
                for (let i = 0; i < values.length; i++) {
                    if (!root.valid(values[i])) { pen = false; continue; }
                    const x = width * i / Math.max(1, values.length - 1);
                    const y = height - 2 - (height - 4) * Math.max(0, Math.min(1, values[i] / 100));
                    if (pen) ctx.lineTo(x, y); else ctx.moveTo(x, y);
                    pen = true;
                }
                ctx.stroke();
            }
        }
    }

    component Metric: ColumnLayout {
        id: metric
        required property string label
        required property string value
        required property color ink
        spacing: 2
        StyledText { text: metric.label; color: metric.ink; font.pixelSize: 10; font.letterSpacing: 1 }
        StyledText { text: metric.value; font.pixelSize: 23; font.weight: Font.Light }
    }
}
