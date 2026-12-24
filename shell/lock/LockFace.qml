import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

// What the lock screen looks like: date and clock at the top, you and the password
// field at the bottom. Only looks. It lies over Omarchy's own lock view, which stays
// in place underneath, holds the keyboard and checks the password. This draws what
// that view reports and never sees the password, only how long it is. When this file
// does not load, Omarchy's own lock screen is what you see.
Item {
  id: face

  property var lock: null       // Omarchy's LockView
  property var wallpaper: null  // the picture in it

  readonly property real unit: Math.max(0.75, Math.min(1.6, height / 900))
  readonly property int length: lock ? String(lock.passwordText).length : 0
  readonly property string failure: lock ? lock.failureMessage : ""
  readonly property bool checking: !!lock && lock.authenticatingPassword
  readonly property string user: Quickshell.env("USER") || Quickshell.env("LOGNAME") || ""
  property string fullName: user
  property bool settled: false

  visible: !!lock && !!wallpaper && width > 0

  FileView {
    path: "/etc/passwd"
    printErrors: false
    onLoaded: {
      var line = text().split("\n").find(l => l.split(":")[0] === face.user)
      var name = line ? String(line.split(":")[4] || "").split(",")[0].trim() : ""
      if (name) face.fullName = name
    }
  }

  // ------------------------------------------------------------ background --
  ShaderEffectSource {
    id: sharp
    anchors.fill: parent
    sourceItem: face.wallpaper
  }
  ShaderEffectSource {
    id: small
    width: face.width / 4
    height: face.height / 4
    textureSize: Qt.size(Math.max(1, Math.round(width)), Math.max(1, Math.round(height)))
    sourceItem: face.wallpaper
    visible: false
  }
  MultiEffect {
    id: blurred
    width: small.width
    height: small.height
    source: small
    autoPaddingEnabled: false
    blurEnabled: true
    blur: 1
    blurMax: 32
    visible: false
    layer.enabled: true
  }
  // Keeps white text readable on a light wallpaper.
  Shade { anchors.fill: parent }

  // -------------------------------------------------------- date and clock --
  Timer {
    interval: 1000
    running: face.visible
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      var now = new Date(), locale = Qt.locale(Commons.I18n.formatLocale)
      day.text = now.toLocaleString(locale, locale.name === "en_US" ? "dddd, MMMM d" : "dddd d MMMM")
      clock.text = now.toLocaleString(locale, Commons.Color.shellValues["lock.clock"] || "HH:mm")
    }
  }
  Column {
    anchors.horizontalCenter: parent.horizontalCenter
    y: face.height * 0.1 + (face.settled ? 0 : -10 * face.unit)
    opacity: face.settled ? 1 : 0
    Behavior on y { NumberAnimation { duration: Style.duration(420); easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: Style.duration(260) } }

    Text {
      id: day
      anchors.horizontalCenter: parent.horizontalCenter
      textFormat: Text.PlainText
      color: "white"
      font.family: "Inter"
      font.pixelSize: Math.round(23 * face.unit)
      font.weight: Font.DemiBold
    }
    Text {
      id: clock
      anchors.horizontalCenter: parent.horizontalCenter
      textFormat: Text.PlainText
      color: Qt.rgba(1, 1, 1, 0.94)
      font.family: "Inter"
      font.pixelSize: Math.round(118 * face.unit)
      font.weight: Font.DemiBold
      font.letterSpacing: -3 * face.unit
      font.features: ({ "tnum": 1 })
      lineHeight: 0.98
    }
  }

  // -------------------------------------------------------- you, and the field --
  Item {
    id: you
    width: 264 * face.unit
    height: field.y + field.height
    anchors.horizontalCenter: parent.horizontalCenter
    y: face.height - height - face.height * 0.095 + (face.settled ? 0 : 10 * face.unit)
    opacity: face.settled ? 1 : 0
    Behavior on y { NumberAnimation { duration: Style.duration(420); easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: Style.duration(260) } }

    SeaPane {
      id: portrait
      width: Math.round(68 * face.unit)
      height: width
      anchors.horizontalCenter: parent.horizontalCenter
      radius: Math.round(16 * face.unit)
      backdrop: blurred
      backdropSize: Qt.size(face.width, face.height)
      origin: Qt.point(you.x + x, you.y + y)

      Text {
        anchors.centerIn: parent
        visible: photo.status !== Image.Ready
        text: face.fullName.charAt(0).toUpperCase()
        textFormat: Text.PlainText
        color: "white"
        font.family: "Inter"
        font.pixelSize: Math.round(29 * face.unit)
        font.weight: Font.DemiBold
      }
      Rectangle {
        id: photoShape
        anchors.fill: parent
        anchors.margins: 1
        radius: portrait.radius - 1
        layer.enabled: true
        visible: false
      }
      Image {
        id: photo
        anchors.fill: photoShape
        source: "file://" + Quickshell.env("HOME") + "/.face"
        sourceSize: Qt.size(256, 256)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
      }
      MultiEffect {
        anchors.fill: photoShape
        source: photo
        visible: photo.status === Image.Ready
        maskEnabled: true
        maskSource: photoShape
      }
    }

    Text {
      id: name
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: portrait.bottom
      anchors.topMargin: 11 * face.unit
      text: face.fullName
      textFormat: Text.PlainText
      color: "white"
      font.family: "Inter"
      font.pixelSize: Math.round(16 * face.unit)
      font.weight: Font.DemiBold
    }

    SeaPane {
      id: field
      property real shake: 0
      x: shake
      anchors.top: name.bottom
      anchors.topMargin: 14 * face.unit
      width: parent.width
      height: Math.round(42 * face.unit)
      radius: Style.cornerRadius
      backdrop: blurred
      backdropSize: Qt.size(face.width, face.height)
      origin: Qt.point(you.x + x, you.y + y)

      Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: "transparent"
        border.width: 1
        border.color: Commons.Color.lock.textError
        opacity: face.failure ? 0.85 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
      }

      Text {
        anchors.fill: parent
        anchors.leftMargin: 16 * face.unit + finger.room
        anchors.rightMargin: anchors.leftMargin
        visible: face.length === 0
        text: !face.lock ? "" : face.checking ? Commons.I18n.t("lock.checking") : face.failure || face.lock.placeholderText
        textFormat: Text.PlainText
        color: face.checking ? "white" : face.failure ? Commons.Color.lock.textError : Qt.rgba(1, 1, 1, 0.78)
        font.family: "Inter"
        font.pixelSize: Math.round(14 * face.unit)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
      }

      // One dot per character; they shrink to fit, so every key shows.
      Row {
        id: dots
        readonly property int count: Math.min(face.length, 64)
        readonly property real room: field.width - 32 * face.unit - 2 * finger.room
        readonly property real step: Math.min(15 * face.unit, room / Math.max(1, count))
        anchors.centerIn: parent
        spacing: step * 0.4
        Repeater {
          model: dots.count
          Rectangle {
            width: dots.step * 0.6
            height: width
            radius: width / 2
            color: "white"
          }
        }
      }

      Text {
        id: finger
        readonly property real room: visible ? implicitWidth + 10 * face.unit : 0
        anchors.right: parent.right
        anchors.rightMargin: 13 * face.unit
        anchors.verticalCenter: parent.verticalCenter
        visible: !!face.lock && face.lock.fingerprintConfigured
        text: face.lock && face.lock.fingerprintUnavailable ? "󰺱" : "󰈷"
        textFormat: Text.PlainText
        color: face.lock && face.lock.fingerprintUnavailable ? Commons.Color.lock.textError : "white"
        font.family: Style.font.family
        font.pixelSize: Math.round(18 * face.unit)
      }
    }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: field.bottom
      anchors.topMargin: 12 * face.unit
      visible: !!face.lock && face.lock.fingerprintConfigured && face.lock.fingerprintUnavailable
      text: Commons.I18n.t("lock.fingerprintUnavailable")
      textFormat: Text.PlainText
      color: "white"
      font.family: "Inter"
      font.pixelSize: Math.round(13 * face.unit)
      font.weight: Font.Medium
    }
  }

  SequentialAnimation {
    id: shaking
    NumberAnimation { target: field; property: "shake"; to: -10; duration: Style.duration(45); easing.type: Easing.OutQuad }
    NumberAnimation { target: field; property: "shake"; to: 9; duration: Style.duration(70); easing.type: Easing.InOutSine }
    NumberAnimation { target: field; property: "shake"; to: -6; duration: Style.duration(65); easing.type: Easing.InOutSine }
    NumberAnimation { target: field; property: "shake"; to: 3; duration: Style.duration(55); easing.type: Easing.InOutSine }
    NumberAnimation { target: field; property: "shake"; to: 0; duration: Style.duration(50); easing.type: Easing.OutQuad }
  }
  Connections {
    target: face.lock
    function onFailedAttemptsChanged() { if (face.lock.failedAttempts > 0 && !Style.reduceMotion) shaking.restart() }
  }

  Component.onCompleted: Qt.callLater(() => face.settled = true)
}
