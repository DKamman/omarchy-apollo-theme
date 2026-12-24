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
//@light
#ifndef SG_BEND
#define SG_BEND 18.0         // how far the rim bends what is behind it
#endif
#ifndef SG_UP
#define SG_UP 1.0            // -1 where gl_FragCoord counts down from the top
#endif
#ifndef SG_DEPTH
#define SG_DEPTH 1.5        // saturation of the background
#endif
#ifndef SG_WINDOW_LIGHT
#define SG_WINDOW_LIGHT 0.53 // strength of the light on the terminal
#endif
#ifndef SG_WINDOW_TOP
#define SG_WINDOW_TOP 0.42   // strength of the glow along its top
#endif

layout(location = 0) out vec4 fragColor;

void main() {
    vec2  px     = gl_FragCoord.xy / SG_SCALE;
    vec3  relief = sgRelief(px);
    vec2  bend   = relief.yz * 30.0;
    float edge   = 0.0, light = 0.0;

    if (acrylicEnabled != 0) {
        vec2  halfSize = acrylicExtent.zw * 0.5;
        vec2  p        = gl_FragCoord.xy - acrylicExtent.xy - halfSize;
        float bulb     = 26.0 * SG_SCALE;
        float depth    = -sgBox(p, halfSize, acrylicRadius, max(acrylicRoundingPower, 1.0));
        relief         = sgRelief((p + halfSize) / SG_SCALE);
        bend           = relief.yz * 30.0;
        edge           = 1.0 - smoothstep(0.0, bulb * (0.55 + 0.9 * relief.x), depth);
        // The light wants y up.
        light          = sgLit(p * vec2(1.0, SG_UP), halfSize, relief, SG_WINDOW_LIGHT, SG_WINDOW_TOP);
        px             = (p + halfSize) / SG_SCALE;
        // Glass is rounded off at its rim, and shows what lies further inward there.
        bend -= sgOutward(p, halfSize, bulb) * edge * edge * SG_BEND * (0.4 + 1.2 * relief.x);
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
    color.rgb *= 1.0 + dot(relief.yz, SG_LIGHT) * 0.05;
    // Thick glass keeps the color of what is behind it, instead of going milky.
    float grey = dot(color.rgb, vec3(0.2126, 0.7152, 0.0722));
    color.rgb  = clamp(mix(vec3(grey), color.rgb, SG_DEPTH), 0.0, 1.0);
    // A white page behind the glass is held back, so text stays readable while
    // the glass can be clear enough to show darker colors in full.
    color.rgb *= mix(1.0, 0.66, smoothstep(0.3, 1.0, grey));
    // The light on a window. It sits under the app's own background, so it is
    // stronger here than on a card, which draws its own over its background.
    color.rgb += (SG_WHITE * light + sgGrain(px) * 0.05) * color.a;

    fragColor = blurFinish(color, v_texcoord, noise, brightness
#if USE_CM
                           ,
                           sourceTF, targetTF, convertMatrix, srcTFRange, dstTFRange
#endif
    );
}
