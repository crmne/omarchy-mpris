// Stand-in for Service.qml in the preview renders. It has the properties and
// methods the bar widget reads and no MPRIS import, so a render never sees
// or controls a real media player: it serves fictional tracks and a
// self-drawn cover that scripts/render-preview.py writes for each run.
import QtQuick

QtObject {
  id: fixture
  property bool ipcEnabled: false
  property bool playing: true
  property string selectedPlayerKey: ""
  readonly property var sourcePlayers: [{identity: "Music", trackTitle: title}, {identity: "Podcasts", trackTitle: "The night sky"}]
  function playerKey(player) { return player.identity }
  property string title: ""
  property string artist: ""
  property string album: ""
  property string artUrl: ""
  // The cover is already a local file, as the real service's artwork helper
  // leaves it, so there is nothing to fetch.
  readonly property string artSource: artUrl
  readonly property bool hasMedia: title !== "" || artist !== ""
  readonly property QtObject activePlayer: QtObject {
    readonly property bool isPlaying: fixture.playing
    readonly property bool canGoPrevious: true
    readonly property bool canGoNext: true
    readonly property bool canPlay: true
    readonly property bool canPause: true
    readonly property bool canTogglePlaying: true
    readonly property bool canSeek: true
  }

  function setArtViewer(viewer, showing) {}
  function previous() { return false }
  function next() { return false }
  function playPause() { return false }
  function seekBy(seconds) { return false }
  function raisePlayer() { return false }
}
