import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A macOS-style menu bar for the focused window: optionally a gear that opens the
// Omarchy menu, the app's name in bold, then its menus. Wayland apps do not
// export their menus, so the menus come from the kind of app (terminal,
// browser, anything else, or the empty desktop). The Window menu acts on the
// window for real; most other items are stand-ins for now.
BarWidget {
  id: root
  moduleName: "apollo.menubar"

  readonly property string family: "Inter"
  readonly property color ink: "#ededed"
  readonly property var ease: [0.2, 0.8, 0.2, 1, 1, 1]

  // Follows Omarchy's language, unless the widget's "language" setting pins
  // one (the Apollo install pins "nl", the language of the design).
  readonly property string lang: String(setting("language", Commons.I18n.language) || "en").split("-")[0]
  readonly property string i18nDir: String(Qt.resolvedUrl("i18n")).replace(/^file:\/\//, "")
  FileView { id: langFile; path: root.i18nDir + "/" + root.lang + ".json"; printErrors: false; blockLoading: true }
  FileView { id: enFile; path: root.i18nDir + "/en.json"; blockLoading: true }
  function parse(text) { try { return JSON.parse(text || "{}") } catch (e) { return {} } }
  readonly property var catalog: parse(langFile.text())
  readonly property var english: parse(enFile.text())
  readonly property QtObject strings: QtObject {
    function t(key) { return root.catalog[key] || root.english[key] || key }
  }

  // ---- what is focused ------------------------------------------------
  readonly property var focusedWs: Hyprland.focusedWorkspace
  readonly property int focusedWsId: focusedWs ? focusedWs.id : -1
  readonly property bool wsEmpty: {
    var tl = Hyprland.toplevels.values
    for (var i = 0; i < tl.length; i++) if (tl[i].workspace && tl[i].workspace.id === focusedWsId) return false
    return true
  }
  readonly property var win: {
    var t = Hyprland.activeToplevel
    return (!wsEmpty && t && t.workspace && t.workspace.id === focusedWsId) ? t : null
  }
  readonly property var ipc: win ? win.lastIpcObject : null
  readonly property string appId: win ? String((win.wayland && win.wayland.appId) || (ipc && ipc["class"]) || "") : ""
  readonly property var entry: appId ? DesktopEntries.heuristicLookup(appId) : null
  readonly property string kind: {
    if (!win) return "desktop"
    var id = appId.toLowerCase()
    var cats = entry && entry.categories ? entry.categories : []
    if (cats.indexOf("TerminalEmulator") >= 0 || /(^|\.)(foot|alacritty|kitty|ghostty|wezterm|konsole)$/.test(id)) return "terminal"
    if (cats.indexOf("WebBrowser") >= 0 || /(chrom|firefox|librewolf|brave|zen|vivaldi)/.test(id)) return "browser"
    return "app"
  }
  readonly property string appName: {
    if (!win) return strings.t("desktop")
    if (kind === "terminal") return strings.t("terminal")
    if (entry && entry.name) return entry.name
    var n = appId.split(".").pop()
    return n ? n.charAt(0).toUpperCase() + n.slice(1) : strings.t("app")
  }
  readonly property bool isFloating: !!(ipc && ipc.floating)
  readonly property bool isFullscreen: !!(ipc && ipc.fullscreen > 0)
  // Omarchy numbers workspaces per monitor in blocks of ten (11-20, 21-30...),
  // shown as 1-10. "Workspace 3" means the third of this monitor's block.
  readonly property int wsBase: focusedWsId > 0 ? Math.floor((focusedWsId - 1) / 10) * 10 : 0

  // ---- menus ----------------------------------------------------------
  function item(label, keys, act, checked, disabled) {
    return { label: label, keys: keys || "", act: act || "", checked: !!checked, disabled: !!disabled }
  }
  readonly property var sep: ({ sep: true })

  readonly property var menus: {
    var t = function(k) { return strings.t(k) }
    var noWin = !win
    var appMenu = { title: appName, bold: true, items: win ? [
      item(t("about").arg(appName)), sep,
      item(t("settings"), "Ctrl+,"), sep,
      item(t("quit").arg(appName), "Super+W", "close")
    ] : [
      item(t("aboutOmarchy"), "", "about"), sep,
      item(t("settings"), "", "settings"), sep,
      item(t("lock"), "", "lock")
    ] }
    var edit = { title: t("edit"), items: [
      item(t("undo"), "Ctrl+Z"), item(t("redo"), "Ctrl+Shift+Z"), sep,
      item(t("cut"), "Ctrl+X"), item(t("copy"), kind === "terminal" ? "Ctrl+Shift+C" : "Ctrl+C"),
      item(t("paste"), kind === "terminal" ? "Ctrl+Shift+V" : "Ctrl+V"), item(t("selectAll"), "Ctrl+A")
    ] }
    var wsItems = []
    for (var n = 1; n <= 5; n++) wsItems.push(item(t("workspace").arg(n), "Super+" + n, "ws" + n, focusedWsId === wsBase + n))
    var windowMenu = { title: t("window"), items: [
      item(t("close"), "Super+W", "close", false, noWin),
      item(t("float"), "", "float", isFloating, noWin),
      item(t("fullscreen"), "Super+F", "full", isFullscreen, noWin), sep
    ].concat(wsItems) }
    var help = { title: t("help"), items: [ item(t("shortcuts"), "Super+K", "keys"), item(t("manual"), "", "manual") ] }

    if (kind === "desktop") return [appMenu,
      { title: t("file"), items: [ item(t("newTerminal"), "Super+Return", "terminal"), item(t("apps"), "Super+Space", "apps") ] },
      { title: t("view"), items: [ item(t("nextBackground"), "", "bgnext"), item(t("themes"), "", "themes") ] },
      windowMenu, help]
    if (kind === "terminal") return [appMenu,
      { title: t("shell"), items: [ item(t("newWindow"), "Super+Return", "terminal"), sep, item(t("closeWindow"), "Super+W", "close") ] },
      edit,
      { title: t("view"), items: [ item(t("bigger"), "Ctrl+="), item(t("smaller"), "Ctrl+-"), item(t("actualSize"), "Ctrl+0") ] },
      windowMenu, help]
    if (kind === "browser") return [appMenu,
      { title: t("file"), items: [ item(t("newTab"), "Ctrl+T"), item(t("newWindow"), "Ctrl+N"), sep, item(t("closeTab"), "Ctrl+W") ] },
      edit,
      { title: t("view"), items: [ item(t("reload"), "Ctrl+R"), sep, item(t("bigger"), "Ctrl+="), item(t("smaller"), "Ctrl+-"), item(t("actualSize"), "Ctrl+0") ] },
      { title: t("history"), items: [ item(t("back"), "Alt+←"), item(t("forward"), "Alt+→") ] },
      windowMenu, help]
    return [appMenu,
      { title: t("file"), items: [ item(t("new"), "Ctrl+N"), item(t("open"), "Ctrl+O"), sep, item(t("save"), "Ctrl+S"), item(t("saveAs"), "Ctrl+Shift+S") ] },
      edit,
      { title: t("view"), items: [ item(t("bigger"), "Ctrl+="), item(t("smaller"), "Ctrl+-") ] },
      windowMenu, help]
  }

  function dispatch(expr) { Hyprland.dispatch(expr) }
  function run(cmd) { Quickshell.execDetached(["sh", "-c", cmd]) }

  function perform(act) {
    closeMenu()
    if (!act) return
    if (act === "close") dispatch("hl.dsp.window.close()")
    else if (act === "float") dispatch('hl.dsp.window.float({ action = "toggle" })')
    else if (act === "full") dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen" })')
    else if (act.indexOf("ws") === 0) dispatch('hl.dsp.focus({ workspace = "' + (wsBase + Number(act.slice(2))) + '" })')
    else if (act === "terminal") run("omarchy-launch-terminal")
    else if (act === "apps") run("omarchy menu toggle")
    else if (act === "bgnext") run("omarchy theme bg next")
    else if (act === "themes") run("omarchy menu summon appearance.theme")
    else if (act === "keys") run("omarchy-menu-keybindings")
    else if (act === "manual") run("omarchy-launch-manual")
    else if (act === "lock") run("omarchy-system-lock")
    else if (act === "about") run("omarchy menu summon about")
    else if (act === "settings") run("omarchy menu summon setup")
  }

  // ---- open state -----------------------------------------------------
  readonly property bool showGear: setting("gear", false) === true
  property int openIndex: -1
  function closeMenu() { openIndex = -1 }
  function toggleMenu(i) { openIndex = openIndex === i ? -1 : i }
  onMenusChanged: if (openIndex >= menus.length) closeMenu()

  implicitWidth: row.implicitWidth
  implicitHeight: barSize
  visible: !vertical

  Row {
    id: row
    anchors.verticalCenter: parent.verticalCenter
    spacing: 0

    // Gear: opens the Omarchy menu. Off by default; Apollo keeps the
    // Omarchy logo (omarchy.menu) in front of the menu bar. "gear": true shows it.
    Item {
      visible: root.showGear
      width: visible ? 30 : 0
      height: root.barSize
      Image {
        anchors.centerIn: parent
        width: 15; height: 15
        sourceSize.width: 30; sourceSize.height: 30
        source: Qt.resolvedUrl("gear.svg")
        smooth: true
        opacity: gearMouse.pressed ? 0.7 : 1
      }
      MouseArea {
        id: gearMouse
        anchors.fill: parent
        onClicked: { root.closeMenu(); root.run("omarchy menu toggle") }
      }
    }

    Repeater {
      id: titles
      model: root.menus
      delegate: Item {
        id: titleItem
        required property var modelData
        required property int index
        width: label.implicitWidth + 16
        height: root.barSize
        Rectangle {
          anchors.centerIn: parent
          width: parent.width
          height: 22
          radius: 5
          color: Qt.rgba(0.929, 0.929, 0.929, 0.16)
          opacity: root.openIndex === titleItem.index ? 1 : 0
        }
        Text {
          id: label
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: titleItem.modelData.title
          color: root.ink
          font.family: root.family
          font.pixelSize: 12
          font.weight: titleItem.modelData.bold ? Font.Bold : Font.Medium
          font.letterSpacing: 0.12
        }
        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          onPressed: root.toggleMenu(titleItem.index)
          onEntered: if (root.openIndex >= 0 && root.openIndex !== titleItem.index) root.openIndex = titleItem.index
        }
      }
    }
  }

  // ---- dropdown -------------------------------------------------------
  readonly property var openTitle: openIndex >= 0 ? titles.itemAt(openIndex) : null
  readonly property var openMenu: openIndex >= 0 && openIndex < menus.length ? menus[openIndex] : null

  PopupWindow {
    id: popup
    visible: root.openMenu !== null
    color: "transparent"
    anchor.window: root.QsWindow.window
    anchor.rect.x: root.openTitle ? root.openTitle.mapToItem(null, 0, 0).x : 0
    anchor.rect.y: root.barSize
    implicitWidth: card.width
    implicitHeight: card.height + 2

    HyprlandFocusGrab {
      active: popup.visible
      windows: [popup, root.QsWindow.window]
      onCleared: root.closeMenu()
    }

    Rectangle {
      id: card
      y: 1
      width: Math.max(230, list.implicitWidth + 10)
      height: list.implicitHeight + 10
      radius: 9
      color: Qt.rgba(32 / 255, 32 / 255, 40 / 255, 0.78)
      border.width: 1
      border.color: Qt.rgba(0.929, 0.929, 0.929, 0.16)
      focus: true
      Keys.onEscapePressed: root.closeMenu()

      Column {
        id: list
        x: 5; y: 5
        width: card.width - 10
        Repeater {
          model: root.openMenu ? root.openMenu.items : []
          delegate: Item {
            id: row2
            required property var modelData
            width: list.width
            implicitWidth: 14 + 6 + itemLabel.implicitWidth + 24 + keysLabel.implicitWidth + 16
            height: modelData.sep ? 11 : 26

            Rectangle {
              visible: !!row2.modelData.sep
              anchors.verticalCenter: parent.verticalCenter
              x: 8; width: parent.width - 16; height: 1
              color: Qt.rgba(0.929, 0.929, 0.929, 0.12)
            }
            Rectangle {
              visible: !row2.modelData.sep
              anchors.fill: parent
              radius: 5
              color: Qt.rgba(0.929, 0.929, 0.929, 0.14)
              opacity: hover.containsMouse && !row2.modelData.disabled ? 1 : 0
            }
            Text {
              visible: !row2.modelData.sep
              x: 6; width: 14
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: row2.modelData.checked ? "✓" : ""
              color: root.ink
              font.family: root.family
              font.pixelSize: 12
              horizontalAlignment: Text.AlignHCenter
            }
            Text {
              id: itemLabel
              visible: !row2.modelData.sep
              x: 26
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: row2.modelData.label || ""
              color: root.ink
              opacity: row2.modelData.disabled ? 0.35 : 1
              font.family: root.family
              font.pixelSize: 13
            }
            Text {
              id: keysLabel
              visible: !row2.modelData.sep
              anchors.right: parent.right
              anchors.rightMargin: 10
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: row2.modelData.keys || ""
              color: root.ink
              opacity: row2.modelData.disabled ? 0.2 : 0.5
              font.family: root.family
              font.pixelSize: 12
            }
            MouseArea {
              id: hover
              anchors.fill: parent
              enabled: !row2.modelData.sep
              hoverEnabled: true
              onClicked: if (!row2.modelData.disabled) root.perform(row2.modelData.act)
            }
          }
        }
      }
    }
  }
}
