#pragma once
// Bar and app as one pane of glass.
//
// Hyprland blurs behind an app's own surface, so on its own the glass would stop
// where the app does, with a second rim there. Here one pane is drawn under bar and
// app together. The app is then drawn over it without a blur of its own, and with
// its top corners square, where it meets the bar.

#include <hyprland/src/render/decorations/IHyprWindowDecoration.hpp>
#include <hyprland/src/render/WindowRenderPresentation.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>
#include <hyprland/src/render/OpenGL.hpp>

class CSeaGlassBar;

// One window in one frame on one monitor. Boxes are in screen pixels.
struct SGlassPane {
  SGlassPane(PHLWINDOW window, PHLMONITOR monitor, const Render::SWindowRenderPresentation &presentation, double barHeight, float alpha);

  // The glass, and over it the bar's own color.
  void draw(Render::CRenderContext &ctx, const CHyprColor &color) const;

  PHLWINDOWREF window;
  Render::SWindowRenderPresentation presentation;
  CBox app, bar, box; // box is app and bar together
  float alpha = 1.F;
  int round = 0;
  float roundingPower = 2.F;
  // The bar may show the glass, and so does the app, unless it is solid.
  bool blur = false, appBlur = false;
};

// Sits over the app and draws nothing: at that moment the app's surfaces are in
// line to be drawn, and can still be changed.
class CSeaGlassPane : public IHyprWindowDecoration {
public:
  CSeaGlassPane(PHLWINDOW window, WP<CSeaGlassBar> bar) : IHyprWindowDecoration(window), m_pWindow(window), m_bar(bar) {}

  virtual SDecorationPositioningInfo getPositioningInfo() { return {.policy = DECORATION_POSITION_ABSOLUTE}; }
  virtual void onPositioningReply(const SDecorationPositioningReply &) {}
  virtual void draw(Render::CRenderContext &ctx, PHLMONITOR, float const &a, const Render::SWindowRenderPresentation &);
  virtual eDecorationType getDecorationType() { return DECORATION_CUSTOM; }
  virtual void updateWindow(PHLWINDOW) {}
  virtual void damageEntire() {}
  virtual eDecorationLayer getDecorationLayer() { return DECORATION_LAYER_OVER; }
  virtual uint64_t getDecorationFlags() { return DECORATION_NON_SOLID; }
  virtual std::string getDisplayName() { return "SeaGlassPane"; }

private:
  PHLWINDOWREF m_pWindow;
  WP<CSeaGlassBar> m_bar;
};
