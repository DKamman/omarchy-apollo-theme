// The worn, rounded edge. There is no line around it: the lit side carries a wide
// powdery haze, and the light comes out again on the far side, thinner and clear.
// The swells make both wide in one place and narrow in the next.
float sgRim(vec2 px, float depth, vec2 outward, float range) {
    vec3  relief = sgRelief(px), powder = sgPowder(px);
    float reach  = range * mix(1.0, 0.45 + 1.1 * relief.x, min(SG_UNEVEN, 1.0));
    float haze   = pow(clamp(1.0 - depth / reach, 0.0, 1.0), 1.7);
    float exits  = pow(clamp(1.0 - depth / (reach * 0.6), 0.0, 1.0), 2.2);
    float lit    = dot(outward + relief.yz * 0.7, SG_LIGHT);
    float dust   = max(1.0 + powder.x * 0.7 + powder.y * 1.3, 0.0);
    return haze * (0.16 + 0.8 * smoothstep(-0.3, 1.0, lit)) * dust + exits * 1.1 * max(-lit, 0.0);
}

// A whole pane, for the cards of the shell: rim, light from inside and powder.
// Drawn over the card's background and under its text. Premultiplied.
vec4 sgCard(vec2 px, vec2 p, vec2 half_, float depth, vec2 outward, float range, float glow) {
    vec3  relief = sgRelief(px), powder = sgPowder(px);
    float white  = sgRim(px, depth, outward, range) * glow;
    white += sgInside(p / half_, relief.x) * glow * 0.24;
    white += max(powder.x, 0.0) * 0.05 + powder.y * 0.11 + max(powder.z, 0.0) * 0.22;
    float dark = max(-powder.x, 0.0) * 0.05 + max(-powder.z, 0.0) * 0.3;
    white = clamp(white, 0.0, 1.0);
    return vec4(vec3(white), white + dark * (1.0 - white));
}
