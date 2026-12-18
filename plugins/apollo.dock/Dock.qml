import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Apollo's dock: the open apps of this monitor, grouped per workspace, each
// group in its own box with a thin divider between groups. The active
// workspace's box gets a brighter edge and a dot; an empty active workspace
// shows as a box with its number. A click goes to that app's window.
//
// On an empty workspace the dock sits on the wallpaper with no shelf (the
// apollo.desktop gradient keeps it readable). Once the workspace has a window
// it slides straight down out of view (no fade) and comes back, on a frosted shelf, when the
// pointer touches the bottom edge. No magnification on hover.
//
// Derived from omarchy.dock's window and workspace bookkeeping; it does not
// do pinning, launching, the app grid or minimizing (see README).
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string family: "Inter"
  readonly property color ink: "#ededed"
  readonly property var ease: [0.2, 0.8, 0.2, 1, 1, 1]

  // Pinned to "nl" by the Apollo install (plugins[] entry "language"),
  // otherwise Omarchy's language.
  readonly property var pluginConfig: {
    var list = shell && shell.shellConfig && shell.shellConfig.plugins ? shell.shellConfig.plugins : []
    for (var i = 0; i < list.length; i++) if (list[i] && list[i].id === "apollo.dock") return list[i]
    return ({})
  }
  readonly property string lang: String(pluginConfig.language || Commons.I18n.language || "en").split("-")[0]
  readonly property string i18nDir: String(Qt.resolvedUrl("i18n")).replace(/^file:\/\//, "")
  FileView { id: langFile; path: root.i18nDir + "/" + root.lang + ".json"; printErrors: false; blockLoading: true }
  FileView { id: enFile; path: root.i18nDir + "/en.json"; blockLoading: true }
  function parse(text) { try { return JSON.parse(text || "{}") } catch (e) { return {} } }
  readonly property var catalog: parse(langFile.text())
  readonly property var english: parse(enFile.text())
  function t(key) { return catalog[key] || english[key] || key }

  function entryFor(appId) { return appId ? DesktopEntries.heuristicLookup(appId) : null }
  function nameFor(appId) {
    var e = entryFor(appId)
    if (e && e.name) return e.name
    var n = String(appId).split(".").pop()
    return n ? n.charAt(0).toUpperCase() + n.slice(1) : "App"
  }
  function iconFor(appId) {
    var e = entryFor(appId)
    var tries = [e ? e.icon : "", appId, String(appId).toLowerCase(), String(appId).split(".").pop().toLowerCase()]
    for (var i = 0; i < tries.length; i++) {
      if (!tries[i]) continue
      if (String(tries[i]).charAt(0) === "/") return "file://" + tries[i]
      var p = Quickshell.iconPath(tries[i], true)
      if (p && p.length > 0) return p
    }
    return Quickshell.iconPath("application-x-executable", true)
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
        // Omarchy gives each monitor a block of ten workspaces (11-20, ...).
        readonly property int base: workspaceId > 0 ? Math.floor((workspaceId - 1) / 10) * 10 : 0

        // [{ ws, label, apps: [{ appId, address, name, icon }] }], in workspace order.
        readonly property var groups: {
          var by = {}
          var tl = Hyprland.toplevels.values
          var fullscreen = false
          for (var i = 0; i < tl.length; i++) {
            var w = tl[i]
            if (!w.workspace) continue
            var id = w.workspace.id
            if (id <= base || id > base + 10) continue
            var ipc = w.lastIpcObject || {}
            var appId = String((w.wayland && w.wayland.appId) || ipc["class"] || "")
            if (!appId) continue
            if (w.wayland && w.wayland.parent) continue
            if (!by[id]) by[id] = []
            var dup = false
            for (var j = 0; j < by[id].length; j++) if (by[id][j].appId === appId) dup = true
            if (!dup) by[id].push({ appId: appId, address: "0x" + String(w.address).replace(/^0x/, "") })
          }
          var out = []
          for (var n = base + 1; n <= base + 10; n++) {
            if (by[n]) out.push({ ws: n, label: n - base, apps: by[n] })
            else if (n === workspaceId) out.push({ ws: n, label: n - base, apps: [] })
          }
          return out
        }
        readonly property bool occupied: {
          for (var i = 0; i < groups.length; i++) if (groups[i].ws === workspaceId) return groups[i].apps.length > 0
          return false
        }
        readonly property bool fullscreen: {
          var tl = Hyprland.toplevels.values
          for (var i = 0; i < tl.length; i++) {
            var ipc = tl[i].lastIpcObject
            if (tl[i].workspace && tl[i].workspace.id === workspaceId && ipc && ipc.fullscreen >= 2) return true
          }
          return false
        }

        property bool edgeHover: false
        readonly property bool hovered: bodyHover.hovered
        property bool held: false
        readonly property bool shown: !fullscreen && (!occupied || edgeHover || hovered || held)
        onOccupiedChanged: { edgeHover = false; held = false }
        // Linger a moment after the pointer leaves, so it does not flicker.
        onHoveredChanged: if (!hovered && occupied) leaveTimer.restart(); else leaveTimer.stop()
        Timer { id: leaveTimer; interval: 350; onTriggered: { win.edgeHover = false } }

        color: "transparent"
        WlrLayershell.namespace: "apollo-dock"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        anchors { bottom: true; left: true; right: true }
        implicitHeight: 150

        mask: Region {
          item: win.shown ? body : null
          Region { item: win.occupied && !win.shown ? edge : null }
          Region { item: tip.visible ? tip : null }
        }

        // The bottom edge: touching it brings the dock back.
        Item {
          id: edge
          anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
          height: 4
          HoverHandler { onHoveredChanged: if (hovered) win.edgeHover = true }
        }

        Rectangle {
          id: body
          // The frosted shelf only belongs to a dock called up over windows.
          // It switches while the dock is off screen, so moving between
          // empty and full workspaces is a pure slide, with no fade.
          property bool shelf: false
          function syncShelf() {
            if (win.shown && win.occupied) shelf = true
            else if (!win.occupied) shelf = false
          }
          Connections {
            target: win
            function onShownChanged() { body.syncShelf() }
            function onOccupiedChanged() { body.syncShelf() }
          }
          anchors.horizontalCenter: parent.horizontalCenter
          width: content.implicitWidth + 12
          height: content.implicitHeight + 12
          // Shown: 8px above the bottom edge. Hidden: just below it, out of view.
          y: win.shown ? win.height - height - 8 : win.height + 2
          radius: 18
          color: shelf ? Qt.rgba(30 / 255, 30 / 255, 38 / 255, 0.34) : "transparent"
          border.width: 1
          border.color: shelf ? Qt.rgba(0.929, 0.929, 0.929, 0.16) : "transparent"
          Behavior on y { NumberAnimation { duration: Style.duration(450); easing.type: Easing.Bezier; easing.bezierCurve: root.ease } }

          HoverHandler { id: bodyHover }

          Row {
            id: content
            x: 6; y: 6
            spacing: 6

            Repeater {
              model: win.groups
              delegate: Row {
                id: grp
                required property var modelData
                required property int index
                spacing: 6

                Rectangle {
                  visible: grp.index > 0
                  width: 1; height: 36
                  anchors.verticalCenter: parent.verticalCenter
                  color: Qt.rgba(0.929, 0.929, 0.929, 0.16)
                }

                Rectangle {
                  id: box
                  readonly property bool on: grp.modelData.ws === win.workspaceId
                  width: apps.implicitWidth + 8 + 2
                  height: 44 + 8 + 2
                  radius: 13
                  color: Qt.rgba(1, 1, 1, boxHover.hovered ? 0.10 : 0.06)
                  border.width: 1
                  border.color: Qt.rgba(0.929, 0.929, 0.929, on ? 0.30 : 0.08)
                  Behavior on border.color { ColorAnimation { duration: Style.duration(200) } }
                  HoverHandler { id: boxHover }

                  Row {
                    id: apps
                    x: 5; y: 5
                    spacing: 4

                    // Empty active workspace: its number.
                    Item {
                      visible: grp.modelData.apps.length === 0
                      width: 44; height: 44
                      Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: String(grp.modelData.label)
                        color: Qt.rgba(0.929, 0.929, 0.929, 0.55)
                        font.family: root.family
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                      }
                      HoverHandler {
                        onHoveredChanged: hovered ? win.showTip(parent, root.t("empty").arg(grp.modelData.label)) : win.hideTip(parent)
                      }
                      TapHandler { onTapped: win.focusWs(grp.modelData.ws) }
                    }

                    Repeater {
                      model: grp.modelData.apps
                      delegate: Item {
                        id: tile
                        required property var modelData
                        width: 44; height: 44
                        Image {
                          anchors.centerIn: parent
                          width: 40; height: 40
                          sourceSize.width: 80; sourceSize.height: 80
                          source: root.iconFor(tile.modelData.appId)
                          smooth: true
                          asynchronous: true
                        }
                        HoverHandler {
                          onHoveredChanged: hovered
                            ? win.showTip(tile, root.t("tip").arg(root.nameFor(tile.modelData.appId)).arg(grp.modelData.label))
                            : win.hideTip(tile)
                        }
                        TapHandler { onTapped: win.focusWindow(tile.modelData.address, grp.modelData.ws) }
                      }
                    }
                  }

                  Rectangle {
                    width: 4; height: 4; radius: 2
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.bottom
                    anchors.topMargin: 1
                    color: root.ink
                    opacity: box.on ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Style.duration(200) } }
                  }
                }
              }
            }
          }
        }

        // Frosted tooltip above the hovered icon.
        property var tipFor: null
        property string tipText: ""
        function showTip(item, text) { tipFor = item; tipText = text }
        function hideTip(item) { if (tipFor === item) tipFor = null }

        Rectangle {
          id: tip
          visible: opacity > 0
          opacity: win.tipFor && win.shown ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(150) } }
          readonly property point at: win.tipFor ? win.tipFor.mapToItem(win.contentItem, win.tipFor.width / 2, 0) : Qt.point(0, 0)
          x: Math.round(Math.max(4, Math.min(win.width - width - 4, at.x - width / 2)))
          y: Math.round(at.y - height - 12)
          width: tipLabel.implicitWidth + 20
          height: tipLabel.implicitHeight + 8
          radius: 7
          color: Qt.rgba(30 / 255, 30 / 255, 38 / 255, 0.72)
          border.width: 1
          border.color: Qt.rgba(0.929, 0.929, 0.929, 0.14)
          Text {
            id: tipLabel
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: win.tipText
            color: root.ink
            font.family: root.family
            font.pixelSize: 12
            font.weight: Font.Medium
          }
        }

        function focusWs(ws) {
          Hyprland.dispatch('hl.dsp.focus({ workspace = "' + ws + '" })')
        }
        function focusWindow(address, ws) {
          if (address && address !== "0x") Hyprland.dispatch('hl.dsp.focus({ window = "address:' + address + '" })')
          else focusWs(ws)
        }
      }
    }
  }
}
