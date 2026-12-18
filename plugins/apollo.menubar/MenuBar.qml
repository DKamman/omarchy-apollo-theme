import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The focused app's name in bold, macOS-style, next to the Omarchy logo;
// "Bureaublad" (Desktop) on an empty workspace. Earlier versions also drew
// app menus, but Wayland apps don't publish theirs, so they are gone.
BarWidget {
  id: root
  moduleName: "apollo.menubar"

  readonly property string family: "Inter"
  readonly property color ink: "#ededed"

  // Follows Omarchy's language, unless the widget's "language" setting pins
  // one (the Apollo install pins "nl", the language of the design).
  readonly property string lang: String(setting("language", Commons.I18n.language) || "en").split("-")[0]
  readonly property string i18nDir: String(Qt.resolvedUrl("i18n")).replace(/^file:\/\//, "")
  FileView { id: langFile; path: root.i18nDir + "/" + root.lang + ".json"; printErrors: false; blockLoading: true }
  FileView { id: enFile; path: root.i18nDir + "/en.json"; blockLoading: true }
  function parse(text) { try { return JSON.parse(text || "{}") } catch (e) { return {} } }
  readonly property var catalog: parse(langFile.text())
  readonly property var english: parse(enFile.text())
  function t(key) { return catalog[key] || english[key] || key }

  readonly property int focusedWsId: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : -1
  readonly property bool wsEmpty: {
    var tl = Hyprland.toplevels.values
    for (var i = 0; i < tl.length; i++) if (tl[i].workspace && tl[i].workspace.id === focusedWsId) return false
    return true
  }
  readonly property var win: {
    var w = Hyprland.activeToplevel
    return (!wsEmpty && w && w.workspace && w.workspace.id === focusedWsId) ? w : null
  }
  readonly property var ipc: win ? win.lastIpcObject : null
  readonly property string appId: win ? String((win.wayland && win.wayland.appId) || (ipc && ipc["class"]) || "") : ""
  readonly property var entry: appId ? DesktopEntries.heuristicLookup(appId) : null
  readonly property bool isTerminal: {
    var cats = entry && entry.categories ? entry.categories : []
    return cats.indexOf("TerminalEmulator") >= 0 || /(^|\.)(foot|alacritty|kitty|ghostty|wezterm|konsole)$/.test(appId.toLowerCase())
  }
  readonly property string appName: {
    if (!win) return t("desktop")
    if (isTerminal) return t("terminal")
    if (entry && entry.name) return entry.name
    var n = appId.split(".").pop()
    return n ? n.charAt(0).toUpperCase() + n.slice(1) : t("app")
  }

  visible: !vertical
  implicitWidth: label.implicitWidth + 16
  implicitHeight: barSize

  Text {
    id: label
    anchors.centerIn: parent
    textFormat: Text.PlainText
    text: root.appName
    color: root.ink
    font.family: root.family
    font.pixelSize: 12
    font.weight: Font.Bold
    font.letterSpacing: 0.12
  }
}
