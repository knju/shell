pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Caelestia.Config
import Caelestia.State
import qs.components
import qs.services
import qs.utils

Item {
    id: root
    required property ShellScreen screen
    signal navigate(int page)
    readonly property var monitor: Brightness.getMonitorForScreen(screen)
    implicitHeight: body.implicitHeight

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    GridLayout {
        id: body
        width: parent.width
        columns: width >= 980 ? 3 : (width >= 650 ? 2 : 1)
        columnSpacing: 14
        rowSpacing: 14

        Section {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.alignment: Qt.AlignTop
            heading: "01 / DESKTOP"
            StyledText {
                Layout.fillWidth: true
                text: Qt.formatDateTime(clock.date, "HH:mm")
                font.pixelSize: 64
                font.weight: Font.Light
                color: Colours.palette.m3primary
            }
            StyledText {
                text: Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy")
                font.pixelSize: 16
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: SysInfo.hostname + "  /  " + SysInfo.osPrettyName
                color: Colours.palette.m3onSurfaceVariant
            }
            StyledText {
                text: "UPTIME  " + SysInfo.uptimeShort
                color: Colours.palette.m3onSurfaceVariant
            }
            StyledText { text: "WORKSPACES"; font.letterSpacing: 2 }
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: Hypr.workspaces.values.filter(w => w.id > 0).sort((a,b) => a.id-b.id)
                    delegate: Tile {
                        id: ws
                        required property var modelData
                        width: 52
                        label: String(modelData.id)
                        selected: Hypr.activeWsId === modelData.id
                        onClicked: Hypr.focusWorkspace(modelData.id)
                    }
                }
            }
            Tile { Layout.fillWidth: true; label: "SYSTEM TELEMETRY  →"; onClicked: root.navigate(1) }
            Tile { Layout.fillWidth: true; label: "LAB COMMAND DECK  →"; onClicked: root.navigate(2) }
            Tile { Layout.fillWidth: true; label: "PERSISTENT NOTES  →"; onClicked: root.navigate(3) }
        }

        Section {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.alignment: Qt.AlignTop
            heading: "02 / QUICK SETTINGS"
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                Tile { Layout.fillWidth: true; label: "WI-FI"; selected: Networking.wifiEnabled; onClicked: Networking.wifiEnabled = !Networking.wifiEnabled }
                Tile { Layout.fillWidth: true; label: "BLUETOOTH"; enabled: !!Bluetooth.defaultAdapter; selected: Bluetooth.defaultAdapter?.enabled ?? false; onClicked: { if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled; } }
                Tile { Layout.fillWidth: true; label: "DO NOT DISTURB"; selected: PersistentState.doNotDisturb; onClicked: PersistentState.doNotDisturb = !PersistentState.doNotDisturb }
                Tile { Layout.fillWidth: true; label: "KEEP AWAKE"; selected: RuntimeState.inhibitIdle; onClicked: RuntimeState.inhibitIdle = !RuntimeState.inhibitIdle }
                Tile { Layout.fillWidth: true; label: "GAME MODE"; selected: RuntimeState.gameMode; onClicked: RuntimeState.gameMode = !RuntimeState.gameMode }
                Tile { Layout.fillWidth: true; label: "MUTE"; enabled: !!Audio.sink?.audio; selected: Audio.muted; onClicked: { if (Audio.sink?.audio) Audio.sink.audio.muted = !Audio.muted; } }
            }
            StyledText { text: "OUTPUT  /  " + Math.round(Audio.volume * 100) + "%"; font.letterSpacing: 1 }
            Slider {
                Layout.fillWidth: true
                from: 0
                to: 1
                value: Audio.volume
                enabled: !!Audio.sink?.audio
                onMoved: Audio.setVolume(value)
            }
            StyledText { text: root.monitor ? "DISPLAY  /  " + Math.round(root.monitor.brightness * 100) + "%" : "DISPLAY  /  UNAVAILABLE"; font.letterSpacing: 1 }
            Slider {
                Layout.fillWidth: true
                from: 0
                to: 1
                value: root.monitor?.brightness ?? 0
                enabled: !!root.monitor
                onMoved: { if (root.monitor) root.monitor.setBrightness(value); }
            }
        }

        Section {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.alignment: Qt.AlignTop
            heading: "03 / NOW PLAYING"
            Image {
                Layout.fillWidth: true
                Layout.preferredHeight: 180
                visible: !!Players.active && status === Image.Ready
                source: Players.getArtUrl(Players.active)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
            StyledText {
                Layout.fillWidth: true
                text: Players.active?.trackTitle || "NO ACTIVE PLAYER"
                font.pixelSize: 24
                wrapMode: Text.Wrap
            }
            StyledText {
                Layout.fillWidth: true
                text: Players.active?.trackArtist || "Start music or video to connect"
                color: Colours.palette.m3onSurfaceVariant
                wrapMode: Text.Wrap
            }
            RowLayout {
                Layout.fillWidth: true
                Tile { Layout.fillWidth: true; label: "PREV"; enabled: Players.active?.canGoPrevious ?? false; onClicked: Players.active?.previous() }
                Tile { Layout.fillWidth: true; label: "PLAY / PAUSE"; enabled: Players.active?.canTogglePlaying ?? false; onClicked: Players.active?.togglePlaying() }
                Tile { Layout.fillWidth: true; label: "NEXT"; enabled: Players.active?.canGoNext ?? false; onClicked: Players.active?.next() }
            }
            StyledText { text: "NOTIFICATIONS"; font.letterSpacing: 2 }
            StyledText { text: Notifs.notClosed.length + " unread / retained"; color: Colours.palette.m3onSurfaceVariant }
            Repeater {
                model: Notifs.notClosed.slice(0, 4)
                delegate: StyledText {
                    required property var modelData
                    Layout.fillWidth: true
                    text: (modelData.appName || "APP") + " / " + (modelData.summary || "")
                    elide: Text.ElideRight
                }
            }
        }
    }

    component Section: Rectangle {
        id: section
        required property string heading
        default property alias content: stack.data
        color: Colours.palette.m3surfaceContainer
        border.color: Colours.palette.m3outlineVariant
        border.width: 1
        implicitHeight: stack.implicitHeight + 32
        ColumnLayout {
            id: stack
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 34
                color: Colours.palette.m3primary
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 10
                    text: section.heading
                    color: Colours.palette.m3onPrimary
                    font.letterSpacing: 2
                }
            }
        }
    }

    component Tile: Rectangle {
        id: tile
        required property string label
        property bool selected: false
        signal clicked()
        implicitWidth: 110
        implicitHeight: 44
        color: selected ? Colours.palette.m3primary : Colours.palette.m3surfaceContainerHigh
        border.width: 1
        border.color: Colours.palette.m3outlineVariant
        opacity: enabled ? 1 : 0.45
        StyledText {
            anchors.centerIn: parent
            text: tile.label
            color: tile.selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
            font.pixelSize: 11
        }
        StateLayer { color: Colours.palette.m3onSurface; disabled: !tile.enabled; onClicked: tile.clicked() }
    }
}
