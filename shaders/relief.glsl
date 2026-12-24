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

// Slow swells from wear, dents on top of those, and a sandy grain.
vec3 sgRelief(vec2 px) {
    vec2 p = px / SG_GRAIN;
    p += (sgNoise(p / 46.0).yz) * 5.0;
    vec3 swell = sgNoise(p / 58.0 + 7.3);
    vec3 dent  = sgNoise(mat2(0.8, -0.6, 0.6, 0.8) * p / 17.0 + 3.1);
    vec3 grain = sgNoise(mat2(0.6, 0.8, -0.8, 0.6) * p / 4.5);
    dent.yz    = dent.yz * mat2(0.8, -0.6, 0.6, 0.8);
    grain.yz   = grain.yz * mat2(0.6, 0.8, -0.8, 0.6);
    return vec3(clamp(0.5 + (swell.x * 0.55 + dent.x * 0.35 + grain.x * 0.1 - 0.5) * SG_UNEVEN, 0.0, 1.0),
                (swell.yz * 0.5 + dent.yz * 0.26 + grain.yz * 0.07) * SG_UNEVEN);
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
    vec2 d = max(vec2(width) - (half_ - abs(p)), vec2(0.0));
    return sign(p) * d / max(length(d), 0.0001);
}
