#include "barDeco.hpp"

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/state/LayerState.hpp>
#include <hyprland/src/desktop/state/ViewHitTester.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/helpers/MiscFunctions.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/config/shared/animation/AnimationTree.hpp>
#include <hyprland/src/config/shared/parserUtils/ParserUtils.hpp>
#include <hyprland/src/config/lua/ConfigManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#include <hyprland/src/animation/AnimationManager.hpp>
#include <hyprland/src/protocols/LayerShell.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include "globals.hpp"
#include "BarPassElement.hpp"
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/pointer/cursor/CursorShapeOverrideController.hpp>
#include "appName.hpp"
#include "glass.hpp"
#include <hyprgraphics/image/Image.hpp>

#include <algorithm>
#include <climits>
#include <filesystem>

using namespace Render::GL;

static CHyprColor configColor(Config::INTEGER color) { return CHyprColor{static_cast<uint64_t>(color)}; }

// Runs a button's Lua in Hyprland's config, a moment later: it can move or close the
// window whose press is still being handled. The window is written into it now, and not
// chosen by what has focus then.
static void runAction(std::string code, const PHLWINDOW &window) {
  constexpr std::string_view token = "%WINDOW%";
  const auto address = std::format("0x{:x}", reinterpret_cast<uintptr_t>(window.get()));
  size_t offset = 0;
  while ((offset = code.find(token, offset)) != std::string::npos) {
    code.replace(offset, token.size(), address);
    offset += address.size();
  }
  g_pEventLoopManager->doLater([code] {
    if (const auto MGR = Config::Lua::mgr())
      if (const auto ERROR = MGR->eval(code))
        LOG(Log::ERR, "[seaglassbar] {}: {}", code, *ERROR);
  });
}

CSeaGlassBar::CSeaGlassBar(PHLWINDOW pWindow) : IHyprWindowDecoration(pWindow) {
  m_pWindow = pWindow;

  if (const auto PMONITOR = pWindow->m_monitor.lock())
    PMONITOR->m_scheduledRecalc = true;

  // button events
  m_pMouseButtonCallback =
      Event::bus()->m_events.input.mouse.button.listen([&](IPointer::SButtonEvent e, Event::SCallbackInfo &info) { onMouseButton(info, e); });
  m_pTouchDownCallback = Event::bus()->m_events.input.touch.down.listen([&](ITouch::SDownEvent e, Event::SCallbackInfo &info) { onTouchDown(info, e); });
  m_pTouchUpCallback = Event::bus()->m_events.input.touch.up.listen([&](ITouch::SUpEvent e, Event::SCallbackInfo &info) { onTouchUp(info, e); });

  // move events
  m_pTouchMoveCallback = Event::bus()->m_events.input.touch.motion.listen([&](ITouch::SMotionEvent e, Event::SCallbackInfo &info) { onTouchMove(info, e); });
  m_pMouseMoveCallback = Event::bus()->m_events.input.mouse.move.listen([&](Vector2D c, Event::SCallbackInfo &info) { onMouseMove(c); });

  Animation::mgr()->createAnimation(configColor(g_pSeaGlassState->config.barColor->value()), m_cRealBarColor,
                                    Config::animationTree()->getAnimationPropertyConfig("border"), pWindow, AVARDAMAGE_NONE);
  m_cRealBarColor->setUpdateCallback([&](auto) { damageEntire(); });
}

CSeaGlassBar::~CSeaGlassBar() {
  clearTopEdgeCursor();
  if (g_pSeaGlassState)
    std::erase(g_pSeaGlassState->bars, m_self);
}

SDecorationPositioningInfo CSeaGlassBar::getPositioningInfo() {
  const auto HEIGHT = std::max<Config::INTEGER>(0, g_pSeaGlassState->config.barHeight->value());
  const auto ENABLED = g_pSeaGlassState->config.enabled->value();

  SDecorationPositioningInfo info;
  info.policy = m_hidden ? DECORATION_POSITION_ABSOLUTE : DECORATION_POSITION_STICKY;
  info.edges = DECORATION_EDGE_TOP;
  info.priority = 10005; // over the border's, so that one goes around bar and app together
  info.reserved = true;
  info.desiredExtents = {{0, m_hidden || !ENABLED ? 0 : HEIGHT}, {0, 0}};
  return info;
}

void CSeaGlassBar::onPositioningReply(const SDecorationPositioningReply &reply) {
  if (reply.assignedGeometry.size() != m_bAssignedBox.size())
    m_bWindowSizeChanged = true;

  m_bAssignedBox = reply.assignedGeometry;
}

std::string CSeaGlassBar::getDisplayName() { return "SeaGlassBar"; }

bool CSeaGlassBar::inputIsValid() {
  const auto PWINDOW = m_pWindow.lock();
  if (m_hidden || !validMapped(PWINDOW) || !g_pSeaGlassState->config.enabled->value())
    return false;

  // The bars are still there under the lock screen.
  if (g_pSessionLockManager->isSessionLocked())
    return false;

  if (g_pSeatManager->m_seatGrab && (!PWINDOW->wlSurface() || !g_pSeatManager->m_seatGrab->accepts(PWINDOW->wlSurface()->resource())))
    return false;

  const auto MOUSE = g_pInputManager->getMouseCoordsInternal();
  auto PMONITOR = State::monitorState()->query().vec(MOUSE).run();

  if (!PMONITOR)
    return false;

  Desktop::CViewHitTester hitTester{*Desktop::viewState()};

  const auto WINDOWATCURSOR = hitTester.windowAt(MOUSE, Desktop::View::RESERVED_EXTENTS | Desktop::View::INPUT_EXTENTS | Desktop::View::ALLOW_FLOATING);

  auto focusState = Desktop::focusState();
  auto window = focusState->window();

  // The focused window's bar can sit under another window, and a press there
  // belongs to that window.
  if (WINDOWATCURSOR != m_pWindow && (m_pWindow != window || WINDOWATCURSOR))
    return false;

  PHLLS foundSurface = nullptr;
  Vector2D surfaceCoords;

  // Check Top Layer
  hitTester.layerSurfaceAt(MOUSE, &PMONITOR->m_layerSurfaceLayers[ZWLR_LAYER_SHELL_V1_LAYER_TOP], &surfaceCoords, &foundSurface);
  if (foundSurface)
    return false;

  // Check Overlay Layer
  hitTester.layerSurfaceAt(MOUSE, &PMONITOR->m_layerSurfaceLayers[ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY], &surfaceCoords, &foundSurface);
  if (foundSurface)
    return false;

  return true;
}

void CSeaGlassBar::onMouseButton(Event::SCallbackInfo &info, IPointer::SButtonEvent e) {
  if (e.button != BTN_LEFT)
    return;

  if (e.state != WL_POINTER_BUTTON_STATE_PRESSED) {
    // A titlebar drag can finish over a panel or another surface.
    if (m_bDraggingThis || m_bCancelledDown || m_bDragPending)
      handleUpEvent(info);
    return;
  }

  if (!inputIsValid())
    return;

  handleDownEvent(info, std::nullopt);
}

void CSeaGlassBar::onTouchDown(Event::SCallbackInfo &info, ITouch::SDownEvent e) {
  // Don't do anything if you're already grabbed a window with another finger
  if (!inputIsValid() || e.touchID != 0)
    return;

  handleDownEvent(info, e);
}

void CSeaGlassBar::onTouchUp(Event::SCallbackInfo &info, ITouch::SUpEvent e) {
  // A tap on a button, or a double tap, leaves no drag pending, and its press
  // was taken all the same: left armed, the bar would swallow the release of
  // the next mouse click in the window.
  if (!m_bTouchEv || e.touchID != m_touchId || !(m_bDragPending || m_bCancelledDown || m_bDraggingThis))
    return;

  handleUpEvent(info);
}

void CSeaGlassBar::onMouseMove(Vector2D coords) {
  // Hovered buttons are highlighted, so redraw when the pointer moves between
  // them, also with hardware cursors.
  damageOnButtonHover();
  updateTopEdgeCursor();

  if (!m_bDragPending || m_bTouchEv || !validMapped(m_pWindow) || m_touchId != 0)
    return;

  m_bDragPending = false;
  handleMovement();
}

void CSeaGlassBar::onTouchMove(Event::SCallbackInfo &info, ITouch::SMotionEvent e) {
  if (!m_bDragPending || !m_bTouchEv || !validMapped(m_pWindow) || e.touchID != m_touchId)
    return;

  if (!m_bDraggingThis) {
    // Initial setup for dragging a window.
    (void)Config::Actions::floatWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_ENABLE, m_pWindow.lock());
    // Pin it so you can change workspaces while dragging a window
    (void)Config::Actions::pinWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_ENABLE, m_pWindow.lock());

    g_layoutManager->beginDragTarget(m_pWindow.lock()->layoutTarget(), MBIND_MOVE);
    m_bDraggingThis = true;
  }
}

void CSeaGlassBar::handleDownEvent(Event::SCallbackInfo &info, std::optional<ITouch::SDownEvent> touchEvent) {
  m_bTouchEv = touchEvent.has_value();
  if (m_bTouchEv)
    m_touchId = touchEvent.value().touchID;

  const auto PWINDOW = m_pWindow.lock();

  auto COORDS = cursorRelativeToBar();
  if (m_bTouchEv) {
    ITouch::SDownEvent e = touchEvent.value();
    PHLMONITOR PMONITOR = nullptr;
    for (auto &m : State::monitorState()->monitors()) {
      if (m->m_name == (!e.device->m_boundOutput.empty() ? e.device->m_boundOutput : "")) {
        PMONITOR = m;
        break;
      }
    }
    PMONITOR = PMONITOR ? PMONITOR : Desktop::focusState()->monitor();
    COORDS = Vector2D(PMONITOR->m_position.x + e.pos.x * PMONITOR->m_size.x, PMONITOR->m_position.y + e.pos.y * PMONITOR->m_size.y) - assignedBoxGlobal().pos();
  }

  const auto HEIGHT = g_pSeaGlassState->config.barHeight->value();
  const auto ON_DOUBLE_CLICK = g_pSeaGlassState->config.onDoubleClick->value();

  // Hyprland measures its border resize band from the window's content, so for
  // a titled window the band sits under the bar and the edge above the bar
  // never resizes. A press in the band at the bar's top starts that resize here.
  if (!m_bTouchEv && startTopEdgeResize(info, PWINDOW, COORDS))
    return;

  if (!VECINRECT(COORDS, 0, 0, assignedBoxGlobal().w, HEIGHT - 1)) {

    if (m_bDraggingThis) {
      if (m_bTouchEv)
        (void)Config::Actions::floatWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_DISABLE);
      g_layoutManager->endDragTarget();
      LOG(Log::DEBUG, "[seaglassbar] Dragging ended on {:x}", (uintptr_t)PWINDOW.get());
    }

    m_bDraggingThis = false;
    m_bDragPending = false;
    m_bTouchEv = false;
    return;
  }

  if (Desktop::focusState()->window() != PWINDOW)
    Desktop::focusState()->fullWindowFocus(PWINDOW, Desktop::FOCUS_REASON_CLICK);

  if (PWINDOW->isFloating())
    Desktop::windowState()->raise(PWINDOW);

  info.cancelled = true;
  m_bCancelledDown = true;

  if (doButtonPress(COORDS))
    return;

  if (!ON_DOUBLE_CLICK.empty() &&
      std::chrono::duration_cast<std::chrono::milliseconds>(Time::steadyNow() - m_lastMouseDown).count() < 400 /* Arbitrary delay I found suitable */) {
    runAction(ON_DOUBLE_CLICK, PWINDOW);
    m_lastMouseDown = {};
    m_bDragPending = false;
  } else {
    m_lastMouseDown = Time::steadyNow();
    m_bDragPending = true;
  }
}

// The band that resizes the window from the top, with the cursor shape that
// says so, or nothing outside it. It runs from a few pixels into the bar out
// over the border and the grab area beyond it, across the bar's width and the
// grab area at its corners. The part above the bar alone is as thin as the
// border and grab area, which is hard to find with nothing pointing it out.
std::string CSeaGlassBar::topEdgeShapeAt(PHLWINDOW window, const Vector2D &coords) {
  static const auto RESIZEONBORDER = CConfigValue<Config::INTEGER>("general:resize_on_border");
  static const auto EXTENDGRAB = CConfigValue<Config::INTEGER>("general:extend_border_grab_area");
  constexpr double INSET = 4;

  if (m_hidden || !*RESIZEONBORDER || !window || !window->isFloating() || Fullscreen::controller()->isFullscreen(window))
    return {};

  const double GRAB = window->presentation().borderSize() + *EXTENDGRAB;
  const double WIDTH = assignedBoxGlobal().w;
  // The band stops short of the buttons, which sit centered in the bar: a
  // press on the top of a tall one is still a press on the button.
  const double HEIGHT = g_pSeaGlassState->config.barHeight->value();
  if (HEIGHT < 1)
    return {};
  double       DEPTH  = std::min(INSET, HEIGHT / 4.0);
  for (const auto &button : g_pSeaGlassState->buttons)
    DEPTH = std::clamp((HEIGHT - button.size) / 2.0, 0.0, DEPTH);
  if (coords.y >= DEPTH || coords.y < -GRAB || coords.x < -GRAB || coords.x >= WIDTH + GRAB)
    return {};

  if (coords.x < 0)
    return "top_left_corner";
  if (coords.x >= WIDTH)
    return "top_right_corner";
  return "top_side";
}

// Hyprland points out the border it resizes from, but it measures that border
// from the window's content, under the bar, so it never shows over the band
// this bar resizes from. Show it there instead.
void CSeaGlassBar::updateTopEdgeCursor() {
  if (m_bDraggingThis)
    return;

  const auto window = m_pWindow.lock();
  auto shape = topEdgeShapeAt(window, cursorRelativeToBar());
  if (!shape.empty() && (!g_pSeaGlassState->config.enabled->value() || !inputIsValid()))
    shape.clear();

  if (shape.empty()) {
    clearTopEdgeCursor();
    return;
  }

  auto &owner = g_pSeaGlassState->topEdgeCursorOwner;
  if (owner == this && shape == m_topEdgeShape)
    return;
  if (owner && owner != this)
    owner->m_topEdgeShape.clear();

  owner = this;
  m_topEdgeShape = shape;
  Pointer::Cursor::overrideController->setOverride(shape, Pointer::Cursor::CURSOR_OVERRIDE_UNKNOWN);
}

void CSeaGlassBar::clearTopEdgeCursor() {
  if (!g_pSeaGlassState)
    return;
  auto &owner = g_pSeaGlassState->topEdgeCursorOwner;
  if (owner != this)
    return;

  owner = nullptr;
  m_topEdgeShape.clear();
  Pointer::Cursor::overrideController->unsetOverride(Pointer::Cursor::CURSOR_OVERRIDE_UNKNOWN);
}

bool CSeaGlassBar::startTopEdgeResize(Event::SCallbackInfo &info, PHLWINDOW window, const Vector2D &coords) {
  const auto shape = topEdgeShapeAt(window, coords);
  if (shape.empty())
    return false;

  if (Desktop::focusState()->window() != window)
    Desktop::focusState()->fullWindowFocus(window, Desktop::FOCUS_REASON_CLICK);
  Desktop::windowState()->raise(window);

  const auto corner = shape == "top_left_corner"  ? Layout::CORNER_TOPLEFT
                    : shape == "top_right_corner" ? Layout::CORNER_TOPRIGHT
                                                  : Layout::CORNER_TOP;
  g_layoutManager->beginDragTarget(window->layoutTarget(), MBIND_RESIZE, corner);

  // The press never reaches Hyprland, so neither does the release: the up
  // handler ends the resize the way it ends a titlebar drag.
  info.cancelled = true;
  m_bCancelledDown = true;
  m_bDraggingThis = true;
  m_bDragPending = false;
  return true;
}

void CSeaGlassBar::handleUpEvent(Event::SCallbackInfo &info) {
  // Only the bar that took the press gets here, and its window can have lost
  // focus by the release, as one minimized from its own button has. The
  // release is still this bar's: left armed, it would swallow the release of
  // a later click in the window, and the app would see the button held down.
  if (m_bCancelledDown)
    info.cancelled = true;

  m_bCancelledDown = false;

  if (m_bDraggingThis) {
    const bool MOVING = !m_bTouchEv && g_layoutManager->dragController()->mode() == MBIND_MOVE;
    g_layoutManager->endDragTarget();
    m_bDraggingThis = false;
    if (m_bTouchEv)
      (void)Config::Actions::floatWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_DISABLE);
    else if (MOVING)
      keepTitlebarReachable(State::monitorState()->query().vec(g_pInputManager->getMouseCoordsInternal()).run());

    LOG(Log::DEBUG, "[seaglassbar] Dragging ended on {:x}", (uintptr_t)m_pWindow.lock().get());
  }

  m_bDragPending = false;
  m_bTouchEv = false;
  m_touchId = 0;
  updateTopEdgeCursor();
}

void CSeaGlassBar::handleMovement() {
  m_lastMouseDown = {};
  const auto window = m_pWindow.lock();
  const auto cursor = g_pInputManager->getMouseCoordsInternal();
  const auto bar = assignedBoxGlobal();
  const auto anchor = std::clamp((cursor.x - bar.x) / std::max(1.0, bar.w), 0.0, 1.0);
  const auto offset = std::clamp(cursor.y - bar.y, 0.0, std::max(0.0, bar.h));
  const bool maximized = Fullscreen::controller()->isFullscreen(window, Fullscreen::FSMODE_MAXIMIZED);
  if (maximized)
    Fullscreen::controller()->setFullscreenMode(window, Fullscreen::FSMODE_NONE);

  if (maximized) {
    auto box = window->layoutTarget()->position();
    const auto reserved = window->getFullWindowReservedArea();
    box.x = cursor.x - box.w * anchor;
    box.y = cursor.y + reserved.topLeft.y - offset;
    g_layoutManager->setTargetGeom(box, window->layoutTarget());
    window->layoutTarget()->warpPositionSize();
  }
  g_layoutManager->beginDragTarget(window->layoutTarget(), MBIND_MOVE);
  m_bDraggingThis = true;
  LOG(Log::DEBUG, "[seaglassbar] Dragging initiated on {:x}", (uintptr_t)m_pWindow.lock().get());
  return;
}

void CSeaGlassBar::keepTitlebarReachable(PHLMONITOR monitor) {
  // A window dropped with its titlebar under a top bar or off the screen can't be
  // dragged back, and one that comes loose from the tiles can end up there too, so keep the reserved top (border and titlebar)
  // between the top and bottom of the work area.
  const auto window = m_pWindow.lock();
  if (!validMapped(window) || !window->isFloating())
    return;

  monitor = monitor ? monitor : window->m_monitor.lock();
  if (!monitor)
    return;

  const auto work = monitor->logicalBoxMinusReserved();
  const auto reserved = window->getFullWindowReservedArea();
  auto box = window->layoutTarget()->position();
  const double top = box.y - reserved.topLeft.y;
  const double reachable = std::clamp(top, work.y, std::max(work.y, work.y + work.h - reserved.topLeft.y));
  if (std::abs(reachable - top) < 0.5)
    return;

  box.y = reachable + reserved.topLeft.y;
  g_layoutManager->setTargetGeom(box, window->layoutTarget());
  LOG(Log::DEBUG, "[seaglassbar] Moved {:x} to keep its titlebar reachable", (uintptr_t)window.get());
}

// Where every button goes, which drawing, hovering, clicking and the title all
// read, so they can't disagree. Buttons run inward from the right in the order
// they were added: from the first that no longer fits, none are visible. The room
// they take from the title counts them all.
CSeaGlassBar::SButtonLayout CSeaGlassBar::buttonLayout() {
  const auto BARPADDING = g_pSeaGlassState->config.barPadding->value();
  const auto BARBUTTONPADDING = g_pSeaGlassState->config.barButtonPadding->value();

  SButtonLayout layout;
  layout.barWidth = (int)assignedBoxGlobal().w;
  layout.room = BARBUTTONPADDING;

  float offset = BARPADDING;
  float available = layout.barWidth - BARPADDING * 2;
  bool fits = true;

  for (const auto &button : g_pSeaGlassState->buttons) {
    const float SPACE = std::max(0.0f, button.size) + BARBUTTONPADDING;

    fits = fits && available >= SPACE;
    available -= SPACE;
    if (fits)
      layout.visible.push_back({.offset = offset, .size = button.size});
    offset += SPACE;
    layout.room += SPACE;
  }

  return layout;
}

// The visible button at a point of the bar, or -1.
int CSeaGlassBar::buttonAt(const SButtonLayout &layout, const Vector2D &coords) {
  const auto HEIGHT = g_pSeaGlassState->config.barHeight->value();

  for (size_t i = 0; i < layout.visible.size(); ++i) {
    const auto &spot = layout.visible[i];
    const auto pos = Vector2D{spot.x(layout.barWidth, 1.0f), (HEIGHT - spot.size) / 2.0}.floor();
    if (VECINRECT(coords, pos.x, pos.y, pos.x + spot.size, pos.y + spot.size))
      return i;
  }

  return -1;
}

bool CSeaGlassBar::doButtonPress(const Vector2D &coords) {
  const int HIT = buttonAt(buttonLayout(), coords);
  if (HIT < 0)
    return false;

  runAction(g_pSeaGlassState->buttons[HIT].action, m_pWindow.lock());
  return true;
}

void CSeaGlassBar::renderBarTitle(const Vector2D &bufferSize, const float scale) {
  const auto INACTIVETEXT = g_pSeaGlassState->config.inactiveTextColor->value();
  const auto COLORVAL = !m_bTitleFocused && configColor(INACTIVETEXT).a > 0 ? INACTIVETEXT : g_pSeaGlassState->config.textColor->value();
  const auto SIZE = g_pSeaGlassState->config.barTextSize->value();
  const auto WEIGHT = g_pSeaGlassState->config.barTextWeight->value();
  const auto FONT = g_pSeaGlassState->config.barTextFont->value();
  const auto ALIGN = g_pSeaGlassState->config.barTextAlign->value();
  const auto BARPADDING = g_pSeaGlassState->config.barPadding->value();

  const int scaledSize = std::round(SIZE * scale);
  const auto scaledButtonsSize = buttonLayout().titleRoom(ALIGN == "left") * scale;
  const auto scaledBarPadding = BARPADDING * scale;
  const int paddingTotal = scaledBarPadding * 2 + scaledButtonsSize + (iconTexture(scale) ? std::round(iconSpace() * scale) : 0);
  const int maxWidth = std::clamp(static_cast<int>(bufferSize.x - paddingTotal), 0, INT_MAX);

  if (m_szLastTitle.empty() || maxWidth < 1 || scaledSize < 1) {
    m_pTextTex = nullptr;
    return;
  }

  const CHyprColor COLOR = m_bForcedTitleColor.value_or(configColor(COLORVAL));
  m_pTextTex = g_pHyprRenderer->renderText(m_szLastTitle, COLOR, scaledSize, false, FONT, maxWidth, WEIGHT.m_value);
}

// The icon is a little taller than the title's letters and sits a short way
// before them. Both are in logical pixels, and nothing when there is no icon.
float CSeaGlassBar::iconSize() {
  if (m_szIcon.empty())
    return 0;
  const auto HEIGHT = g_pSeaGlassState->config.barHeight->value();
  return std::clamp<float>(HEIGHT - 12, 12, 20);
}

float CSeaGlassBar::iconSpace() {
  const auto SIZE = iconSize();
  return SIZE > 0 ? SIZE + std::round(g_pSeaGlassState->config.barPadding->value() * 0.6) : 0;
}

// More than any icon or bar needs, and little enough to read while drawing.
static constexpr size_t MAX_IMAGE_BYTES = 8 << 20;

// Loads an icon at a size in physical pixels, or nothing when it won't load. It
// keeps its proportions, centered. An SVG is drawn at the size it will show. Any
// other image loads at its own size, often 256px, and the GPU shrinking that
// tenfold samples it without filtering into jagged edges, so cairo scales it first.
static SP<Render::ITexture> loadImage(const std::string &path, const int width, const int height) {
  if (path.empty() || width < 1 || height < 1)
    return nullptr;

  // Only a regular file: opening a FIFO would hang the compositor.
  std::error_code error;
  if (!std::filesystem::is_regular_file(path, error))
    return nullptr;
  const auto BYTES = std::filesystem::file_size(path, error);
  if (error || BYTES > MAX_IMAGE_BYTES)
    return nullptr;

  const Vector2D SIZE{width, height};
  const auto IMAGE = makeUnique<Hyprgraphics::CImage>(path, SIZE);
  if (!IMAGE->success() || !IMAGE->cairoSurface())
    return nullptr;

  const auto SOURCE = IMAGE->cairoSurface()->cairo();
  const int  SOURCEW = cairo_image_surface_get_width(SOURCE);
  const int  SOURCEH = cairo_image_surface_get_height(SOURCE);
  if (SOURCEW <= 0 || SOURCEH <= 0)
    return nullptr;
  if (SOURCEW == width && SOURCEH == height)
    return g_pHyprRenderer->createTexture(SOURCE);

  const auto SCALED = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, width, height);
  if (cairo_surface_status(SCALED) != CAIRO_STATUS_SUCCESS) {
    cairo_surface_destroy(SCALED);
    return nullptr;
  }
  const auto CAIRO  = cairo_create(SCALED);
  const double FIT  = std::min(double(width) / SOURCEW, double(height) / SOURCEH);
  cairo_translate(CAIRO, (width - SOURCEW * FIT) / 2.0, (height - SOURCEH * FIT) / 2.0);
  cairo_scale(CAIRO, FIT, FIT);
  cairo_set_source_surface(CAIRO, SOURCE, 0, 0);
  cairo_pattern_set_filter(cairo_get_source(CAIRO), CAIRO_FILTER_GOOD);
  cairo_paint(CAIRO);
  cairo_destroy(CAIRO);
  cairo_surface_flush(SCALED);

  const auto TEXTURE = g_pHyprRenderer->createTexture(SCALED);
  cairo_surface_destroy(SCALED);
  return TEXTURE;
}

SP<Render::ITexture> CSeaGlassBar::iconTexture(const float scale) {
  if (m_szIcon.empty())
    return nullptr;

  const auto [slot, fresh] = m_iconTexByScale.try_emplace(static_cast<int>(std::round(scale * 100)));
  // One that failed is left empty; one lost with its context is drawn again.
  if (!fresh && (!slot->second || slot->second->m_texID != 0))
    return slot->second;

  const int PX = std::round(iconSize() * scale);
  slot->second = loadImage(m_szIcon, PX, PX);
  return slot->second;
}

// Draws a button's icon when its shape is one the plugin knows, and nothing
// otherwise, which leaves the button to its icon text. Glyphs come from
// whichever font has them, so a set of them never quite shares a box, a
// baseline or a stroke. Drawn, they all sit in one frame with one stroke, laid
// out in whole physical pixels: a tenth of the button for the stroke, half of
// it for the frame.
static SP<Render::ITexture> drawButtonShape(const std::string &shape, const CHyprColor &color, const float buttonSize, const float scale) {
  const bool MINIMIZE = shape == "minimize", MAXIMIZE = shape == "maximize", TILE = shape == "tile", FLOAT = shape == "float", CLOSE = shape == "close";
  if (!MINIMIZE && !MAXIMIZE && !TILE && !FLOAT && !CLOSE)
    return nullptr;

  const int SIZE   = std::max(1, static_cast<int>(std::round(buttonSize * scale)));
  const int STROKE = std::max(1, static_cast<int>(std::round(buttonSize * scale / 20.0)));
  int       frame  = std::max(STROKE * 3, static_cast<int>(std::round(buttonSize * scale / 2.0)));
  // The lines through the middle only land on whole pixels in a frame as odd
  // or as even as the stroke.
  if ((frame - STROKE) % 2 != 0)
    frame++;
  const double ORIGIN = std::floor((SIZE - frame) / 2.0);
  const double MIDDLE = ORIGIN + frame / 2.0;

  const auto SURFACE = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, SIZE, SIZE);
  const auto CAIRO   = cairo_create(SURFACE);
  cairo_set_source_rgba(CAIRO, color.r, color.g, color.b, color.a);
  cairo_set_line_width(CAIRO, STROKE);

  if (MINIMIZE) {
    cairo_rectangle(CAIRO, ORIGIN, MIDDLE - STROKE / 2.0, frame, STROKE);
    cairo_fill(CAIRO);
  } else if (CLOSE) {
    // Diagonals reach further than a square's sides look to, so the cross is
    // drawn a stroke short of the frame all round.
    const double FROM = ORIGIN + STROKE, TO = ORIGIN + frame - STROKE;
    cairo_set_line_cap(CAIRO, CAIRO_LINE_CAP_SQUARE);
    cairo_move_to(CAIRO, FROM, FROM);
    cairo_line_to(CAIRO, TO, TO);
    cairo_move_to(CAIRO, TO, FROM);
    cairo_line_to(CAIRO, FROM, TO);
    cairo_stroke(CAIRO);
  } else if (FLOAT) {
    // A window loose over another one: the back one shows only where it sticks out.
    const double PANE = std::round(frame * 0.7), FAR = ORIGIN + frame - PANE;
    cairo_rectangle(CAIRO, ORIGIN + STROKE / 2.0, FAR + STROKE / 2.0, PANE - STROKE, PANE - STROKE);
    cairo_stroke(CAIRO);
    cairo_move_to(CAIRO, FAR + STROKE / 2.0, FAR - STROKE);
    cairo_line_to(CAIRO, FAR + STROKE / 2.0, ORIGIN + STROKE / 2.0);
    cairo_line_to(CAIRO, ORIGIN + frame - STROKE / 2.0, ORIGIN + STROKE / 2.0);
    cairo_line_to(CAIRO, ORIGIN + frame - STROKE / 2.0, ORIGIN + PANE - STROKE / 2.0);
    cairo_line_to(CAIRO, ORIGIN + PANE + STROKE, ORIGIN + PANE - STROKE / 2.0);
    cairo_stroke(CAIRO);
  } else {
    cairo_rectangle(CAIRO, ORIGIN + STROKE / 2.0, ORIGIN + STROKE / 2.0, frame - STROKE, frame - STROKE);
    cairo_stroke(CAIRO);
    if (TILE) {
      // A master pane on the left and two stacked on the right.
      cairo_rectangle(CAIRO, MIDDLE - STROKE / 2.0, ORIGIN, STROKE, frame);
      cairo_rectangle(CAIRO, MIDDLE, MIDDLE - STROKE / 2.0, frame / 2.0, STROKE);
      cairo_fill(CAIRO);
    }
  }

  cairo_destroy(CAIRO);
  cairo_surface_flush(SURFACE);
  const auto TEXTURE = g_pHyprRenderer->createTexture(SURFACE);
  cairo_surface_destroy(SURFACE);
  return TEXTURE;
}

void CSeaGlassBar::renderBarButtons(Render::CRenderContext &ctx, const CBox &barBox, const float scale, const float a) {
  const auto ROUNDING = g_pSeaGlassState->config.buttonRounding->value();
  const auto HOVERCOLOR = configColor(g_pSeaGlassState->config.buttonHoverColor->value());
  const auto LAYOUT = buttonLayout();
  const bool FOCUSED = m_pWindow.lock() == Desktop::focusState()->window();
  const int HOVERED = inputIsValid() ? buttonAt(LAYOUT, cursorRelativeToBar()) : -1;

  for (size_t i = 0; i < LAYOUT.visible.size(); ++i) {
    auto &button = g_pSeaGlassState->buttons[i];
    const auto SIZE = button.size * scale;
    CBox box = {barBox.x + LAYOUT.visible[i].x(barBox.w, scale), barBox.y + (barBox.h - SIZE) / 2.0, SIZE, SIZE};
    box.round();
    if (box.w < 1 || box.h < 1)
      continue;

    if (HOVERED == static_cast<int>(i)) {
      auto color = HOVERCOLOR;
      color.a *= a;
      const int MOST = static_cast<int>(std::round(SIZE / 2.0));
      g_pHyprOpenGL->renderRect(ctx, box, color, {.round = ROUNDING < 0 ? MOST : std::clamp(static_cast<int>(std::round(ROUNDING * scale)), 0, MOST)});
    }

    // The tile button says where it leads: into the tiles, or out of them.
    const bool TILED = button.shape == "tile" && !m_pWindow->isFloating();
    auto &icon = button.iconTex[static_cast<int>(std::round(scale * 100)) * 2 + TILED];
    if (!icon || icon->m_texID == 0) {
      icon = drawButtonShape(TILED ? "float" : button.shape, button.fgcol, button.size, scale);
      const int FONTSIZE = static_cast<int>(std::round(button.size * 0.62 * scale));
      if (!icon && !button.icon.empty() && FONTSIZE >= 1)
        icon = g_pHyprRenderer->renderText(button.icon, button.fgcol, FONTSIZE, false, "sans", static_cast<int>(std::round(SIZE)));
    }
    if (!icon || icon->m_texID == 0)
      continue;

    CBox pos = {box.x + (box.w - icon->m_size.x) / 2.0, box.y + (box.h - icon->m_size.y) / 2.0, icon->m_size.x, icon->m_size.y};
    pos.round(); // half a pixel off would blur it (hyprwm/hyprland-plugins#711)
    g_pHyprOpenGL->renderTexture(ctx, icon, pos, {.a = a * (FOCUSED || HOVERED == static_cast<int>(i) ? 1.F : 0.6F)});
  }

  const unsigned int HOVERSTATE = HOVERED >= 0 && HOVERED < 32 ? 1u << HOVERED : 0;
  if (HOVERSTATE != m_iButtonHoverState) {
    m_iButtonHoverState = HOVERSTATE;
    damageEntire();
  }
}

void CSeaGlassBar::draw(Render::CRenderContext &ctx, PHLMONITOR pMonitor, const float &a, const Render::SWindowRenderPresentation &presentation) {
  const auto ENABLED = g_pSeaGlassState->config.enabled->value();
  m_pane.reset();

  if (m_bLastEnabledState != ENABLED) {
    m_bLastEnabledState = ENABLED;
    if (!ENABLED)
      clearTopEdgeCursor();
    g_pDecorationPositioner->repositionDeco(this);
  }

  const auto PWINDOW = m_pWindow.lock();
  if (m_hidden || !ENABLED || !validMapped(PWINDOW) || !PWINDOW->m_ruleApplicator->decorate().valueOrDefault())
    return;

  const auto HEIGHT = g_pSeaGlassState->config.barHeight->value();
  if (m_iLastHeight != HEIGHT) {
    if (m_iLastHeight != 0) {
      m_iconTexByScale.clear();
      m_titleTexByScale.clear();
    }
    m_iLastHeight = HEIGHT;
    g_pDecorationPositioner->repositionDeco(this);
    PWINDOW->layoutTarget()->recalc();
  }
  if (HEIGHT < 1)
    return;

  m_pane = makeShared<SGlassPane>(PWINDOW, pMonitor, presentation, HEIGHT, a);
  // The window's own shouldBlur() is false for a solid app, and its bar is glass too.
  static auto PBLUR = CConfigValue<Config::INTEGER>("decoration:blur:enabled");
  m_pane->blur = !ctx.m_renderingSnapshot && *PBLUR && !PWINDOW->m_ruleApplicator->noBlur().valueOrDefault();
  Render::IHyprRenderer::addPassElement(ctx, makeUnique<CSeaGlassBarElement>(CSeaGlassBarElement::SBarData{m_self, m_pane}));
}

void CSeaGlassBar::renderPass(Render::CRenderContext &ctx, PHLMONITOR pMonitor, const SGlassPane &pane) {
  const auto PWINDOW = m_pWindow.lock();
  if (!PWINDOW || pane.bar.w < 1 || pane.bar.h < 1)
    return;

  const bool FOCUSED = PWINDOW == Desktop::focusState()->window();
  const auto INACTIVEBAR = g_pSeaGlassState->config.inactiveBarColor->value();
  const CHyprColor DEST_COLOR = m_bForcedBarColor.value_or(configColor(!FOCUSED && INACTIVEBAR != 0 ? INACTIVEBAR : g_pSeaGlassState->config.barColor->value()));
  if (DEST_COLOR != m_cRealBarColor->goal())
    *m_cRealBarColor = DEST_COLOR;

  CHyprColor color = m_cRealBarColor->value();
  color.a *= pane.alpha;
  pane.draw(ctx, color);

  // The icon and title are rendered at the monitor's scale. A window dragged
  // between monitors of different scales is drawn on each, so one texture is
  // kept per scale; otherwise it shows at the other monitor's size.
  // The icon takes room from the title, so one coming or going redraws it.
  const float SCALE = pMonitor->m_scale;
  const std::string icon = g_pSeaGlassState->config.barAppIcon->value() ? seaGlassAppIcon(PWINDOW->metadata().appID()) : "";
  const bool ICONCHANGED = icon != m_szIcon;
  if (ICONCHANGED) {
    m_szIcon = icon;
    m_iconTexByScale.clear();
  }
  const auto ICONTEX = iconTexture(SCALE);

  if (g_pSeaGlassState->config.barTitleEnabled->value()) {
    // The app's name is steadier than a window title, which for a web app is often
    // just its domain or the page it is on. Windows no launcher claims keep theirs.
    std::string title = seaGlassAppName(PWINDOW->metadata().appID());
    if (title.empty())
      title = PWINDOW->metadata().title();
    if (FOCUSED != m_bTitleFocused) {
      m_bTitleFocused = FOCUSED;
      m_bTitleColorChanged |= !m_bForcedTitleColor && configColor(g_pSeaGlassState->config.inactiveTextColor->value()).a > 0;
    }
    if (m_szLastTitle != title || m_bWindowSizeChanged || m_bTitleColorChanged || ICONCHANGED)
      m_titleTexByScale.clear();
    m_szLastTitle = title;
    auto &tex = m_titleTexByScale[static_cast<int>(std::round(SCALE * 100))];
    if (!tex || tex->m_texID == 0) {
      renderBarTitle(pane.bar.size(), SCALE);
      tex = m_pTextTex;
    }
    m_pTextTex = tex;
  } else {
    m_pTextTex = nullptr;
    m_titleTexByScale.clear();
  }

  if (m_pTextTex || ICONTEX) {
    const auto PADDING = g_pSeaGlassState->config.barPadding->value() * SCALE;
    const bool LEFT = g_pSeaGlassState->config.barTextAlign->value() == "left";
    const auto ICONSIZE = ICONTEX ? std::round(iconSize() * SCALE) : 0.0;
    const auto ICONSPACE = ICONTEX ? std::round(iconSpace() * SCALE) : 0.0;
    // The icon and the title are placed as one: left with the icon first, or
    // centered together. With the title off, the icon sits on its own.
    const auto WIDTH = m_pTextTex ? m_pTextTex->m_size.x + ICONSPACE : ICONSIZE;
    const auto X = pane.bar.x + std::round(LEFT ? PADDING : (pane.bar.w - WIDTH) / 2.0);

    if (ICONTEX && pane.bar.w - PADDING * 2 - buttonLayout().titleRoom(LEFT) * SCALE >= ICONSIZE)
      g_pHyprOpenGL->renderTexture(ctx, ICONTEX, {X, pane.bar.y + std::round((pane.bar.h - ICONSIZE) / 2.0), ICONSIZE, ICONSIZE}, {.a = pane.alpha});
    if (m_pTextTex)
      g_pHyprOpenGL->renderTexture(ctx, m_pTextTex,
                                   {X + ICONSPACE, pane.bar.y + std::round((pane.bar.h - m_pTextTex->m_size.y) / 2.0), m_pTextTex->m_size.x, m_pTextTex->m_size.y},
                                   {.a = pane.alpha});
  }

  renderBarButtons(ctx, pane.bar, SCALE, pane.alpha);

  m_bWindowSizeChanged = false;
  m_bTitleColorChanged = false;
}

eDecorationType CSeaGlassBar::getDecorationType() { return DECORATION_CUSTOM; }

void CSeaGlassBar::updateWindow(PHLWINDOW pWindow) {
  updateRules();
  damageEntire();
}

void CSeaGlassBar::onConfigReloaded() {
  m_bTitleColorChanged = true;
  m_pTextTex = nullptr;
  m_titleTexByScale.clear();
  m_iconTexByScale.clear();

  g_pDecorationPositioner->repositionDeco(this);

  // Bars start disabled, so the reload that enables them has to make room for
  // them, as a change in m_hidden does.
  const auto ENABLED = g_pSeaGlassState->config.enabled->value();
  if (!ENABLED)
    clearTopEdgeCursor();
  if (m_bLastEnabledState != ENABLED) {
    m_bLastEnabledState = ENABLED;
    if (const auto PWINDOW = m_pWindow.lock(); PWINDOW)
      if (const auto monitor = PWINDOW->m_monitor.lock())
        monitor->m_scheduledRecalc = true;
  }

  damageEntire();
}

void CSeaGlassBar::damageEntire() { g_pHyprRenderer->damageBox(assignedBoxGlobal()); }

Vector2D CSeaGlassBar::cursorRelativeToBar() { return g_pInputManager->getMouseCoordsInternal() - assignedBoxGlobal().pos(); }

eDecorationLayer CSeaGlassBar::getDecorationLayer() { return DECORATION_LAYER_UNDER; }

uint64_t CSeaGlassBar::getDecorationFlags() { return DECORATION_ALLOWS_MOUSE_INPUT | DECORATION_PART_OF_MAIN_WINDOW; }

CBox CSeaGlassBar::assignedBoxGlobal() {
  if (!validMapped(m_pWindow))
    return {};

  CBox box = m_bAssignedBox;
  box.translate(g_pDecorationPositioner->getEdgeDefinedPoint(DECORATION_EDGE_TOP, m_pWindow.lock()));

  const auto PWORKSPACE = m_pWindow->m_workspace;
  const auto WORKSPACEOFFSET = PWORKSPACE && !(m_pWindow->m_state & Desktop::View::WINDOW_STATE_PINNED) ? PWORKSPACE->m_renderOffset->value() : Vector2D();

  return box.translate(WORKSPACEOFFSET);
}

PHLWINDOW CSeaGlassBar::getOwner() { return m_pWindow.lock(); }

void CSeaGlassBar::updateRules() {
  const auto PWINDOW = m_pWindow.lock();
  if (!PWINDOW)
    return;
  auto prevHidden = m_hidden;
  auto prevForcedTitleColor = m_bForcedTitleColor;

  m_bForcedBarColor = std::nullopt;
  m_bForcedTitleColor = std::nullopt;
  m_hidden = false;

  if (PWINDOW->m_ruleApplicator->m_otherProps.props.contains(g_pSeaGlassState->nobarRuleIdx))
    m_hidden = truthy(PWINDOW->m_ruleApplicator->m_otherProps.props.at(g_pSeaGlassState->nobarRuleIdx)->effect);
  if (PWINDOW->m_ruleApplicator->m_otherProps.props.contains(g_pSeaGlassState->barColorRuleIdx))
    m_bForcedBarColor = CHyprColor(
        Config::ParserUtils::parseColor(PWINDOW->m_ruleApplicator->m_otherProps.props.at(g_pSeaGlassState->barColorRuleIdx)->effect).value_or(0));
  if (PWINDOW->m_ruleApplicator->m_otherProps.props.contains(g_pSeaGlassState->titleColorRuleIdx))
    m_bForcedTitleColor =
        CHyprColor(Config::ParserUtils::parseColor(PWINDOW->m_ruleApplicator->m_otherProps.props.at(g_pSeaGlassState->titleColorRuleIdx)->effect)
                       .value_or(0));

  if (prevHidden != m_hidden) {
    if (m_hidden)
      clearTopEdgeCursor();
    g_pDecorationPositioner->repositionDeco(this);
    if (const auto monitor = PWINDOW->m_monitor.lock())
      monitor->m_scheduledRecalc = true;
  }
  if (prevForcedTitleColor != m_bForcedTitleColor)
    m_bTitleColorChanged = true;
}

void CSeaGlassBar::damageOnButtonHover() {
  if (m_hidden || !g_pSeaGlassState->config.enabled->value() || !inputIsValid()) {
    if (m_iButtonHoverState != 0) {
      m_iButtonHoverState = 0;
      damageEntire();
    }
    return;
  }

  const int HIT = buttonAt(buttonLayout(), cursorRelativeToBar());
  const unsigned int hoverState = HIT >= 0 && HIT < 32 ? 1u << HIT : 0;

  if (hoverState != m_iButtonHoverState) {
    m_iButtonHoverState = hoverState;
    damageEntire();
  }
}
