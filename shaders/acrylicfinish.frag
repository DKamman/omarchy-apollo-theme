#version 300 es
#define ALLOW_INCLUDES
#extension GL_ARB_shading_language_include : enable
// Sea Glass, the frosted body. Takes the place of Hyprland's "acrylic" blur,
// because that one is told the shape of the window it is drawn for. What is
// behind the glass is already blurred here; this bends it through the relief.
precision highp float;

in vec2           v_texcoord;
uniform sampler2D tex;

uniform int   acrylicEnabled; // 0 for the shell's panels: Hyprland does not know their shape
uniform vec4  acrylicExtent;
uniform float acrylicRadius;
uniform float acrylicRoundingPower;
uniform float acrylicRefraction;
uniform float acrylicBulb;
uniform float noise;
uniform float brightness;

#include "defines.h"
#if USE_CM
uniform int sourceTF;
uniform int targetTF;
#include "CM.glsl"
#endif
#include "blurFinish.glsl"

//@relief

layout(location = 0) out vec4 fragColor;

void main() {
    vec2  px     = gl_FragCoord.xy / SG_SCALE;
    vec3  relief = sgRelief(px);
    vec2  bend   = relief.yz * 30.0;
    float edge   = 0.0, inside = 0.0;

    if (acrylicEnabled != 0) {
        vec2  halfSize = acrylicExtent.zw * 0.5;
        vec2  p        = gl_FragCoord.xy - acrylicExtent.xy - halfSize;
        float bulb     = max(acrylicBulb, 1.0);
        float depth    = -sgBox(p, halfSize, acrylicRadius, max(acrylicRoundingPower, 1.0));
        relief         = sgRelief((p + halfSize) / SG_SCALE);
        bend           = relief.yz * 30.0;
        edge           = 1.0 - smoothstep(0.0, bulb * (0.55 + 0.9 * relief.x), depth);
        inside         = sgInside(p / halfSize, relief.x);
        px             = (p + halfSize) / SG_SCALE;
        // Glass is rounded off at its rim, and shows what lies further inward there.
        bend -= sgOutward(p, halfSize, bulb) * edge * edge * acrylicRefraction / SG_SCALE * (0.4 + 1.2 * relief.x);
    }

    vec2 stepX = dFdx(v_texcoord) * SG_SCALE, stepY = dFdy(v_texcoord) * SG_SCALE;
    // Sand-blasted skin: every point scatters a little, more in the rough patches.
    float turn = sgHash(gl_FragCoord.xy) * 6.2832, spread = mix(1.5, 7.0, smoothstep(0.35, 0.65, relief.x)) * min(SG_UNEVEN, 1.0);
    vec4  color = vec4(0.0);
    for (int i = 0; i < 4; ++i) {
        vec2 at = bend + vec2(cos(turn), sin(turn)) * spread;
        color += texture(tex, clamp(v_texcoord + at.x * stepX + at.y * stepY, vec2(0.0), vec2(1.0))) * 0.25;
        turn += 1.5708;
    }

    // Slopes that face the light pass more of it on.
    // Less on what is already bright, or its color would clip.
    float room = 1.0 - max(color.r, max(color.g, color.b));
    color.rgb *= 1.0 + dot(relief.yz, SG_LIGHT) * 0.07 + (edge * 0.3 + inside * 1.1) * clamp(room, 0.0, 1.0);
    // The powder of a window. A card draws its own, on top of its background.
    if (acrylicEnabled != 0) {
        vec3 powder = sgPowder(px);
        color.rgb += (powder.x * 0.07 + powder.y * 0.30 + powder.z * 0.4 + inside * 0.10 * room) * color.a;
    }

    fragColor = blurFinish(color, v_texcoord, noise, brightness
#if USE_CM
                           ,
                           sourceTF, targetTF, convertMatrix, srcTFRange, dstTFRange
#endif
    );
}
