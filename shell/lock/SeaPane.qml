import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A pane of sea glass that brings its own frost, for places where Hyprland does not
// blur what is behind it. Give it a blurred picture of the screen as backdrop.
Item {
  id: pane

  property var backdrop: null
  property size backdropSize: Qt.size(1, 1)
  property point origin: Qt.point(x, y)
  property real radius: Style.cornerRadius
  property color tint: Commons.Color.popups.background
  property real strength: 1 // of the light
  property real shadow: value("shadow", 0.28)
  property bool rim: true
  property var borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.foreground, 1, "border-alpha")

  function value(key, fallback) {
    var n = Number(Commons.Color.shellValues["glass." + key])
    return Commons.Color.shellValues["glass." + key] === undefined || isNaN(n) ? fallback : n
  }

  // What is left when the shader cannot run: a plain see-through card.
  Rectangle {
    anchors.fill: parent
    visible: glass.status === ShaderEffect.Error
    radius: pane.radius
    color: pane.tint
  }

  ShaderEffect {
    id: glass
    readonly property real pad: pane.shadow > 0 ? 44 : 0
    anchors.fill: parent
    anchors.margins: -pad
    visible: status !== ShaderEffect.Error
    readonly property var source: pane.backdrop
    readonly property real density: Screen.devicePixelRatio
    readonly property size size: Qt.size(pane.width, pane.height)
    readonly property size screen: pane.backdropSize
    readonly property point origin: pane.origin
    readonly property real radius: pane.radius
    readonly property real light: pane.value("light", 0.24) * pane.strength
    readonly property real reach: pane.value("light-reach", 1)
    readonly property real topGlow: pane.value("top-glow", 0.14) * pane.strength
    readonly property real uneven: pane.value("uneven", 1)
    readonly property real dents: Math.max(0.1, pane.value("dents", 1))
    readonly property real grain: pane.value("grain", 1)
    readonly property real bend: Math.min(pane.value("bend", 18), pane.height / 3)
    readonly property real shadow: pane.shadow
    readonly property color tint: pane.tint
    fragmentShader: Qt.resolvedUrl("pane.frag.qsb")
  }

  BorderSurface {
    anchors.fill: parent
    visible: pane.rim
    color: "transparent"
    radius: pane.radius
    borderSpec: pane.borderSpec
  }
}
