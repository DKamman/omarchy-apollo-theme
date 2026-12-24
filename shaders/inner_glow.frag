#version 300 es
#define ALLOW_INCLUDES
#extension GL_ARB_shading_language_include : enable
// Sea Glass, the rim of a window. Takes the place of Hyprland's inner glow and
// keeps its settings: decoration.glow color and range.
#include "defines.h"
precision highp float;

in vec4 v_color;
in vec2 v_texcoord;

uniform vec4  colorSRGB;
uniform vec2  fullSize;
uniform float radius;
uniform float roundingPower;
uniform float range;
uniform vec4  gradient[10];
uniform vec4  gradient2[10];
uniform int   gradientLength;
uniform int   gradient2Length;
uniform float angle;
uniform float angle2;
uniform float gradientLerp;
uniform float alpha;

#include "cm_helpers.glsl"
#include "gradient.glsl"

//@relief
//@rim

layout(location = 0) out vec4 fragColor;
#if USE_MIRROR
layout(location = 1) out vec4 mirrorColor;
#endif

void main() {
    vec4 color = v_color;
    if (gradientLength > 0 || gradient2Length > 0)
        color = getColorForCoord(v_texcoord, gradientLength, gradient, angle, gradient2Length, gradient2, angle2, gradientLerp);

    vec2  halfSize = fullSize * 0.5, p = (fullSize * v_texcoord - halfSize) * vec2(1.0, -1.0); // y up, like SG_LIGHT
    float depth    = -sgBox(p, halfSize, radius, max(roundingPower, 1.0));
    if (depth <= 0.0)
        discard;

    float rim = sgRim((p + halfSize) / SG_SCALE, (halfSize - abs(p)) / SG_SCALE, sgOutward(p, halfSize, range * 1.5), range / SG_SCALE);
    float a   = clamp(color.a * alpha * rim, 0.0, 1.0);
    fragColor = vec4(color.rgb * a, a);
#if USE_MIRROR
    mirrorColor = vec4(colorSRGB.rgb * a, a);
#endif
}
