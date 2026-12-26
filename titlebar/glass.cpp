// Nothing in Hyprland's API reaches a frame's list of things to draw, so it is
// read through the same door that barDeco.hpp opens for the input manager.
#include <sstream>
#include <any>
#define private public
#include <hyprland/src/render/pass/Pass.hpp>
#undef private

#include "glass.hpp"
#include "barDeco.hpp"
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/pass/RectPassElement.hpp>
#include <hyprland/src/render/pass/SurfacePassElement.hpp>
#include <hyprutils/utils/ScopeGuard.hpp>

using namespace Render::GL;

SGlassPane::SGlassPane(PHLWINDOW window_, PHLMONITOR monitor, const Render::SWindowRenderPresentation &presentation_, double barHeight, float alpha_)
    : window(window_), presentation(presentation_), alpha(alpha_) {
  const double SCALE = monitor->m_scale;
  // The same place and rounding off as Hyprland gives the app's surface, or a line
  // shows where the two meet.
  const auto POS = window_->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT) + presentation_.workspaceOffset + presentation_.floatingOffset - monitor->m_position;
  app = CBox{POS, window_->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT)}.scale(SCALE).round();
  bar = {app.x, std::round((POS.y - barHeight) * SCALE), app.w, 0};
  bar.h = app.y - bar.y;
  box = {app.x, bar.y, app.w, bar.h + app.h};
  // Hyprland draws surfaces a pixel less round than the border around them. Never 0,
  // because that is how our shader tells the shell's panels from a window.
  round = std::max(1, static_cast<int>(window_->presentation().rounding() * SCALE) - 1);
  roundingPower = window_->presentation().roundingPower();
}

void SGlassPane::draw(Render::CRenderContext &ctx, const CHyprColor &color) const {
  const auto DAMAGE = ctx.m_data.damage;
  Hyprutils::Utils::CScopeGuard restore([&] { ctx.m_data.damage = DAMAGE; });
  // Both draw the whole pane, so the corners and the lens belong to all of it; what
  // is not wanted is left out by drawing in a part of the screen only.
  const auto within = [&](CBox part) {
    ctx.m_data.renderModif.applyToBox(part);
    ctx.m_data.damage = DAMAGE.copy().intersect(part);
    return !ctx.m_data.damage.empty();
  };

  if (blur && within(appBlur ? box : bar))
    g_pHyprOpenGL->renderRect(ctx, box, CHyprColor(0, 0, 0, 0),
                              {.round = round, .roundingPower = roundingPower, .blur = true, .blurA = presentation.fadeAlpha, .blurOwner = window, .workspacePresentation = presentation});
  if (within(bar))
    g_pHyprOpenGL->renderRect(ctx, box, color, {.round = round, .roundingPower = roundingPower});
}

// One of the app's surfaces. The strip along the bottom is drawn with the window's
// round corners and the rest without.
class CSeaGlassSurface : public IPassElement {
public:
  // element is a surface.
  CSeaGlassSurface(UP<IPassElement> element, SP<SGlassPane> pane)
      : m_element(std::move(element)), m_surface(static_cast<CSurfacePassElement *>(m_element.get())), m_pane(pane) {}

  std::vector<UP<IPassElement>> draw(Render::CRenderContext &ctx) override {
    auto &data = m_surface->m_data;
    const auto DAMAGE = ctx.m_data.damage;
    const bool BLOCKED = ctx.m_blockSurfaceFeedback;
    const auto part = [&](double top, double height, bool square) {
      CBox box = {m_pane->box.x - 1, top, m_pane->box.w + 2, height};
      ctx.m_data.renderModif.applyToBox(box);
      ctx.m_data.damage = DAMAGE.copy().intersect(box);
      if (ctx.m_data.damage.empty())
        return;
      data.dontRound = square;
      g_pHyprRenderer->draw(ctx, WP<IPassElement>(m_element), ctx.m_data.damage);
      // An app is told once per frame that it was shown.
      ctx.m_blockSurfaceFeedback = true;
    };

    const double BOTTOM = m_pane->box.y + m_pane->box.h, STRIP = m_pane->round + 2;
    part(m_pane->app.y, BOTTOM - STRIP - m_pane->app.y, true);
    part(BOTTOM - STRIP, STRIP + 1, false);
    ctx.m_data.damage = DAMAGE;
    ctx.m_blockSurfaceFeedback = BLOCKED;
    return {};
  }

  bool needsLiveBlur(Render::CRenderContext &) override { return false; }
  bool needsPrecomputeBlur(Render::CRenderContext &) override { return false; }
  std::optional<CBox> boundingBox(Render::CRenderContext &ctx) override { return m_surface->boundingBox(ctx); }
  CRegion opaqueRegion(Render::CRenderContext &ctx) override { return m_surface->opaqueRegion(ctx); }
  void discard(Render::CRenderContext &ctx) override { m_surface->discard(ctx); }
  const char *passName() override { return "CSeaGlassSurface"; }
  ePassElementType type() override { return EK_CUSTOM; }

private:
  UP<IPassElement> m_element;
  CSurfacePassElement *m_surface;
  SP<SGlassPane> m_pane;
};

void CSeaGlassPane::draw(Render::CRenderContext &ctx, PHLMONITOR, float const &, const Render::SWindowRenderPresentation &) {
  const auto PANE = m_bar ? m_bar->m_pane : nullptr;
  const auto WINDOW = m_pWindow.lock();
  if (!PANE || !WINDOW)
    return;

  auto &elements = (ctx.m_currentPass ? ctx.m_currentPass : &ctx.m_pass)->m_passElements;
  for (auto it = elements.rbegin(); it != elements.rend(); ++it) {
    auto &element = it->element;
    if (element->type() == EK_BACKDROP_SCOPE)
      break; // where this window began

    if (element->type() == EK_RECT) {
      // Hyprland's glass for an app that does not fill its window.
      auto &data = static_cast<CRectPassElement *>(element.get())->m_data;
      if (data.blur && data.blurOwner == WINDOW) {
        data.blur = false;
        PANE->appBlur = PANE->blur;
      }
    } else if (element->type() == EK_SURFACE) {
      auto *surface = static_cast<CSurfacePassElement *>(element.get());
      if (surface->m_data.pWindow != WINDOW || surface->m_data.popup)
        continue;
      if (surface->m_data.surfaceCounter == 0 && (surface->needsLiveBlur(ctx) || surface->needsPrecomputeBlur(ctx)))
        PANE->appBlur = PANE->blur;
      surface->m_data.blur = false;
      element = makeUnique<CSeaGlassSurface>(std::move(element), PANE);
    }
  }
}
