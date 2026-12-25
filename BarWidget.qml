import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "BarGeometry.js" as BarGeometry
import "TextLimit.js" as TextLimit
import "Transport.js" as Transport

BarWidget {
  id: root
  moduleName: "crmne.mpris"

  readonly property var mediaService: serviceSource.service
  readonly property var activePlayer: mediaService ? mediaService.activePlayer : null
  readonly property bool hasMedia: mediaService ? mediaService.hasMedia : false
  readonly property string title: mediaService ? mediaService.title : ""
  readonly property string artist: mediaService ? mediaService.artist : ""
  readonly property string album: mediaService ? mediaService.album : ""
  readonly property string artSource: mediaService ? String(mediaService.artSource || "") : ""
  readonly property bool showArtist: setting("showArtist", true) === true
  readonly property bool showControls: setting("showControls", true) === true
  readonly property bool showSeekControls: setting("showSeekControls", false) === true
  readonly property bool showAlbumArt: setting("showAlbumArt", true) === true
  readonly property bool adaptiveLayout: setting("adaptiveLayout", true) === true
  readonly property int maxCharacters: Math.max(10, Math.min(120, Number(setting("maxCharacters", 48))))
  readonly property int maxLabelWidth: Math.max(80, Number(setting("maxLabelWidth", 300)))
  readonly property int configuredArtSize: Math.max(12, Number(setting("albumArtSize", 18)))
  readonly property int artSize: Math.min(configuredArtSize, Math.max(12, barSize - Style.space(6)))
  readonly property string fullDisplayText: {
    if (showArtist && artist && title) return artist + " — " + title
    return title || artist
  }
  readonly property string displayText: TextLimit.limitCharacters(fullDisplayText, maxCharacters)
  readonly property string tooltipText: {
    var text = fullDisplayText
    if (album) text += (text ? "\n" : "") + album
    if (!vertical) text += (text ? "\n" : "") + "Right-click: appearance"
    return text
  }
  readonly property int buttonWidth: Style.space(20)
  readonly property int contentSpacing: Style.space(4)
  readonly property int horizontalPadding: Style.space(12)
  readonly property int preferredLabelWidth: Math.min(maxLabelWidth, Math.ceil(label.implicitWidth))
  readonly property int minimumAdaptiveLabelWidth: Math.min(preferredLabelWidth, Style.space(80))
  property real adaptiveWidthBudget: 0
  readonly property int adaptiveStage: calculateAdaptiveStage()
  readonly property bool previousNextVisible: !vertical && showControls && adaptiveStage === 0
  readonly property bool seekVisible: previousNextVisible && showSeekControls
  readonly property bool playPauseVisible: vertical || (showControls && (adaptiveStage <= 1 || adaptiveStage === 4))
  readonly property bool albumArtVisible: !vertical && showAlbumArt
    && (adaptiveStage <= 2 || (adaptiveStage === 4 && !showControls))
  readonly property bool labelVisible: !vertical && displayText !== ""
    && (adaptiveStage <= 3 || (adaptiveStage === 4 && !showControls && !showAlbumArt))
  readonly property int effectiveLabelWidth: calculateEffectiveLabelWidth()

  property bool settingsOpen: false
  readonly property bool opened: settingsOpen

  visible: hasMedia
  implicitWidth: {
    if (!hasMedia) return 0
    if (vertical) return barSize
    var desired = contents.implicitWidth > 0 ? contents.implicitWidth + horizontalPadding : 0
    return adaptiveLayout ? Math.min(desired, adaptiveWidthBudget) : desired
  }
  implicitHeight: barSize
  clip: !vertical && adaptiveLayout

  Behavior on implicitWidth {
    enabled: !root.adaptiveLayout || root.vertical
    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
  }

  Timer {
    interval: 250
    running: root.visible && !root.vertical && root.adaptiveLayout
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refreshAdaptiveWidthBudget()
  }

  onBarChanged: Qt.callLater(refreshAdaptiveWidthBudget)

  // Tell the service whether this widget shows the cover, so it is fetched
  // only while one does. A widget moving to another service leaves the old one.
  property var artViewerService: null

  function syncArtViewer() {
    if (artViewerService && artViewerService !== mediaService && artViewerService.setArtViewer)
      artViewerService.setArtViewer(root, false)
    artViewerService = mediaService
    if (mediaService && mediaService.setArtViewer) mediaService.setArtViewer(root, albumArtVisible)
  }

  onMediaServiceChanged: syncArtViewer()
  onAlbumArtVisibleChanged: syncArtViewer()
  Component.onCompleted: syncArtViewer()
  Component.onDestruction: {
    if (artViewerService && artViewerService.setArtViewer) artViewerService.setArtViewer(root, false)
  }

  ServiceSource {
    id: serviceSource
    bar: root.bar
    serviceId: root.moduleName
    // The shell's own instance keeps the IPC target.
    fallback: Component { Service { ipcEnabled: false } }
  }

  function previous() {
    if (mediaService) mediaService.previous()
  }

  function playPause() {
    if (mediaService) mediaService.playPause()
  }

  function next() {
    if (mediaService) mediaService.next()
  }

  function raisePlayer() {
    if (mediaService) mediaService.raisePlayer()
  }

  function seekBy(seconds) {
    if (mediaService) mediaService.seekBy(seconds)
  }

  function widthFor(buttonCount, includeArt, includeLabel, labelWidth) {
    var count = buttonCount + (includeArt ? 1 : 0) + (includeLabel ? 1 : 0)
    if (count === 0) return 0
    return horizontalPadding
      + buttonCount * buttonWidth
      + (includeArt ? artSize : 0)
      + (includeLabel ? labelWidth : 0)
      + Math.max(0, count - 1) * contentSpacing
  }

  // Omarchy currently anchors its left, center, and right bar groups
  // independently. Measure the span left between this group and the other
  // groups so this widget can volunteer its own width before they overlap.
  function calculateAdaptiveWidthBudget() {
    if (vertical || !adaptiveLayout) return 100000

    var window = null
    try {
      window = root.QsWindow.window
    } catch (e) {
    }
    return BarGeometry.widthBudget(root, window ? window.contentItem : null,
      Style.space(8), Style.space(8))
  }

  function refreshAdaptiveWidthBudget() {
    var next = calculateAdaptiveWidthBudget()
    if (Math.abs(next - adaptiveWidthBudget) >= 1) adaptiveWidthBudget = next
  }

  function calculateAdaptiveStage() {
    if (vertical || !adaptiveLayout) return 0

    var hasLabel = displayText !== ""
    var labelFloor = hasLabel ? minimumAdaptiveLabelWidth : 0
    var buttons = showControls ? (showSeekControls ? 5 : 3) : 0
    var budget = adaptiveWidthBudget

    if (budget >= widthFor(buttons, showAlbumArt, hasLabel, labelFloor)) return 0
    if (showControls && budget >= widthFor(1, showAlbumArt, hasLabel, labelFloor)) return 1
    if (budget >= widthFor(0, showAlbumArt, hasLabel, labelFloor)) return 2
    if (budget >= widthFor(0, false, hasLabel, labelFloor)) return 3
    var fallbackWidth = widthFor(showControls ? 1 : 0, !showControls && showAlbumArt,
      !showControls && !showAlbumArt && hasLabel, 1)
    return budget >= fallbackWidth ? 4 : 5
  }

  function calculateEffectiveLabelWidth() {
    if (!labelVisible) return 0
    if (!adaptiveLayout) return preferredLabelWidth

    var buttons = (previousNextVisible ? 2 : 0) + (seekVisible ? 2 : 0) + (playPauseVisible ? 1 : 0)
    var fixedWidth = widthFor(buttons, albumArtVisible, true, 0)
    return Math.max(0, Math.min(preferredLabelWidth,
      Math.floor(adaptiveWidthBudget - fixedWidth)))
  }

  function close() {
    settingsOpen = false
  }

  function open() {
    settingsOpen = true
  }

  function toggle() {
    settingsOpen = !settingsOpen
  }

  function previewSetting(key, value) {
    var next = Object.assign({}, settings || {})
    next[key] = value
    settings = next
  }

  function saveSetting(key, value) {
    previewSetting(key, value)
    if (bar && bar.shell && typeof bar.shell.updateEntryInline === "function")
      bar.shell.updateEntryInline(moduleName, settings)
  }

  function wheelAction(wheel) {
    if (wheel.angleDelta.y > 0) previous()
    else if (wheel.angleDelta.y < 0) next()
  }

  Row {
    id: contents
    anchors.centerIn: parent
    spacing: Style.space(4)

    TransportButton {
      iconText: "󰒮"
      tooltip: "Previous"
      enabled: !!(root.activePlayer && root.activePlayer.canGoPrevious)
      visible: root.previousNextVisible
      onTriggered: root.previous()
    }

    TransportButton {
      iconText: "󰴪"
      tooltip: "Back " + Transport.SEEK_STEP + " seconds"
      enabled: !!(root.activePlayer && root.activePlayer.canSeek)
      visible: root.seekVisible
      onTriggered: root.seekBy(-Transport.SEEK_STEP)
    }

    TransportButton {
      iconText: root.activePlayer && root.activePlayer.isPlaying ? "󰏤" : "󰐊"
      tooltip: root.activePlayer && root.activePlayer.isPlaying ? "Pause" : "Play"
      enabled: !!(root.activePlayer && (root.activePlayer.canPlay || root.activePlayer.canPause || root.activePlayer.canTogglePlaying))
      visible: root.playPauseVisible
      onTriggered: root.playPause()
    }

    TransportButton {
      iconText: "󰵱"
      tooltip: "Forward " + Transport.SEEK_STEP + " seconds"
      enabled: !!(root.activePlayer && root.activePlayer.canSeek)
      visible: root.seekVisible
      onTriggered: root.seekBy(Transport.SEEK_STEP)
    }

    TransportButton {
      iconText: "󰒭"
      tooltip: "Next"
      enabled: !!(root.activePlayer && root.activePlayer.canGoNext)
      visible: root.previousNextVisible
      onTriggered: root.next()
    }

    Item {
      id: artContainer
      width: root.artSize
      height: root.artSize
      anchors.verticalCenter: parent.verticalCenter
      visible: root.albumArtVisible

      Rectangle {
        anchors.fill: parent
        radius: Style.space(3)
        color: root.bar ? Style.normalFillFor(root.bar.barForeground, Commons.Color.accent) : "transparent"
      }

      Image {
        id: cover
        anchors.fill: parent
        anchors.margins: 1
        source: root.artSource
        sourceSize.width: Math.round(width * Screen.devicePixelRatio)
        sourceSize.height: Math.round(height * Screen.devicePixelRatio)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        smooth: true
      }

      // Centered by its ink at the bar's icon size, as Omarchy's own bar
      // icons are, inside the smallest artwork too.
      OpticalGlyph {
        anchors.fill: parent
        visible: root.artSource === "" || cover.status === Image.Error
        text: "󰝚"
        color: root.bar ? root.bar.barForeground : Commons.Color.foreground
        fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
        fontSize: Style.bar.iconFont
        paintedSize: Math.min(Style.bar.iconSize, root.artSize - Style.space(4))
      }

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(mouse) {
          if (mouse.button === Qt.MiddleButton) root.previous()
          else if (mouse.button === Qt.RightButton) root.toggle()
          else root.raisePlayer()
        }
        onWheel: function(wheel) { root.wheelAction(wheel) }
        onEntered: if (root.bar) root.bar.showTooltip(artContainer, root.tooltipText)
        onExited: if (root.bar) root.bar.hideTooltip(artContainer)
      }
    }

    Item {
      id: labelClip
      width: root.effectiveLabelWidth
      height: Math.max(root.artSize, label.implicitHeight)
      anchors.verticalCenter: parent.verticalCenter
      visible: root.labelVisible
      clip: true

      Text {
        id: label
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.displayText
        textFormat: Text.PlainText
        color: root.bar ? root.bar.barForeground : Commons.Color.foreground
        opacity: root.activePlayer && root.activePlayer.isPlaying ? 0.92 : 0.58
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.body
        elide: Text.ElideRight

        Behavior on opacity { NumberAnimation { duration: 140 } }
      }

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(mouse) {
          if (mouse.button === Qt.MiddleButton) root.previous()
          else if (mouse.button === Qt.RightButton) root.toggle()
          else root.raisePlayer()
        }
        onWheel: function(wheel) { root.wheelAction(wheel) }
        onEntered: if (root.bar) root.bar.showTooltip(labelClip, root.tooltipText)
        onExited: if (root.bar) root.bar.hideTooltip(labelClip)
      }
    }
  }

  PopupCard {
    id: settingsPopup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.settingsOpen
    contentWidth: fittedContentWidth(Style.space(330))
    contentHeight: fittedContentHeight(settingsColumn.implicitHeight)

    Flickable {
      id: settingsScroll
      anchors.fill: parent
      contentWidth: width
      contentHeight: settingsColumn.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      interactive: contentHeight > height

      Column {
        id: settingsColumn
        width: settingsScroll.width
        spacing: Style.space(10)

        Text {
          text: "NOW PLAYING"
          color: root.bar ? root.bar.foreground : Commons.Color.foreground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        Text {
          width: parent.width
          text: root.fullDisplayText || "No track metadata"
          textFormat: Text.PlainText
          color: root.bar ? Qt.darker(root.bar.foreground, 1.45) : Commons.Color.foreground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }

        Repeater {
          model: {
            var service = root.mediaService
            var players = service && service.sourcePlayers ? Transport.choices(Array.from(service.sourcePlayers)) : []
            return players.length > 0 ? [null].concat(players) : []
          }
          delegate: Rectangle {
            required property var modelData
            readonly property string keyName: modelData ? root.mediaService.playerKey(modelData) : ""
            readonly property bool chosen: root.mediaService.selectedPlayerKey === keyName
            width: settingsColumn.width
            height: Style.space(28)
            radius: Style.cornerRadius
            color: chosen || pointer.containsMouse || activeFocus ? Util.alpha(Commons.Color.accent, 0.16) : "transparent"
            activeFocusOnTab: true
            Accessible.role: Accessible.RadioButton
            Accessible.name: playerText.text
            Accessible.checked: chosen
            function choose() { root.mediaService.selectedPlayerKey = keyName }
            Accessible.onPressAction: choose()
            Keys.onReturnPressed: choose()
            Keys.onSpacePressed: choose()
            Text {
              id: playerText
              anchors.fill: parent
              anchors.leftMargin: Style.space(6)
              textFormat: Text.PlainText
              text: parent.modelData ? String(parent.modelData.identity || parent.keyName) + " · " + String(parent.modelData.trackTitle || parent.modelData.trackArtist || "") : "Automatic"
              verticalAlignment: Text.AlignVCenter
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
              font.bold: parent.chosen
              color: Commons.Color.foreground
              elide: Text.ElideRight
            }
            MouseArea { id: pointer; anchors.fill: parent; hoverEnabled: true; onClicked: parent.choose() }
          }
        }

        PanelSeparator {
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
        }

        SettingSlider {
          label: "Maximum characters"
          suffix: ""
          minimum: 10
          maximum: 120
          step: 1
          currentValue: Number(root.setting("maxCharacters", 48))
          onPreviewed: function(value) { root.previewSetting("maxCharacters", Math.round(value)) }
          onCommitted: function(value) { root.saveSetting("maxCharacters", Math.round(value)) }
        }

        SettingSlider {
          label: "Maximum label width"
          suffix: "px"
          minimum: 80
          maximum: 600
          step: 10
          currentValue: Number(root.setting("maxLabelWidth", 300))
          onPreviewed: function(value) { root.previewSetting("maxLabelWidth", Math.round(value / 10) * 10) }
          onCommitted: function(value) { root.saveSetting("maxLabelWidth", Math.round(value / 10) * 10) }
        }

        SettingSlider {
          label: "Album art size"
          suffix: "px"
          minimum: 12
          maximum: 22
          step: 1
          currentValue: Number(root.setting("albumArtSize", 18))
          onPreviewed: function(value) { root.previewSetting("albumArtSize", Math.round(value)) }
          onCommitted: function(value) { root.saveSetting("albumArtSize", Math.round(value)) }
        }

        Toggle {
          width: parent.width
          label: "Adapt to available space"
          description: "Shrink this widget before bar sections overlap."
          checked: root.adaptiveLayout
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          accent: Commons.Color.accent
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          onClicked: root.saveSetting("adaptiveLayout", !root.adaptiveLayout)
        }

        Toggle {
          width: parent.width
          label: "Show transport controls"
          description: "Previous, play/pause, and next buttons."
          checked: root.showControls
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          accent: Commons.Color.accent
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          onClicked: root.saveSetting("showControls", !root.showControls)
        }

        Toggle {
          width: parent.width
          label: "Show seek buttons"
          description: "Back and forward " + Transport.SEEK_STEP + " seconds, with the transport controls."
          checked: root.showSeekControls
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          accent: Commons.Color.accent
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          onClicked: root.saveSetting("showSeekControls", !root.showSeekControls)
        }

        Toggle {
          width: parent.width
          label: "Show album art"
          description: "Keep artwork beside the track label when space allows."
          checked: root.showAlbumArt
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          accent: Commons.Color.accent
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          onClicked: root.saveSetting("showAlbumArt", !root.showAlbumArt)
        }

        Toggle {
          width: parent.width
          label: "Show artist"
          description: "Place the artist before the track title."
          checked: root.showArtist
          foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
          accent: Commons.Color.accent
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          onClicked: root.saveSetting("showArtist", !root.showArtist)
        }
      }
    }
  }

  component TransportButton: Item {
    id: button

    required property string iconText
    property string tooltip: ""
    signal triggered()

    implicitWidth: Style.space(20)
    implicitHeight: root.artSize
    opacity: enabled ? 1.0 : 0.32

    Behavior on opacity { NumberAnimation { duration: 120 } }

    Rectangle {
      anchors.fill: parent
      radius: Style.space(4)
      color: mouse.containsMouse && button.enabled
        ? Style.hoverFillFor(root.bar ? root.bar.barForeground : Commons.Color.foreground, Commons.Color.accent)
        : "transparent"
    }

    // A Text centered in the button centers its line box, and each glyph
    // sits differently in it. Center the painted glyph at the bar's icon
    // size instead, as BarIconButton does.
    OpticalGlyph {
      anchors.fill: parent
      text: button.iconText
      color: root.bar ? root.bar.barForeground : Commons.Color.foreground
      fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
      fontSize: Style.bar.iconFont
      paintedSize: Style.bar.iconSize
    }

    MouseArea {
      id: mouse
      anchors.fill: parent
      enabled: true
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: button.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: function(event) {
        if (event.button === Qt.RightButton) root.toggle()
        else if (button.enabled) button.triggered()
      }
      onWheel: function(wheel) { root.wheelAction(wheel) }
      onEntered: if (root.bar && button.tooltip) root.bar.showTooltip(button, button.tooltip)
      onExited: if (root.bar) root.bar.hideTooltip(button)
    }
  }

  component SettingSlider: Column {
    id: sliderSetting

    required property string label
    property string suffix: ""
    required property real minimum
    required property real maximum
    required property real step
    required property real currentValue

    signal previewed(real value)
    signal committed(real value)

    width: parent ? parent.width : implicitWidth
    spacing: Style.space(5)

    Item {
      width: parent.width
      implicitHeight: Math.max(settingLabel.implicitHeight, settingValue.implicitHeight)

      Text {
        id: settingLabel
        anchors.left: parent.left
        text: sliderSetting.label
        color: root.bar ? root.bar.foreground : Commons.Color.foreground
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.body
      }

      Text {
        id: settingValue
        anchors.right: parent.right
        text: Math.round(slider.dragging ? slider.liveValue : sliderSetting.currentValue) + sliderSetting.suffix
        color: root.bar ? Qt.darker(root.bar.foreground, 1.35) : Commons.Color.foreground
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.caption
      }
    }

    PanelSlider {
      id: slider
      width: parent.width
      bar: root.bar
      minimum: sliderSetting.minimum
      maximum: sliderSetting.maximum
      step: sliderSetting.step
      integer: true
      value: sliderSetting.currentValue
      onMoved: function(value) { sliderSetting.previewed(value) }
      onReleased: function(value) { sliderSetting.committed(value) }
    }
  }
}
