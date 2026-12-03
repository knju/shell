pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.components
import qs.services

Item {
    id: root
    required property string view
    property bool active: false
    property string interfaceName: ""
    property var historySample: ({})
    property var details: ({})
    property string networkStatus: "Waiting"
    property var previous: null
    property var rates: ({})
    signal dismiss()
    signal navigate(string view, string iface)
    signal workspace()

    function refreshNetwork(): void {
        if (!active || view !== "network" || net.running)
            return;
        networkStatus = "Refreshing";
        net.exec(["python3", Quickshell.shellPath("utils/desktop_context.py"), "network"]);
    }
    onActiveChanged: {
        if (active && view === "network") refreshNetwork();
        if (active && view === "journal") DesktopContext.refresh();
        if (!active) {
            if (net.running) net.running = false;
            previous = null;
            rates = ({});
        }
    }
    onViewChanged: {
        if (active && view === "network") refreshNetwork();
        if (active && view === "journal") DesktopContext.refresh();
    }
    onHistorySampleChanged: {
        if (!active || view !== "network" || !historySample.resources)
            return;
        const now = historySample.resources;
        const old = previous;
        previous = now;
        if (!old || !old.net_counters || !now.net_counters || now.monotonic <= old.monotonic)
            return;
        const elapsed = now.monotonic - old.monotonic;
        const result = {};
        for (const name of Object.keys(now.net_counters)) {
            const a = old.net_counters[name], b = now.net_counters[name];
            if (a && b.rx >= a.rx && b.tx >= a.tx)
                result[name] = {rx: (b.rx-a.rx)/elapsed, tx: (b.tx-a.tx)/elapsed};
        }
        rates = result;
    }
    function rate(v): string {
        return typeof v !== "number" ? "—" : v >= 1048576 ? (v/1048576).toFixed(1) + " MiB/s" : (v/1024).toFixed(1) + " KiB/s";
    }

    Process {
        id: net
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.active || root.view !== "network")
                    return;
                try {
                    const value = JSON.parse(text);
                    if (value.error) throw new Error(value.error);
                    root.details = value;
                    root.networkStatus = "Snapshot";
                } catch (error) {
                    root.networkStatus = "Unavailable";
                }
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surface, 0.88)
        MouseArea { anchors.fill: parent; onClicked: root.dismiss() }
    }
    StyledRect {
        id: surface
        anchors.centerIn: parent
        width: Math.min(parent.width - 40, 1000)
        height: Math.min(parent.height - 40, root.view === "modes" ? 500 : 820)
        radius: 14
        color: Colours.palette.m3surface
        border.color: Colours.palette.m3outlineVariant
        border.width: 1
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 16
            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    StyledText { text: "CAELESTIA / CONTEXT"; font.pixelSize: 10; font.letterSpacing: 2; color: Colours.palette.m3onSurfaceVariant }
                    StyledText { text: root.view === "modes" ? "Desktop modes" : root.view === "journal" ? "Activity journal" : root.view === "lab" ? "Lab operations" : "Network intelligence"; font.pixelSize: 32; font.weight: Font.Light }
                }
                Chip { visible: root.view === "network"; label: "Refresh"; onClicked: root.refreshNetwork() }
                Chip { label: "Close"; onClicked: root.dismiss() }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Colours.palette.m3outlineVariant }
            ScrollView {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth
                contentHeight: body.implicitHeight
                ColumnLayout {
                    id: body
                    width: scroll.availableWidth
                    spacing: 12
                    ColumnLayout {
                        visible: root.view === "modes"
                        Layout.fillWidth: true
                        StyledText { Layout.fillWidth: true; text: "Active: " + DesktopContext.effectiveMode.toUpperCase(); font.pixelSize: 18; color: Colours.palette.m3primary }
                        Repeater {
                            model: [
                                {id:"auto", title:"Automatic", detail:"Lab when tun0 is up; gaming when Caelestia game mode is enabled"},
                                {id:"default", title:"Default", detail:"Normal desktop"},
                                {id:"lab", title:"Lab", detail:"Tunnel throughput, infrastructure monitoring and priority alerts"},
                                {id:"focus", title:"Focus", detail:"Do not disturb and a reduced bar"},
                                {id:"gaming", title:"Gaming", detail:"Caelestia game mode, reduced bar and slower journal polling"}
                            ]
                            delegate: StyledRect {
                                id: profile
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 58
                                radius: 8
                                color: DesktopContext.requestedMode === profile.modelData.id ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainer
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    StyledText { text: profile.modelData.title; font.pixelSize: 16; color: DesktopContext.requestedMode === profile.modelData.id ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface }
                                    StyledText { Layout.fillWidth: true; text: profile.modelData.detail; wrapMode: Text.Wrap; color: Colours.palette.m3onSurfaceVariant }
                                }
                                StateLayer { onClicked: DesktopContext.setMode(profile.modelData.id) }
                            }
                        }
                    }
                    LabContextPanel {
                        visible: root.view === "lab"
                        Layout.fillWidth: true
                        onNavigate: (view, iface) => root.navigate(view, iface)
                        onWorkspace: root.workspace()
                    }
                    ColumnLayout {
                        visible: root.view === "journal"
                        Layout.fillWidth: true
                        StyledText { Layout.fillWidth: true; text: DesktopContext.journalError || "Local history · up to 250 events · observed while the shell is running"; color: Colours.palette.m3onSurfaceVariant; wrapMode: Text.Wrap }
                        StyledText { visible: DesktopContext.events.length === 0; text: "Waiting for first events" }
                        Repeater {
                            model: root.view === "journal" ? DesktopContext.events : []
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 12
                                StyledText { text: Qt.formatDateTime(new Date(modelData.time), "dd MMM  HH:mm:ss"); color: Colours.palette.m3onSurfaceVariant; font.family: "monospace" }
                                Rectangle { width: 7; height: 7; radius: 3.5; color: Colours.palette.m3primary }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    StyledText { Layout.fillWidth: true; text: modelData.title; font.pixelSize: 15; wrapMode: Text.Wrap }
                                    StyledText { Layout.fillWidth: true; text: modelData.kind.toUpperCase() + (modelData.detail ? " / " + modelData.detail : ""); color: Colours.palette.m3onSurfaceVariant; wrapMode: Text.Wrap }
                                }
                            }
                        }
                    }
                    ColumnLayout {
                        visible: root.view === "network"
                        Layout.fillWidth: true
                        spacing: 10
                        StyledText { text: root.networkStatus + (root.interfaceName ? " / " + root.interfaceName : " / all interfaces"); color: Colours.palette.m3onSurfaceVariant }
                        Heading { label: "Interfaces / live throughput" }
                        Repeater {
                            model: (root.details.network?.interfaces || []).filter(i => !root.interfaceName || i.name === root.interfaceName)
                            delegate: RowLayout {
                                id: iface
                                required property var modelData
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    StyledText { text: iface.modelData.name + (iface.modelData.vpn ? " / VPN" : ""); font.pixelSize: 16 }
                                    StyledText { text: iface.modelData.addresses.join(", "); color: Colours.palette.m3onSurfaceVariant }
                                }
                                StyledText { text: "↓ " + root.rate(root.rates[iface.modelData.name]?.rx) + "   ↑ " + root.rate(root.rates[iface.modelData.name]?.tx) }
                            }
                        }
                        StyledText { Layout.fillWidth: true; text: "VPN status reflects an addressed tunnel interface, not remote reachability. Rates are per interface."; color: Colours.palette.m3onSurfaceVariant; wrapMode: Text.Wrap }
                        Heading { label: "DNS / resolver configuration" }
                        StyledText { Layout.fillWidth: true; text: (root.details.dns || []).join("  /  ") || "No nameservers read"; wrapMode: Text.Wrap }
                        StyledText { text: root.details.dns_status || "Waiting"; color: Colours.palette.m3onSurfaceVariant }
                        Heading { label: "Default gateways / routes" }
                        StyledText { visible: !root.details.routes && !root.details.routes6; text: "Route information unavailable"; color: Colours.palette.m3onSurfaceVariant }
                        Repeater {
                            model: (root.details.routes || []).concat(root.details.routes6 || []).filter(r => !root.interfaceName || r.dev === root.interfaceName)
                            delegate: StyledText {
                                required property var modelData
                                Layout.fillWidth: true
                                text: (modelData.dst || "default") + "  →  " + (modelData.gateway || "on-link") + "  /  " + (modelData.dev || "—") + (modelData.table ? "  ·  " + modelData.table : "")
                                font.family: "monospace"
                                wrapMode: Text.Wrap
                            }
                        }
                        Heading { label: "Listening sockets" }
                        StyledText { visible: !root.details.listeners; text: "Socket information unavailable"; color: Colours.palette.m3onSurfaceVariant }
                        Repeater {
                            model: root.view === "network" ? root.details.listeners || [] : []
                            delegate: SocketRow { required property var modelData; entry: modelData }
                        }
                        Heading { label: "Established connections" }
                        StyledText { Layout.fillWidth: true; text: "Socket snapshots are system-wide; process names may be restricted. No remote scanning."; wrapMode: Text.Wrap; color: Colours.palette.m3onSurfaceVariant }
                        StyledText { visible: !root.details.connections; text: "Connection information unavailable"; color: Colours.palette.m3onSurfaceVariant }
                        Repeater {
                            model: root.view === "network" ? root.details.connections || [] : []
                            delegate: SocketRow { required property var modelData; entry: modelData }
                        }
                    }
                }
            }
        }
    }
    component Heading: StyledText {
        required property string label
        Layout.fillWidth: true
        text: label.toUpperCase()
        font.letterSpacing: 1.4
        font.pixelSize: 11
        color: Colours.palette.m3primary
    }
    component SocketRow: ColumnLayout {
        required property var entry
        Layout.fillWidth: true
        StyledText { Layout.fillWidth: true; text: entry.protocol.toUpperCase() + "  " + entry.local + "  →  " + entry.peer; font.family: "monospace"; wrapMode: Text.Wrap }
        StyledText { Layout.fillWidth: true; text: entry.process || "Process not exposed"; font.pixelSize: 10; color: Colours.palette.m3onSurfaceVariant; wrapMode: Text.Wrap }
    }
    component Chip: StyledRect {
        id: chip
        required property string label
        signal clicked()
        implicitWidth: labelText.implicitWidth + 24
        implicitHeight: 34
        color: Colours.palette.m3surfaceContainerHigh
        radius: 6
        StyledText { id: labelText; anchors.centerIn: parent; text: chip.label }
        StateLayer { onClicked: chip.clicked() }
    }
}
