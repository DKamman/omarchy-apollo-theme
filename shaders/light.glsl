// The one light on the glass. It falls in at the top right corner and dies out
// across the pane; the swells bend it, so it has no even edge.
#ifndef SG_REACH
#define SG_REACH 1.0     // how far it gets
#endif

const vec3 SG_WHITE = vec3(1.0, 0.957, 0.886); // off-white, like daylight

// 0..1. p is from the center of the pane, y up, in the same unit as half_.
float sgLight(vec2 p, vec2 half_, vec3 relief) {
    vec2  size = half_ * 2.0;
    // Between a round pool and the shape of the pane: a dock is wide and low.
    vec2  far  = mix(vec2(min(size.x, size.y)), size, 0.62) * 0.92 * SG_REACH;
    vec2  d    = (half_ - p) / far + relief.yz * 0.10;
    float fall = exp(-dot(d, d) * 2.2);
    return fall * mix(1.0, 0.72 + 0.56 * relief.x, min(SG_UNEVEN, 1.0));
}

// 0..1. The rounded top edge: a wide faint glow from the top left corner, the
// counterpart of the light. It sinks in deepest at the corner and thins out along
// the top, so it never reads as a line around the edge.
float sgTop(vec2 p, vec2 half_, vec3 relief) {
    float along = (p.x + half_.x) / (half_.x * 2.0);
    float reach = min(half_.y * 1.1, 78.0 * SG_SCALE) * mix(1.0, 0.65, smoothstep(0.0, 0.8, along));
    reach      *= mix(1.0, 0.8 + 0.4 * relief.x, min(SG_UNEVEN, 1.0));
    float fall  = clamp(1.0 - (half_.y - p.y) / reach, 0.0, 1.0);
    return fall * fall * (0.55 + 0.45 * fall) * exp(-along * along * 3.2);
}

// Both together. Where the light already falls the glow adds nothing, or the
// corner would light up twice.
float sgLit(vec2 p, vec2 half_, vec3 relief, float strength, float top) {
    float light = sgLight(p, half_, relief);
    return clamp(light * strength + sgTop(p, half_, relief) * (1.0 - light) * top, 0.0, 1.0);
}

// What a card of the shell gets, over its background and under its text: the
// light, and some depth in the opposite corner. Premultiplied.
vec4 sgCard(vec2 px, vec2 p, vec2 half_, float strength, float top) {
    float light = sgLit(p, half_, sgRelief(px), strength, top);
    float grain = sgGrain(px) * 0.03;
    vec2  q     = (half_ - p) / (half_ * 2.0);
    float shade = 0.10 * smoothstep(0.7, 1.4, length(q)) + max(-grain, 0.0);
    vec3  color = SG_WHITE * light + max(grain, 0.0);
    return vec4(color, light + max(grain, 0.0) + shade * (1.0 - light));
}
