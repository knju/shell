pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Caelestia.State
import qs.components
import qs.services

StyledRect {
    id: root
    implicitHeight: content.implicitHeight + 32
    color: Colours.palette.m3surfaceContainer
    border.color: Qt.alpha(Colours.palette.m3outlineVariant, 0.7)
    border.width: 1
    radius: 12

    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10
        StyledText { text: "Environment"; font.pixelSize: 21; font.weight: Font.Light }
        RowLayout {
            Layout.fillWidth: true
            ControlChip { Layout.fillWidth: true; icon: "do_not_disturb_on"; label: "DND"; selected: PersistentState.doNotDisturb; onClicked: PersistentState.doNotDisturb = !PersistentState.doNotDisturb }
            ControlChip { Layout.fillWidth: true; icon: "coffee"; label: "Awake"; selected: RuntimeState.inhibitIdle; onClicked: RuntimeState.inhibitIdle = !RuntimeState.inhibitIdle }
            ControlChip { Layout.fillWidth: true; icon: "volume_off"; label: "Mute"; enabled: !!Audio.sink?.audio; selected: Audio.muted; onClicked: { if (Audio.sink?.audio) Audio.sink.audio.muted = !Audio.muted; } }
        }
        RowLayout {
            Layout.fillWidth: true
            StyledText { text: "Volume"; color: Colours.palette.m3onSurfaceVariant }
            Slider {
                Layout.fillWidth: true
                from: 0
                to: 1
                value: Audio.volume
                enabled: !!Audio.sink?.audio
                onMoved: Audio.setVolume(value)
            }
            StyledText { text: Math.round(Audio.volume * 100) + "%"; font.family: "monospace" }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Colours.palette.m3outlineVariant }
        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                StyledText { Layout.fillWidth: true; text: Players.active?.trackTitle || "No media playing"; elide: Text.ElideRight }
                StyledText { Layout.fillWidth: true; text: Players.active?.trackArtist || "Media offline"; color: Colours.palette.m3onSurfaceVariant; elide: Text.ElideRight }
            }
            ControlChip { icon: "skip_previous"; label: ""; enabled: Players.active?.canGoPrevious ?? false; onClicked: Players.active?.previous() }
            ControlChip { icon: "play_arrow"; label: ""; enabled: Players.active?.canTogglePlaying ?? false; onClicked: Players.active?.togglePlaying() }
            ControlChip { icon: "skip_next"; label: ""; enabled: Players.active?.canGoNext ?? false; onClicked: Players.active?.next() }
        }
    }

    component ControlChip: StyledRect {
        id: chip
        required property string icon
        required property string label
        property bool selected: false
        signal clicked()
        implicitWidth: label.length ? 76 : 34
        implicitHeight: 40
        radius: 8
        opacity: enabled ? 1 : 0.45
        color: selected ? Colours.palette.m3primary : Colours.palette.m3surfaceContainerHigh
        Row {
            anchors.centerIn: parent
            spacing: 4
            MaterialIcon { text: chip.icon; color: chip.selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface }
            StyledText { visible: chip.label.length > 0; text: chip.label; color: chip.selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface }
        }
        StateLayer { disabled: !chip.enabled; onClicked: chip.clicked() }
    }
}
