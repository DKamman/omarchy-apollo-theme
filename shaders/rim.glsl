// The worn, rounded edge: no line, only a wide veil of light that is a little
// stronger on the lit side and again where the light comes out. The swells make
// it wider in one place than in the next. depth counts from the side and from the
// top or bottom; taking both keeps a wide veil from creasing along the diagonals.
float sgRim(vec2 px, vec2 depth, vec2 outward, float range) {
    vec3  relief = sgRelief(px);
    vec2  powder = sgPowder(px);
    float reach  = range * mix(1.0, 0.7 + 0.6 * relief.x, min(SG_UNEVEN, 1.0));
    float near   = min(length(max(1.0 - depth / reach, vec2(0.0))), 1.0);
    float veil   = near * near * (0.6 + 0.4 * near);
    float lit    = dot(outward + relief.yz * 0.4, SG_LIGHT);
    float light  = 0.2 + 0.26 * smoothstep(-0.4, 1.0, lit) + 0.2 * smoothstep(0.0, 1.0, -lit);
    return veil * light * max(1.0 + powder.x * 0.25 + powder.y * 0.8, 0.0);
}

// A whole pane, for the cards of the shell: rim, light from inside and powder.
// Drawn over the card's background and under its text. Premultiplied.
vec4 sgCard(vec2 px, vec2 p, vec2 half_, vec2 outward, float range, float glow) {
    vec3  relief = sgRelief(px);
    vec2  powder = sgPowder(px);
    float white  = sgRim(px, (half_ - abs(p)) / SG_SCALE, outward, range) * glow;
    white += sgInside(p / half_, relief.x) * glow * 0.14;
    white += max(powder.x, 0.0) * 0.045 + powder.y * 0.12;
    float dark = max(-powder.x, 0.0) * 0.045;
    white = clamp(white, 0.0, 1.0);
    return vec4(vec3(white), white + dark * (1.0 - white));
}
