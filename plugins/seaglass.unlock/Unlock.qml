import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "unlock.js" as Logic

// Hyprland plays a window's opening animation only when the window is new, and has no
// command to play it again. So this plays it on top: while the screen is locked, the
// wallpaper is laid over the desktop, behind the lock. Once you are in, a still of each
// window opens on it, at its own place and with the movement Omarchy gives new windows,
// and then the wallpaper makes way for the real ones, which were there all along.
//
// It has no part in the locking, takes no input, and goes away by itself whatever happens.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property bool locked: !!shell && shell.sessionLocked
  // off, covering (locked), opening (stills on their way in), leaving (fade to the real windows)
  property string stage: "off"

  // Hyprland's own words for a window that opens: windowsIn, popin 87%, and fadeIn.
  readonly property real popin: 0.87
  readonly property int growMs: 328
  readonly property int fadeMs: 138
  readonly property int stepMs: 40
  // A still that takes longer than this is left out; its window appears at the end.
  readonly property int patienceMs: 260

  onLockedChanged: {
    if (locked) {
      stage = "off"
      if (!Style.reduceMotion) lockedCheck.restart()
      return
    }
    lockedCheck.stop()
    if (stage !== "covering") { stage = "off"; return }
    stage = "opening"
    longest.restart()
  }

  // The shell says "locked" a moment before the screen is, and the cover must not show
  // over an open desktop. So ask Hyprland.
  Timer {
    id: lockedCheck
    interval: 700
    repeat: true
    property int left: 20
    onRunningChanged: if (running) left = 20
    onTriggered: {
      if (--left < 0) stop()
      else if (!isLocked.running) isLocked.running = true
    }
  }
  Process {
    id: isLocked
    command: ["omarchy-hyprland-session-locked"]
    onExited: code => {
      if (code !== 0 || !root.locked) return
      lockedCheck.stop()
      Hyprland.refreshMonitors()
      Hyprland.refreshToplevels()
      background.running = true
    }
  }
  property string wallpaper: ""
  Process {
    id: background
    command: ["readlink", "-f", "--", Quickshell.env("HOME") + "/.local/state/omarchy/current/background"]
    stdout: StdioCollector {
      onStreamFinished: {
        root.wallpaper = text.trim()
        // A video keeps playing on the desktop, so a still of it would jump.
        if (root.locked && root.wallpaper && !Commons.Util.isVideoPath(root.wallpaper)) root.stage = "covering"
      }
    }
  }

  // Whatever goes wrong, the cover is gone after this.
  Timer { id: longest; interval: 2000; onTriggered: root.stage = "off" }

  Variants {
    model: root.stage === "off" ? [] : Quickshell.screens

    delegate: Component {
      PanelWindow {
        id: cover
        required property var modelData
        screen: modelData
        // Only with its picture, so it never shows as an empty layer. Set once: the window
        // gets its size when it shows, and must not start over because of it.
        visible: false
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.namespace: "seaglass-unlock"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        readonly property var monitor: Hyprland.monitorFor(screen)
        property var stills: []
        property bool go: false
        property int ready: 0

        Connections {
          target: root
          function onStageChanged() { if (root.stage === "opening") cover.open() }
        }
        function open() {
          var m = monitor
          stills = Logic.windowsOn(Hyprland.toplevels.values.map(t => t.lastIpcObject),
            m ? { id: m.id, x: m.x, y: m.y, workspaceId: m.activeWorkspace ? m.activeWorkspace.id : -1 } : null)
          if (stills.length === 0) { leave.start(); return }
          patience.start()
        }
        function start() {
          if (go) return
          patience.stop()
          go = true
          leave.start()
        }
        Timer { id: patience; interval: root.patienceMs; onTriggered: cover.start() }

        SequentialAnimation {
          id: leave
          // Without a single still, just fade to the desktop.
          PauseAnimation { duration: cover.ready === 0 ? 0 : root.growMs + root.stepMs * Math.min(4, cover.stills.length - 1) }
          NumberAnimation { target: content; property: "opacity"; to: 0; duration: cover.ready === 0 ? 260 : 130; easing.type: Easing.OutQuad }
        }

        Item {
          id: content
          anchors.fill: parent

          Image {
            id: picture
            anchors.fill: parent
            source: root.wallpaper ? Util.fileUrl(root.wallpaper) : ""
            sourceSize: Qt.size(Math.round(cover.modelData.width * cover.modelData.devicePixelRatio), Math.round(cover.modelData.height * cover.modelData.devicePixelRatio))
            onStatusChanged: if (status === Image.Ready && root.stage === "covering") cover.visible = true
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
          }

          // The shade of the lock screen, so the picture does not jump when it goes.
          Loader {
            anchors.fill: parent
            source: "file:///usr/local/lib/sea-glass/lock/Shade.qml"
            opacity: root.stage === "opening" ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: root.growMs } }
          }

          // The frost behind see-through windows, such as the terminal.
          ShaderEffectSource {
            id: small
            width: cover.width / 4
            height: cover.height / 4
            textureSize: Qt.size(Math.max(1, Math.round(width)), Math.max(1, Math.round(height)))
            sourceItem: picture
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

          Repeater {
            id: windows
            model: cover.stills

            Item {
              id: still
              required property var modelData
              required property int index
              readonly property var toplevel: Hyprland.toplevels.values.find(t => String(t.address).replace(/^0x/, "") === modelData.address)
              readonly property bool ready: view.hasContent
              onReadyChanged: if (ready && !cover.go && ++cover.ready === cover.stills.length) Qt.callLater(cover.start)

              x: modelData.x
              y: modelData.y
              width: modelData.width
              height: modelData.height
              opacity: 0.005 // not 0, so Qt surely draws it and the still arrives
              scale: root.popin

              SequentialAnimation {
                running: cover.go && still.ready
                PauseAnimation { duration: root.stepMs * Math.min(4, still.index) }
                ParallelAnimation {
                  NumberAnimation { target: still; property: "opacity"; to: 1; duration: root.fadeMs }
                  NumberAnimation { target: still; property: "scale"; to: 1; duration: root.growMs; easing.type: Easing.OutQuint }
                }
              }

              Loader {
                anchors.fill: parent
                active: !still.modelData.fullscreen
                source: "file:///usr/local/lib/sea-glass/lock/SeaPane.qml"
                onLoaded: {
                  item.backdrop = blurred
                  item.backdropSize = Qt.size(cover.width, cover.height)
                  item.origin = Qt.point(still.x, still.y)
                  item.tint = "transparent"
                  item.strength = 2.2 // as in shaders/build: this light lies under the window
                  item.rim = false
                }
              }
              Rectangle {
                id: shape
                anchors.fill: parent
                radius: still.modelData.fullscreen ? 0 : Style.cornerRadius
                visible: false
                layer.enabled: true
              }
              ScreencopyView {
                id: view
                anchors.fill: parent
                captureSource: still.toplevel ? still.toplevel.wayland : null
                live: false
                layer.enabled: true
                layer.effect: MultiEffect { maskEnabled: true; maskSource: shape; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
              }
            }
          }
        }
      }
    }
  }
}
