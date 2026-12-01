// Renders the media widget on a made-up desktop for the README and
// marketplace images. No media player is involved: the plugin's Service.qml
// is swapped for a fixture with no MPRIS import (scripts/preview/Service.qml)
// that serves one fictional track and a self-drawn cover. The desktop is a
// full-screen layer holding the theme's wallpaper and a stand-in for the
// Omarchy bar, with the real widget in it; its appearance panel opens
// beneath it as it does on a real bar. Run through scripts/render-preview.py,
// which sets the device scale and builds the plugin directory.
//
// MPRIS_PREVIEW_SHOTS lists the shots, each "<kind>:<state>", where the
// state is playing, paused or seek (playing, with the seek buttons on):
//   desktop:playing   the desktop and, separately, the open panel's card
//   bar:paused        the widget alone, panel closed
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "plugin" as Plugin

ShellRoot {
  id: shell

  readonly property string outDir: Quickshell.env("MPRIS_PREVIEW_OUT")
  readonly property string wallpaper: Quickshell.env("MPRIS_PREVIEW_WALLPAPER") || ""
  readonly property string cover: Quickshell.env("MPRIS_PREVIEW_COVER") || ""
  readonly property var shots: String(Quickshell.env("MPRIS_PREVIEW_SHOTS") || "bar:playing").split(",")

  // ---- A fictional track, by a made-up artist.
  Plugin.Service {
    id: service
    artist: "Lumen Harbor"
    title: "Northbound Static"
    album: "Small Hours Radio"
    artUrl: shell.cover ? "file://" + shell.cover : ""
  }

  // ---- Stand-in for the bar's PluginBarApi, which the shell hands every
  // installed widget, with the plugin's service hosted as the shell hosts it.
  PluginBarApi {
    id: fakeBar
    pluginId: "crmne.mpris"
    moduleName: "crmne.mpris"
    shell: QtObject {
      function serviceFor(id) { return id === "crmne.mpris" ? service : null }
      function updateEntryInline(id, entry) { return true }
    }
    foreground: Commons.Color.popups.text
    barForeground: Commons.Color.bar.text
    background: Commons.Color.bar.background
    urgent: Commons.Color.bar.active
    fontFamily: Style.font.family
    barSize: Style.bar.sizeHorizontal
    foregroundAnimationEnabled: false
    _requestPopout: function(owner) { activePopout = owner }
    _releasePopout: function(owner) { if (activePopout === owner) activePopout = null }
  }

  // A glyph in the bar, drawn the way Omarchy's status icons are.
  component BarGlyph: Text {
    property bool dim: false
    width: Style.bar.iconSlot
    height: fakeBar.barSize
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    color: Commons.Color.bar.text
    opacity: dim ? 0.5 : 1
    font.family: Style.font.family
    font.pixelSize: Style.bar.iconFont
  }

  // The desktop: the theme's wallpaper under a bar laid out like Omarchy's
  // default one, with the widget in the right section before the status
  // icons. A layer-shell surface that takes no keyboard focus, so nothing on
  // the real desktop is retiled or loses input.
  PanelWindow {
    id: desktop
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: Commons.Color.background
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "mpris-preview"

    Item {
      id: desktopContent
      anchors.fill: parent

      Image {
        anchors.fill: parent
        source: shell.wallpaper ? "file://" + shell.wallpaper : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        smooth: true
        mipmap: true
      }

      Rectangle {
        id: barStrip
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: fakeBar.barSize
        color: Commons.Color.bar.background

        Row {
          anchors { left: parent.left; leftMargin: Style.space(4); verticalCenter: parent.verticalCenter }
          BarGlyph { text: ""; font.family: "omarchy" }
          Repeater {
            model: 5
            BarGlyph {
              required property int index
              width: Style.space(20)
              text: index === 0 ? "󱓻" : String(index + 1)
              dim: index > 2
            }
          }
        }

        Text {
          anchors.centerIn: parent
          text: "Tuesday 21:40"
          color: Commons.Color.bar.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        Row {
          anchors { right: parent.right; rightMargin: Style.space(4); top: parent.top; bottom: parent.bottom }
          spacing: Style.space(6)

          Plugin.BarWidget {
            id: widget
            height: parent.height
            bar: fakeBar
            fixedEdge: "end"
            settings: ({})
          }

          Row {
            height: parent.height
            BarGlyph { text: "󰂯" }
            BarGlyph { text: "󰕾" }
            BarGlyph { text: "󰤨" }
            BarGlyph { text: "󰁹" }
          }
        }
      }
    }
  }

  // The widget's appearance panel: its PopupCard and the card inside it.
  function popup() {
    var data = widget.data
    for (var i = 0; i < data.length; i++) {
      if (data[i] && typeof data[i].fittedContentWidth === "function") return data[i]
    }
    return null
  }
  function cardItem() {
    var p = shell.popup()
    var card = p && p.contentItem.length ? p.contentItem[0] : null
    while (card && card.borderSpec === undefined) card = card.parent
    return card
  }

  // Grabs come out at the window's device scale, so as sharp as the screen.
  function grab(item, name, next) {
    item.grabToImage(function(result) {
      result.saveToFile(shell.outDir + "/" + name + ".png")
      next()
    })
  }

  function show(state) {
    service.playing = state !== "paused"
    widget.settings = { showSeekControls: state === "seek" }
  }

  // One shot at a time: set it up, let it settle, capture, move on.
  property int shot: -1
  property int attempts: 0
  function nextShot() {
    shot++
    attempts = 0
    if (shot >= shots.length) { widget.close(); Qt.quit(); return }
    var parts = String(shots[shot]).split(":")
    shell.show(parts[1])
    if (parts[0] === "desktop") {
      // A hover-mode card takes no Hyprland focus grab, so the render never
      // takes input from the real desktop. It looks the same.
      shell.popup().triggerMode = "hover"
      widget.open()
    } else {
      widget.close()
    }
    settle.start()
  }
  function capture() {
    var parts = String(shots[shot]).split(":")
    var kind = parts[0], state = parts[1]
    var card = shell.cardItem()
    var coverReady = widget.artSource === "" || shell.findCover(widget)
    if ((kind === "desktop" && (!card || card.height < 100 || card.opacity < 1)) || !coverReady) {
      if (++attempts > 20) { console.error("MPRIS-PREVIEW-ERROR shot did not settle: " + shots[shot]); Qt.quit(); return }
      settle.start()
      return
    }
    if (kind === "bar") {
      shell.grab(widget, "bar-" + state, shell.nextShot)
      return
    }
    // The desktop and the card are separate windows: grab both and log
    // where the card sits on the desktop, for render-preview.py to stack.
    // The card fills its popup, which sits where its anchor rect says, in
    // the desktop window's coordinates.
    var p = shell.popup()
    var g = { x: p.anchor.rect.x + card.x, y: p.anchor.rect.y + card.y }
    var w = widget.mapToItem(desktopContent, 0, 0)
    var origin = { x: 0, y: 0 }
    console.log("MPRIS-GEOMETRY " + JSON.stringify({
      name: kind + "-" + state,
      card: { x: g.x - origin.x, y: g.y - origin.y, width: card.width, height: card.height },
      widget: { x: w.x - origin.x, y: w.y - origin.y, width: widget.width, height: widget.height },
      desktop: { width: desktop.width, height: desktop.height }, bar: { height: barStrip.height }
    }))
    shell.grab(desktopContent, kind + "-" + state, function() {
      shell.grab(card, kind + "-" + state + "-card", shell.nextShot)
    })
  }

  // True once the widget's cover Image has loaded.
  function findCover(item) {
    if (!item) return false
    if (item.status !== undefined && item.sourceSize !== undefined && String(item.source) !== "")
      return item.status === Image.Ready
    var kids = item.children || []
    for (var i = 0; i < kids.length; i++) if (findCover(kids[i])) return true
    return false
  }

  Timer { id: settle; interval: 900; onTriggered: shell.capture() }
  Timer { interval: 1200; running: true; onTriggered: shell.nextShot() }
}
