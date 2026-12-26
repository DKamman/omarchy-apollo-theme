#define WLR_USE_UNSTABLE

#include <unistd.h>

#include <any>
#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/config/shared/parserUtils/ParserUtils.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRuleEffectContainer.hpp>
#include <hyprland/src/config/lua/bindings/LuaBindingsInternal.hpp>
#include <hyprland/src/config/lua/types/LuaConfigColor.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include <hyprutils/string/VarList.hpp>

#include <fontconfig/fontconfig.h>
#include <pango/pangocairo.h>

#include <algorithm>
#include <format>
#include <utility>

#include "appName.hpp"
#include "barDeco.hpp"
#include "globals.hpp"
#include <hyprland/src/pointer/cursor/CursorShapeOverrideController.hpp>

extern "C" {
#include <lua.h>
#include <lauxlib.h>
}

// Do NOT change this function.
APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }

static void exitSeaGlass();

static void onNewWindow(PHLWINDOW window) {
  if (!g_pSeaGlassState)
    return;

  if (std::ranges::any_of(window->presentation().decorations(), [](const auto &d) { return d->getDisplayName() == "SeaGlassBar"; }))
    return;

  // Menus and tooltips of X11 apps are windows of their own.
  if (window->backend().traits().overrideRedirect)
    return;

  auto bar = makeShared<CSeaGlassBar>(window);
  g_pSeaGlassState->bars.emplace_back(bar);
  bar->m_self = bar;
  auto pane = makeShared<CSeaGlassPane>(window, bar->m_self);
  bar->m_paneDeco = pane;
  HyprlandAPI::addWindowDecoration(SEA_GLASS_PHANDLE, window, std::move(bar));
  HyprlandAPI::addWindowDecoration(SEA_GLASS_PHANDLE, window, std::move(pane));
}

static void onPreConfigReload() {
  if (!g_pSeaGlassState)
    return;

  g_pSeaGlassState->prevButtons = std::move(g_pSeaGlassState->buttons);
  g_pSeaGlassState->buttons.clear();
  g_pSeaGlassState->buttonsTouched = false;
  seaGlassAppCacheInvalidate();
}

// Fontconfig and Pango read the fonts there are once, so one installed since
// Hyprland started, by the theme that just set bar_text_font, needs a fresh look.
static void refreshFonts() {
  if (FcConfigUptoDate(nullptr))
    return;
  FcInitReinitialize();
  pango_cairo_font_map_set_default(nullptr);
}

static void onConfigReloaded() {
  if (!g_pSeaGlassState)
    return;

  if (Config::mgr() && !Config::mgr()->configVerifPassed() && !g_pSeaGlassState->buttonsTouched && g_pSeaGlassState->buttons.empty())
    g_pSeaGlassState->buttons = std::move(g_pSeaGlassState->prevButtons);
  g_pSeaGlassState->prevButtons.clear();
  g_pSeaGlassState->buttonsTouched = false;
  refreshFonts();

  for (auto &b : g_pSeaGlassState->bars) {
    if (const auto bar = b.lock())
      bar->onConfigReloaded();
  }
}

static void onUpdateWindowRules(PHLWINDOW window) {
  if (!g_pSeaGlassState)
    return;

  for (auto &b : g_pSeaGlassState->bars) {
    const auto bar = b.lock();
    if (!bar || bar->getOwner() != window)
      continue;

    bar->updateRules();
    window->updateWindowData();
    return;
  }
}

static void onFloating(PHLWINDOW window) {
  for (auto &b : g_pSeaGlassState->bars)
    if (const auto bar = b.lock(); bar && bar->getOwner() == window)
      bar->keepTitlebarReachable(nullptr);
}

int newSeaGlassLuaButton(lua_State *L) {
  if (!g_pSeaGlassState)
    return Config::Lua::Bindings::Internal::configError(L, "add_button: plugin is not initialized");

  g_pSeaGlassState->buttonsTouched = true;

  if (!lua_istable(L, 1))
    return Config::Lua::Bindings::Internal::configError(L, "add_button: expected a table { fg_color, size, icon, shape, action }");

  SSeaGlassButton button;

  {
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

    lua_getfield(L, 1, "fg_color");

    Config::Lua::CLuaConfigColor parser(0);
    auto err = parser.parse(L);
    if (err.errorCode != Config::Lua::PARSE_ERROR_OK)
      return Config::Lua::Bindings::Internal::configError(L, "add_button: failed to parse fg_color");

    button.fgcol = parser.parsed();
  }

  {
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

    lua_getfield(L, 1, "size");

    int isNum = 0;
    const lua_Integer size = lua_tointegerx(L, -1, &isNum);
    if (lua_type(L, -1) != LUA_TNUMBER || !isNum || size < 1 || size > 512)
      return Config::Lua::Bindings::Internal::configError(L, "add_button: size must be an integer between 1 and 512");

    button.size = static_cast<float>(size);
  }

  {
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

    lua_getfield(L, 1, "icon");

    if (lua_type(L, -1) != LUA_TSTRING)
      return Config::Lua::Bindings::Internal::configError(L, "add_button: icon must be a string");

    button.icon = lua_tostring(L, -1);
  }

  {
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

    lua_getfield(L, 1, "shape");

    if (!lua_isnil(L, -1) && lua_type(L, -1) != LUA_TSTRING)
      return Config::Lua::Bindings::Internal::configError(L, "add_button: shape must be a string");

    if (lua_type(L, -1) == LUA_TSTRING)
      button.shape = lua_tostring(L, -1);
  }

  {
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

    lua_getfield(L, 1, "action");

    if (lua_type(L, -1) != LUA_TSTRING)
      return Config::Lua::Bindings::Internal::configError(L, "add_button: action must be a string");

    button.action = lua_tostring(L, -1);
  }

  g_pSeaGlassState->buttons.push_back(std::move(button));

  return 0;
}

static PLUGIN_DESCRIPTION_INFO initializeSeaGlass(HANDLE handle) {
  if (g_pSeaGlassState) {
    exitSeaGlass();
    throw std::runtime_error("[hb] Plugin already loaded");
  }

  SEA_GLASS_PHANDLE = handle;

  const std::string HASH = __hyprland_api_get_hash();
  const std::string CLIENT_HASH = __hyprland_api_get_client_hash();

  if (HASH != CLIENT_HASH) {
    HyprlandAPI::addNotification(SEA_GLASS_PHANDLE,
                                 "Hyprland was updated, so Sea Glass's title bars have to be built again: ./install.sh --titlebar on",
                                 CHyprColor{1.0, 0.2, 0.2, 1.0}, 15000);
    throw std::runtime_error("[hb] Version mismatch");
  }

  auto state = makeUnique<SSeaGlassState>();

  state->config.barColor = makeShared<Config::Values::CColorValue>("plugin:seaglassbar:bar_color", "Change the bar color", 0x88333333);
  state->config.textColor = makeShared<Config::Values::CColorValue>("plugin:seaglassbar:col.text", "Change the text color", 0xffffffff);
  state->config.inactiveTextColor =
      makeShared<Config::Values::CColorValue>("plugin:seaglassbar:col.text_inactive", "Inactive title color; transparent means use col.text", 0x00000000);
  state->config.inactiveBarColor =
      makeShared<Config::Values::CColorValue>("plugin:seaglassbar:bar_color_inactive", "Inactive title bar color; transparent means use bar_color", 0x00000000);
  state->config.barHeight = makeShared<Config::Values::CIntValue>("plugin:seaglassbar:bar_height", "Change the bar's height", 15);
  state->config.barTextSize = makeShared<Config::Values::CIntValue>("plugin:seaglassbar:bar_text_size", "Change the bar's text size", 10);
  state->config.barTextWeight =
      makeShared<Config::Values::CFontWeightValue>("plugin:seaglassbar:bar_text_weight", "Bar's title text weight (e.g. \"bold\" or an integer 100-1000)", 400);
  state->config.barTitleEnabled =
      makeShared<Config::Values::CBoolValue>("plugin:seaglassbar:bar_title_enabled", "Whether to enable titles in the bar", true);
  state->config.barAppIcon =
      makeShared<Config::Values::CBoolValue>("plugin:seaglassbar:bar_app_icon", "Whether to show the app's icon in the bar", false);
  state->config.barTextFont = makeShared<Config::Values::CStringValue>("plugin:seaglassbar:bar_text_font", "Bar's text font", "Sans");
  state->config.barTextAlign =
      makeShared<Config::Values::CStringValue>("plugin:seaglassbar:bar_text_align", "Bar's text alignment", "center");
  state->config.barPadding = makeShared<Config::Values::CIntValue>("plugin:seaglassbar:bar_padding", "Padding of the bar", 7);
  state->config.barButtonPadding =
      makeShared<Config::Values::CIntValue>("plugin:seaglassbar:bar_button_padding", "Padding of the bar buttons", 5);
  state->config.buttonRounding =
      makeShared<Config::Values::CIntValue>("plugin:seaglassbar:button_rounding", "Button corner radius. -1 preserves the upstream circular style", -1);
  state->config.buttonHoverColor = makeShared<Config::Values::CColorValue>("plugin:seaglassbar:button_hover_color", "Color behind a button under the pointer", 0x2effffff);
  state->config.enabled = makeShared<Config::Values::CBoolValue>("plugin:seaglassbar:enabled", "Whether bars are enabled", false);
  state->config.onDoubleClick =
      makeShared<Config::Values::CStringValue>("plugin:seaglassbar:on_double_click", "Lua to run on a double click of the bar", "");

  const SP<Config::Values::IValue> configValues[] = {
      state->config.barColor,
      state->config.textColor,
      state->config.inactiveTextColor,
      state->config.inactiveBarColor,
      state->config.barHeight,
      state->config.barTextSize,
      state->config.barTextWeight,
      state->config.barTitleEnabled,
      state->config.barAppIcon,
      state->config.barTextFont,
      state->config.barTextAlign,
      state->config.barPadding,
      state->config.barButtonPadding,
      state->config.buttonRounding,
      state->config.buttonHoverColor,
      state->config.enabled,
      state->config.onDoubleClick,
  };

  for (const auto &value : configValues) {
    if (!HyprlandAPI::addConfigValueV2(SEA_GLASS_PHANDLE, value))
      throw std::runtime_error(std::string("[hb] Failed to register config value ") + value->name());
  }

  if (!HyprlandAPI::addLuaFunction(SEA_GLASS_PHANDLE, "seaglassbar", "add_button", ::newSeaGlassLuaButton))
    throw std::runtime_error("[hb] Failed to register seaglassbar.add_button");

  g_pSeaGlassState = std::move(state);
  g_pSeaGlassState->nobarRuleIdx = Desktop::Rule::windowEffects()->registerEffect("seaglassbar:no_bar");
  g_pSeaGlassState->barColorRuleIdx = Desktop::Rule::windowEffects()->registerEffect("seaglassbar:bar_color");
  g_pSeaGlassState->titleColorRuleIdx = Desktop::Rule::windowEffects()->registerEffect("seaglassbar:title_color");

  g_pSeaGlassState->listeners.windowOpen = Event::bus()->m_events.window.open.listen([](PHLWINDOW w) { onNewWindow(w); });
  g_pSeaGlassState->listeners.windowUpdateRules = Event::bus()->m_events.window.updateRules.listen([](PHLWINDOW w) { onUpdateWindowRules(w); });
  g_pSeaGlassState->listeners.windowFloating = Event::bus()->m_events.window.floating.listen([](PHLWINDOW w) { onFloating(w); });
  g_pSeaGlassState->listeners.preConfigReload = Event::bus()->m_events.config.preReload.listen([] { onPreConfigReload(); });
  g_pSeaGlassState->listeners.configReloaded = Event::bus()->m_events.config.reloaded.listen([] { onConfigReloaded(); });

  // add deco to existing windows
  for (auto &w : Desktop::windowState()->windows()) {
    if (!validMapped(w))
      continue;

    onNewWindow(w);
  }

  return {"seaglassbar", "Title bars that are one pane of glass with their window.", "Sea Glass, after hyprbars by Vaxry", "1.0"};
}

static void exitSeaGlass() {
  if (!g_pSeaGlassState)
    return;

  g_pSeaGlassState->listeners = {};

  if (g_pSeaGlassState->topEdgeCursorOwner) {
    g_pSeaGlassState->topEdgeCursorOwner = nullptr;
    Pointer::Cursor::overrideController->unsetOverride(Pointer::Cursor::CURSOR_OVERRIDE_UNKNOWN);
  }

  const auto existingBars = g_pSeaGlassState->bars;
  for (auto &b : existingBars) {
    if (const auto bar = b.lock()) {
      if (const auto pane = bar->m_paneDeco.lock())
        HyprlandAPI::removeWindowDecoration(SEA_GLASS_PHANDLE, pane.get());
      HyprlandAPI::removeWindowDecoration(SEA_GLASS_PHANDLE, bar.get());
    }
  }

  for (auto &m : State::monitorState()->monitors())
    m->m_scheduledRecalc = true;

  if (g_pHyprRenderer) {
    g_pHyprRenderer->context().m_pass.removeAllOfType("CSeaGlassBarElement");
    g_pHyprRenderer->context().m_pass.removeAllOfType("CSeaGlassSurface");
  }

  Desktop::Rule::windowEffects()->unregisterEffect(g_pSeaGlassState->barColorRuleIdx);
  Desktop::Rule::windowEffects()->unregisterEffect(g_pSeaGlassState->titleColorRuleIdx);
  Desktop::Rule::windowEffects()->unregisterEffect(g_pSeaGlassState->nobarRuleIdx);
  g_pSeaGlassState.reset();
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) { return initializeSeaGlass(handle); }
APICALL EXPORT void PLUGIN_EXIT() { exitSeaGlass(); }
