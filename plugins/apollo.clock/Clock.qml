import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// "vr 18 dec" on an empty workspace. Once the workspace has a window the
// text rolls up, like a counter wheel, to "vr 18 dec 20:19"; it rolls back
// down when the last window closes.
BarWidget {
  id: root
  moduleName: "apollo.clock"

  readonly property string family: "Inter"
  readonly property color ink: "#ededed"
  readonly property var ease: [0.2, 0.8, 0.2, 1, 1, 1]
  // Pinned by the Apollo install to "nl"; otherwise follows Omarchy's region.
  readonly property string localeName: String(setting("locale", Commons.I18n.formatLocale) || "en-US").replace("-", "_")
  readonly property var loc: Qt.locale(localeName)

  readonly property int focusedWsId: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : -1
  readonly property bool occupied: {
    var tl = Hyprland.toplevels.values
    for (var i = 0; i < tl.length; i++) if (tl[i].workspace && tl[i].workspace.id === focusedWsId) return true
    return false
  }

  property date now: new Date()
  Timer {
    running: true
    repeat: false
    interval: 60000 - (Date.now() % 60000) + 50
    onTriggered: { root.now = new Date(); interval = 60000 - (Date.now() % 60000) + 50; start() }
  }

  function clean(s) { return String(s).replace(/\./g, "") }
  readonly property string dayText: clean(loc.toString(now, "ddd")) + " " + now.getDate() + " " + clean(loc.toString(now, "MMM"))
  readonly property string timeText: Qt.formatTime(now, "HH:mm")

  implicitWidth: Math.ceil(Math.max(a.implicitWidth, b.implicitWidth)) + 4
  implicitHeight: barSize
  visible: !vertical
  clip: true

  Column {
    id: wheel
    anchors.right: parent.right
    width: parent.width
    y: root.occupied ? -root.barSize : 0
    Behavior on y {
      NumberAnimation { duration: Style.duration(500); easing.type: Easing.Bezier; easing.bezierCurve: root.ease }
    }
    Text {
      id: a
      width: parent.width
      height: root.barSize
      horizontalAlignment: Text.AlignRight
      verticalAlignment: Text.AlignVCenter
      textFormat: Text.PlainText
      text: root.dayText
      color: root.ink
      font.family: root.family
      font.pixelSize: 12
      font.weight: Font.Medium
      font.features: { "tnum": 1 }
    }
    Text {
      id: b
      width: parent.width
      height: root.barSize
      horizontalAlignment: Text.AlignRight
      verticalAlignment: Text.AlignVCenter
      textFormat: Text.PlainText
      text: root.dayText + " " + root.timeText
      color: root.ink
      font.family: root.family
      font.pixelSize: 12
      font.weight: Font.Medium
      font.features: { "tnum": 1 }
    }
  }
}
