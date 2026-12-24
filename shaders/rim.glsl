// The light caught in the rim. No line around the edge: the bumps bend light
// inward by different amounts, so the glow is wide in one place, thin in the
// next, and glints where a bump faces the light.
float sgRim(vec2 px, float depth, vec2 outward, float range) {
    vec3  relief = sgRelief(px);
    float reach  = range * mix(1.0, 0.35 + 1.5 * relief.x, min(SG_UNEVEN, 1.0));
    float fall   = pow(clamp(1.0 - depth / reach, 0.0, 1.0), 2.4);
    vec2  slope  = outward * 0.9 + relief.yz * 0.9;
    float lit    = dot(slope, SG_LIGHT);
    // The far side glows too: light that went in at the top comes out there.
    float light  = 0.42 + 0.75 * max(lit, 0.0) + 0.4 * max(-lit, 0.0);
    vec3  normal = normalize(vec3(outward * fall * 1.5 + relief.yz * 0.8, 1.0));
    float glint  = pow(max(dot(normal, normalize(vec3(SG_LIGHT * 0.9, 1.0))), 0.0), 26.0);
    float skin   = (1.0 - smoothstep(0.0, 1.6, depth)) * light * (0.5 + relief.x);
    return fall * light + glint * fall * 0.9 + skin * 0.9;
}
