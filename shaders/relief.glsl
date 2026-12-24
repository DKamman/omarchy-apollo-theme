// The surface of a piece of sea glass, shared by both shaders. All sizes are in
// pixels on a 1x screen.
#ifndef SG_SCALE
#define SG_SCALE 1.0     // the monitor's scale
#endif
#ifndef SG_UNEVEN
#define SG_UNEVEN 1.0    // how bumpy the surface is; 0 is flat glass
#endif
#ifndef SG_GRAIN
#define SG_GRAIN 1.0     // size of the bumps
#endif
#ifndef SG_POWDER
#define SG_POWDER 1.0    // how much of the sand-blasted powder shows
#endif

const vec2 SG_LIGHT = vec2(-0.451219, 0.892413); // the light direction Hyprland's own glass uses

float sgHash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

// Smooth noise: x is the height (0..1), yz its slope.
vec3 sgNoise(vec2 p) {
    vec2  i = floor(p), f = fract(p);
    vec2  u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec2  du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
    float a = sgHash(i), b = sgHash(i + vec2(1.0, 0.0)), c = sgHash(i + vec2(0.0, 1.0)), d = sgHash(i + vec2(1.0));
    float k = a - b - c + d;
    return vec3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y, du * (vec2(b - a, c - a) + k * u.yx));
}

// Long calm swells: years of tumbling take the sharp dents out. What is left of
// those is shallow; the roughness you see is powder, further down.
vec3 sgRelief(vec2 px) {
    vec2 p = px / SG_GRAIN;
    p += sgNoise(p / 90.0).yz * 7.0;
    vec3 swell = sgNoise(p / 120.0 + 7.3);
    vec3 dent  = sgNoise(mat2(0.8, -0.6, 0.6, 0.8) * p / 38.0 + 3.1);
    dent.yz    = dent.yz * mat2(0.8, -0.6, 0.6, 0.8);
    return vec3(clamp(0.5 + (swell.x * 0.7 + dent.x * 0.3 - 0.5) * SG_UNEVEN, 0.0, 1.0),
                (swell.yz * 0.55 + dent.yz * 0.16) * SG_UNEVEN);
}

// The skin: x is fine powder (-0.5..0.5), y a few bright specks where a grain
// faces the light, z small pits (dark on one side, lit on the other).
vec3 sgPowder(vec2 px) {
    float fine   = sgNoise(px / 0.9).x * 0.6 + sgNoise(px / 2.3 + 11.0).x * 0.4 - 0.5;
    vec2  cell   = floor(px / 5.0), at = fract(px / 5.0) - 0.5;
    vec2  seed   = vec2(sgHash(cell), sgHash(cell + 41.7));
    float speck  = step(0.86, sgHash(cell + 17.0)) * (1.0 - smoothstep(0.35, 1.1, length(at - (seed - 0.5) * 0.6) * 5.0)) * (0.3 + 0.7 * seed.x);
    cell         = floor(px / 58.0);
    seed         = vec2(sgHash(cell + 3.0), sgHash(cell + 77.0));
    at           = (fract(px / 58.0) - 0.5 - (seed - 0.5) * 0.7) * 58.0;
    float size   = 0.8 + 1.1 * seed.x;
    float pit    = step(0.55, sgHash(cell + 29.0)) * (1.0 - smoothstep(size * 0.5, size, length(at))) * dot(at / size, -SG_LIGHT);
    return vec3(fine, speck, pit) * SG_POWDER;
}

// Light that went in at the lit side gathers in the opposite half of the piece.
// q runs from -1 to 1 across it.
float sgInside(vec2 q, float height) {
    vec2 d = q + SG_LIGHT * 0.45;
    return exp(-dot(d, d) * 1.1) * (0.65 + 0.7 * height);
}

// Distance to the edge of a rounded box: negative inside. p is from its center.
float sgBox(vec2 p, vec2 half_, float radius, float power) {
    vec2  q = abs(p) - half_ + radius;
    vec2  c = max(q, vec2(0.0));
    float corner = c.x > 0.0 && c.y > 0.0 ? pow(pow(c.x, power) + pow(c.y, power), 1.0 / power) : max(c.x, c.y);
    return corner + min(max(q.x, q.y), 0.0) - radius;
}

// Which way is out. A wide smooth corner keeps creases out of the diagonal.
vec2 sgOutward(vec2 p, vec2 half_, float width) {
    width  = min(width, min(half_.x, half_.y)); // or a low pane gets a seam halfway up
    vec2 d = max(vec2(width) - (half_ - abs(p)), vec2(0.0));
    return sign(p) * d / max(length(d), 0.0001);
}
