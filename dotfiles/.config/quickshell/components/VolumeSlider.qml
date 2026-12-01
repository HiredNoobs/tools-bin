import QtQuick
import Quickshell.Services.Pipewire
import qs
import qs.services

// Mute button, a volume slider up to 100% (150% with boosting allowed, marked at 100%) and the
// percentage, amber when boosted. With a `node` it shows and sets that node's volume; without
// one it shows `volume` and `muted` as given, and the owner applies volumeSet and muteToggled.
Row {
    id: root

    property PwNode node: null
    property real volume: node?.audio?.volume ?? 0
    property bool muted: node?.audio?.muted ?? false
    // The mute button is a microphone (an input, a recording app) rather than a speaker
    property bool microphone: false

    signal volumeSet(real value)
    signal muteToggled

    onVolumeSet: value => {
        if (node?.audio)
            node.audio.volume = value;
    }
    onMuteToggled: {
        if (node?.audio)
            node.audio.muted = !muted;
    }

    spacing: 10

    PanelButton {
        id: muteButton
        anchors.verticalCenter: parent.verticalCenter
        width: 36
        icon: Theme.audioIcon(root.microphone, root.muted)
        highlighted: root.muted
        onClicked: root.muteToggled()
    }

    Slider {
        id: slider
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - muteButton.width - percentage.width - 2 * parent.spacing
        to: AudioNodes.maxVolume
        value: root.volume
        onMoved: value => root.volumeSet(value)

        // 100%: above it is boosted, and may distort
        Rectangle {
            visible: AudioNodes.maxVolume > 1
            x: slider.width / AudioNodes.maxVolume - 1
            anchors.verticalCenter: parent.verticalCenter
            width: 2
            height: 12
            radius: 1
            color: Theme.subtext
        }
    }

    // Wide enough for "150%"
    PanelText {
        id: percentage
        anchors.verticalCenter: parent.verticalCenter
        width: 42
        horizontalAlignment: Text.AlignRight
        text: `${Math.round(root.volume * 100)}%`
        color: root.volume > 1.005 ? Theme.warning : Theme.subtext
    }
}
