#include "BarPassElement.hpp"
#include "barDeco.hpp"
#include <hyprland/src/render/Context.hpp>

std::vector<UP<IPassElement>> CSeaGlassBarElement::draw(Render::CRenderContext &ctx) {
  const auto deco = data.deco.lock();
  const auto monitor = ctx.m_data.pMonitor.lock();
  if (deco && monitor)
    deco->renderPass(ctx, monitor, *data.pane);
  return {};
}

bool CSeaGlassBarElement::needsLiveBlur(Render::CRenderContext &) { return data.pane->blur; }

bool CSeaGlassBarElement::needsPrecomputeBlur(Render::CRenderContext &) { return false; }

std::optional<CBox> CSeaGlassBarElement::boundingBox(Render::CRenderContext &ctx) {
  // A little more than it draws, or it is skipped next to a neighbour that covers it.
  return (data.pane->appBlur ? data.pane->box : data.pane->bar).copy().scale(1.0 / ctx.m_data.pMonitor->m_scale).expand(2);
}
