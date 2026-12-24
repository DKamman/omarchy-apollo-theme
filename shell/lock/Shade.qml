import QtQuick

// Keeps white text readable on a light wallpaper. Also under the windows that open
// after unlocking, so the picture does not jump.
Rectangle {
  gradient: Gradient {
    GradientStop { position: 0.00; color: Qt.rgba(0, 0.06, 0.08, 0.34) }
    GradientStop { position: 0.30; color: Qt.rgba(0, 0.06, 0.08, 0.12) }
    GradientStop { position: 0.55; color: Qt.rgba(0, 0.06, 0.08, 0.00) }
    GradientStop { position: 0.80; color: Qt.rgba(0, 0.06, 0.08, 0.12) }
    GradientStop { position: 1.00; color: Qt.rgba(0, 0.06, 0.08, 0.36) }
  }
}
