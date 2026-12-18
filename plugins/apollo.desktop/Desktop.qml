import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons

// Apollo's desktop layer, drawn between the wallpaper and the windows:
//  - a dark gradient from the top edge behind the clear bar, which reaches far
//    down on an empty workspace so the big clock reads on any wallpaper, and
//    pulls in once a window opens;
//  - the big HH:MM clock, centred near the top, only on an empty workspace;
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

        // Top gradient: bar + 46px with windows, bar + 230px on an empty
        // workspace. The two cross-fade rather than one changing height, so
        // nothing moves behind the bar or behind see-through windows.
        Rectangle {
          anchors { left: parent.left; right: parent.right; top: parent.top }
          height: win.barHeight + 46
          gradient: Gradient5 {}
          opacity: win.empty ? 0 : 1
          Behavior on opacity { NumberAnimation { duration: Style.duration(450); easing.type: Easing.OutCubic } }
        }
        Rectangle {
          anchors { left: parent.left; right: parent.right; top: parent.top }
          height: win.barHeight + 230
          gradient: Gradient5 {}
          opacity: win.empty ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(450); easing.type: Easing.OutCubic } }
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

        Text {
          id: clock
          textFormat: Text.PlainText
          text: root.timeText
          anchors.horizontalCenter: parent.horizontalCenter
          y: 58
          color: root.ink
          font.family: root.family
          font.weight: Font.Medium
          readonly property int px: Math.round(Math.max(52, Math.min(104, win.width * 0.085)))
          font.pixelSize: px
          font.letterSpacing: -0.03 * px
          font.features: { "tnum": 1 }
          opacity: win.empty ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(450); easing.type: Easing.OutCubic } }
        }
      }
    }
  }
}
