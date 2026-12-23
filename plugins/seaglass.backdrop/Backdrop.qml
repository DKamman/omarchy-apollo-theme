import QtQuick
import Quickshell
import Quickshell.Wayland

// A dark gradient from the top edge, above the wallpaper and below the
// windows. It takes no input.
Item {
  property var shell: null
  property var manifest: null

  Variants {
    model: Quickshell.screens

    delegate: Component {
      PanelWindow {
        required property var modelData
        screen: modelData
        color: "transparent"
        WlrLayershell.namespace: "seaglass-backdrop"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; left: true; right: true }
        implicitHeight: 120
        mask: Region {}

        Rectangle {
          anchors.fill: parent
          // Eased stops: a plain two-stop fade shows a visible edge.
          gradient: Gradient {
            GradientStop { position: 0.00; color: Qt.rgba(0, 0.06, 0.08, 0.72) }
            GradientStop { position: 0.28; color: Qt.rgba(0, 0.06, 0.08, 0.50) }
            GradientStop { position: 0.58; color: Qt.rgba(0, 0.06, 0.08, 0.20) }
            GradientStop { position: 0.82; color: Qt.rgba(0, 0.06, 0.08, 0.05) }
            GradientStop { position: 1.00; color: Qt.rgba(0, 0.06, 0.08, 0.00) }
          }
        }
      }
    }
  }
}
