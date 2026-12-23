import QtQuick

// A frosted pane. Hyprland blurs what is behind it; this draws the tint, the
// rim and the white inset glow that makes it look thick.
Rectangle {
  id: pane
  property int glow: 12
  property real strength: 0.16

  color: Qt.rgba(23 / 255, 54 / 255, 61 / 255, 0.6)
  border.width: 1
  border.color: Qt.rgba(1, 1, 1, 0.30)

  Repeater {
    model: pane.glow
    Rectangle {
      required property int index
      anchors.fill: parent
      anchors.margins: index + 1
      radius: Math.max(0, pane.radius - index - 1)
      color: "transparent"
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, pane.strength * Math.pow(1 - index / pane.glow, 2.2))
    }
  }
}
