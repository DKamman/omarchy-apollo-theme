import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons

// Apollo's desktop layer, drawn between the wallpaper and the windows:
//  - a fixed dark gradient from the top edge behind the clear bar, reaching
//    far enough down that the big clock reads on any wallpaper;
//  - a big HH MM flip (rolodex) clock, centred near the top, only on an
//    empty workspace;
//  - the mirrored gradient up from the bottom edge behind the dock, also only
//    on an empty workspace.
// Windows always lie over all of it. It takes no input.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property color ink: "#ededed"
  readonly property string family: "Inter"
  // cubic-bezier(.2,.8,.2,1), the theme's UI easing
  readonly property var ease: [0.2, 0.8, 0.2, 1, 1, 1]

  property string timeText: Qt.formatTime(new Date(), "HH:mm")
  readonly property string hoursText: timeText.slice(0, 2)
  readonly property string minutesText: timeText.slice(3, 5)

  Timer {
    // Ticks on the minute: wake at the next whole minute, then every minute.
    id: minuteTimer
    running: true
    repeat: false
    interval: 60000 - (Date.now() % 60000) + 50
    onTriggered: {
      root.timeText = Qt.formatTime(new Date(), "HH:mm")
      interval = 60000 - (Date.now() % 60000) + 50
      start()
    }
  }

  component Gradient5: Gradient {
    GradientStop { position: 0.00; color: Qt.rgba(0, 0, 0, 0.65) }
    GradientStop { position: 0.28; color: Qt.rgba(0, 0, 0, 0.41) }
    GradientStop { position: 0.58; color: Qt.rgba(0, 0, 0, 0.17) }
    GradientStop { position: 0.82; color: Qt.rgba(0, 0, 0, 0.05) }
    GradientStop { position: 1.00; color: Qt.rgba(0, 0, 0, 0.00) }
  }

  // A half card showing one half of a flip card's value.
  component Half: Item {
    id: h
    property Item card: null
    property string text: ""
    property bool lower: false
    property real shade: 0
    width: card ? card.width : 0
    height: card ? card.half : 0
    clip: true
    Rectangle {
      width: h.card ? h.card.width : 0
      height: h.card ? h.card.height : 0
      y: h.lower && h.card ? -h.card.half : 0
      radius: 14
      color: h.card ? h.card.face : "transparent"
      border.width: 1
      border.color: h.card ? h.card.edge : "transparent"
      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: h.text
        color: "#ededed"
        font.family: "Inter"
        font.weight: Font.Medium
        font.pixelSize: h.card ? h.card.px : 12
        font.letterSpacing: h.card ? -0.03 * h.card.px : 0
        font.features: { "tnum": 1 }
      }
      Rectangle { anchors.fill: parent; radius: parent.radius; color: "black"; opacity: h.shade }
    }
  }

  // One card of the flip (rolodex) clock. When its value changes the top
  // half folds down over the old value, then the bottom half of the new value
  // falls into place, like a split-flap display.
  component FlipCard: Item {
    id: card
    property string value: ""
    property int px: 104
    property string current: ""
    property string previous: ""
    readonly property real half: Math.round(height / 2)
    readonly property color face: Qt.rgba(32 / 255, 32 / 255, 40 / 255, 0.78)
    readonly property color edge: Qt.rgba(0.929, 0.929, 0.929, 0.16)
    property real topAngle: 90
    property real bottomAngle: 0
    readonly property bool flipping: flip.running

    width: Math.round(px * 1.42)
    height: Math.round(px * 1.32)

    Component.onCompleted: { current = value; previous = value }
    onValueChanged: {
      if (!current) { current = value; previous = value; return }
      if (value === current) return
      flip.stop()
      previous = current
      current = value
      topAngle = 0
      bottomAngle = -90
      flip.start()
    }

    SequentialAnimation {
      id: flip
      NumberAnimation { target: card; property: "topAngle"; from: 0; to: 90; duration: Style.duration(260); easing.type: Easing.InQuad }
      NumberAnimation { target: card; property: "bottomAngle"; from: -90; to: 0; duration: Style.duration(320); easing.type: Easing.OutCubic }
      ScriptAction { script: card.previous = card.current }
    }

    // Static halves: new value on top, old value below until the flap lands.
    Half { card: card; text: card.current }
    Half { card: card; y: card.half; lower: true; text: card.flipping ? card.previous : card.current }

    // Top flap: the old value's top half folding down.
    Half {
      card: card
      visible: card.topAngle < 90
      text: card.previous
      shade: card.topAngle / 90 * 0.45
      transform: Rotation { origin.y: card.half; axis { x: 1; y: 0; z: 0 } angle: -card.topAngle }
    }
    // Bottom flap: the new value's bottom half falling into place.
    Half {
      card: card
      y: card.half
      lower: true
      visible: card.bottomAngle > -90
      text: card.current
      shade: -card.bottomAngle / 90 * 0.45
      transform: Rotation { origin.y: 0; axis { x: 1; y: 0; z: 0 } angle: -card.bottomAngle }
    }

    // The split between the halves.
    Rectangle { y: card.half - 1; width: card.width; height: 2; color: Qt.rgba(0, 0, 0, 0.45) }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      PanelWindow {
        id: win
        required property var modelData
        screen: modelData

        readonly property var monitor: Hyprland.monitorFor(screen)
        readonly property var workspace: monitor ? monitor.activeWorkspace : null
        readonly property int workspaceId: workspace ? workspace.id : -1
        readonly property bool empty: {
          var tl = Hyprland.toplevels.values
          for (var i = 0; i < tl.length; i++) {
            if (tl[i].workspace && tl[i].workspace.id === workspaceId) return false
          }
          return true
        }

        color: "transparent"
        WlrLayershell.namespace: "apollo-desktop"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        mask: Region {}

        readonly property int barHeight: 26

        // Top gradient: always bar + 230px, never animated. Windows lie over
        // it; through see-through windows it shows as a steady darker band.
        Rectangle {
          anchors { left: parent.left; right: parent.right; top: parent.top }
          height: win.barHeight + 230
          gradient: Gradient5 {}
        }

        // Bottom gradient behind the dock, empty workspaces only.
        Rectangle {
          anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
          height: 130
          opacity: win.empty ? 1 : 0
          rotation: 180
          gradient: Gradient5 {}
          Behavior on opacity { NumberAnimation { duration: Style.duration(450); easing.type: Easing.OutCubic } }
        }

        // Flip (rolodex) clock: hours and minutes on two glass cards.
        Row {
          id: clock
          readonly property int px: Math.round(Math.max(64, Math.min(140, win.width * 0.11)))
          anchors.horizontalCenter: parent.horizontalCenter
          y: Math.round(win.height * 0.12)
          spacing: Math.round(px * 0.14)
          opacity: win.empty ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(450); easing.type: Easing.OutCubic } }
          FlipCard { px: clock.px; value: root.hoursText }
          FlipCard { px: clock.px; value: root.minutesText }
        }
      }
    }
  }
}
