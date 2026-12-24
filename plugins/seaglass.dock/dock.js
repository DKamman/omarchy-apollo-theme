.pragma library

// Omarchy gives each monitor a block of ten workspaces: 1-10, 11-20, ...
function blockBase(workspaceId) {
  return workspaceId > 0 ? Math.floor((workspaceId - 1) / 10) * 10 : 0
}

// windows: [{ appId, address, ws }]. Returns one group per workspace of this
// monitor that has windows, plus the active one even when it is empty:
// [{ ws, label, apps: [{ appId, addresses }] }], in workspace order.
function groupByWorkspace(windows, activeWs) {
  var base = blockBase(activeWs)
  var byWs = {}
  windows.forEach(function (w) {
    if (!w.appId || w.ws <= base || w.ws > base + 10) return
    var apps = byWs[w.ws] || (byWs[w.ws] = [])
    var app = apps.find(function (a) { return a.appId === w.appId })
    if (app) app.addresses.push(w.address)
    else apps.push({ appId: w.appId, addresses: [w.address] })
  })
  var groups = []
  for (var ws = base + 1; ws <= base + 10; ws++)
    if (byWs[ws] || ws === activeWs) groups.push({ ws: ws, label: ws - base, apps: byWs[ws] || [] })
  return groups
}

// The window a click goes to: the first one, or the next if one has focus.
function nextAddress(addresses, focused) {
  return addresses[(addresses.indexOf(focused) + 1) % addresses.length]
}

function parsePins(text) {
  try {
    var pins = JSON.parse(text).dock.pinned
    return Array.isArray(pins) ? pins.filter(function (p) { return typeof p === "string" && p }) : []
  } catch (e) {
    return []
  }
}

function togglePin(pins, id) {
  return pins.indexOf(id) >= 0 ? pins.filter(function (p) { return p !== id }) : pins.concat(id)
}

// Omarchy's own Terminal and Browser pins stand for whichever app is the
// default, so any window of that kind belongs to them.
var standIns = { "omarchy-terminal": "TerminalEmulator", "omarchy-browser": "WebBrowser" }
function pinClaims(pin, id, categories) {
  return pin === id || (standIns[pin] !== undefined && (categories || []).indexOf(standIns[pin]) >= 0)
}

var strings = {
  en: { tip: "%1 · workspace %2", empty: "Workspace %1 · empty", pin: "Keep in dock", unpin: "Remove from dock", apps: "All apps", open: "New window", close: "Close window" },
  nl: { tip: "%1 · workspace %2", empty: "Workspace %1 · leeg", pin: "Vastzetten in dock", unpin: "Losmaken van dock", apps: "Alle apps", open: "Nieuw venster", close: "Venster sluiten" }
}
function text(lang, key) { return (strings[lang] || strings.en)[key] }
