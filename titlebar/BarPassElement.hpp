#pragma once
#include <hyprland/src/helpers/memory/Memory.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>
#include "glass.hpp"

class CSeaGlassBar;

class CSeaGlassBarElement : public IPassElement {
public:
  struct SBarData {
    WP<CSeaGlassBar> deco;
    SP<SGlassPane> pane;
  };

  CSeaGlassBarElement(const SBarData &data_) : data(data_) {}
  virtual ~CSeaGlassBarElement() = default;

  virtual std::vector<UP<IPassElement>> draw(Render::CRenderContext &ctx) override;
  virtual bool needsLiveBlur(Render::CRenderContext &) override;
  virtual bool needsPrecomputeBlur(Render::CRenderContext &) override;
  virtual std::optional<CBox> boundingBox(Render::CRenderContext &ctx) override;
  virtual const char *passName() override { return "CSeaGlassBarElement"; }
  virtual ePassElementType type() override { return EK_CUSTOM; }

private:
  SBarData data;
};
