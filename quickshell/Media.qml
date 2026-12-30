import QtQuick
import Quickshell.Services.Mpris

QtObject {
    // Remember the last playing source when all players are paused.
    property string lastPlaying: ""
    readonly property var player: {
        const players = Mpris.players.values
        return players.find(p => p.isPlaying)
            || players.find(p => p.dbusName === lastPlaying) || players[0] || null
    }
    readonly property bool active: !!player
    readonly property bool playing: !!player?.isPlaying
    readonly property string title: player?.trackTitle || player?.identity || ""
    readonly property string artist: player?.trackArtist || ""
    readonly property string playingName: playing ? player.dbusName : ""
    onActiveChanged: if (!active && Ui.mediaScreen) Ui.mediaScreen = null
    onPlayingNameChanged: if (playingName) lastPlaying = playingName
}
