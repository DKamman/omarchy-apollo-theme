// A pane as a slab of sea glass with a real thickness. Needs relief.glsl and
// light.glsl. Lengths are in pixels on a 1x screen unless a name says otherwise;
// p is from the center of the pane, in screen pixels, y up.
#ifndef SG_INDEX
#define SG_INDEX 1.52    // refractive index of bottle glass
#endif
#ifndef SG_FOCUS
#define SG_FOCUS 1.0     // how strongly the light gathers in the far corner
#endif
#ifndef SG_ABSORB
#define SG_ABSORB 1.0    // how much the glass takes away per unit of thickness
#endif
#ifndef SG_LENS
#define SG_LENS 1.0      // how far the glass shifts what is behind it
#endif

struct Slab {
    float height;  // thickness of the glass here
    float rim;     // 1 at the edge, 0 where the top is flat
    vec2  out_;    // which way is out, y up
    vec2  shift;   // where the ray from the eye lands behind the glass, y up
    float path;    // how far that ray travels through the glass
    float mirror;  // Fresnel: the part that bounces off instead of going in
};

// thick is the thickness in the middle.
Slab sgSlab(vec2 p, vec2 half_, vec3 relief, float thick) {
    Slab  s;
    float least = min(half_.x, half_.y) / SG_SCALE;
    thick       = min(thick, least * 0.45);                      // a dock is no brick
    float width = min(thick * 1.9 + 3.0, least * 0.9);           // tumbling rounds thick glass off further
    // 0 where the top turns flat, 1 at the edge. The two sides flow into each other in
    // a corner, or a crease would run out of it.
    vec2  q     = max(abs(p) - half_ + width * SG_SCALE, vec2(0.0)) / (width * SG_SCALE);
    float bow   = mix(2.2, 14.0, max(q.x, q.y));                 // follows the corner outside, round inside
    float u     = min(pow(pow(q.x, bow) + pow(q.y, bow), 1.0 / bow), 1.0), u2 = u * u;
    vec2  q3    = q * q * q;
    // Convex, like a pebble: steep at the edge and without a seam where it turns flat.
    float dome  = sqrt(max(1.0 - u2 * u, 0.0));
    float slope = 1.5 * u2 / max(dome, 0.12) * thick / width;
    s.height    = thick * dome * (0.92 + 0.16 * relief.x);
    s.rim       = u;
    s.out_      = sign(p) * q3 / max(length(q3), 0.0001);
    // The swells tilt the skin a little too, more so on a thick piece.
    vec3  n     = normalize(vec3(s.out_ * slope - relief.yz * (0.10 + thick * 0.004), 1.0));

    // Snell: the eye looks straight down, the ray bends towards the normal.
    vec3  ray   = refract(vec3(0.0, 0.0, -1.0), n, 1.0 / SG_INDEX);
    float gap   = 4.0 + thick * 0.7;                             // room between glass and background
    s.shift     = ray.xy / -ray.z * (s.height + gap) * SG_LENS;
    s.path      = s.height / -ray.z;
    // Fresnel, with Schlick's approximation: 4% head-on, all of it at a graze.
    float f0    = (SG_INDEX - 1.0) / (SG_INDEX + 1.0);
    f0         *= f0;
    s.mirror    = f0 + (1.0 - f0) * pow(1.0 - n.z, 5.0);
    return s;
}

// The light from the top right goes in, bends down into the glass and gathers
// where the rounded edge on the far side turns it towards the eye. 0..1, only
// inside the rim around the bottom left corner, never along the whole edge.
float sgFocus(Slab s, vec2 p, vec2 half_, vec3 relief, float thick) {
    vec2  size  = half_ * 2.0;
    vec2  far   = mix(vec2(min(size.x, size.y)), size, 0.5) * 0.75;
    vec2  d     = (p + half_) / far + relief.yz * 0.12;
    float near_ = exp(-dot(d, d) * 2.6);
    float away  = smoothstep(0.1, 1.0, dot(s.out_, -SG_LIGHT));
    // Brightest just inside the edge: the outermost bit already sends it sideways.
    float band  = smoothstep(1.0, 0.8, s.rim) * smoothstep(0.05, 0.85, s.rim);
    return near_ * away * band * (0.65 + 0.7 * relief.x) * smoothstep(1.0, 30.0, thick) * SG_FOCUS;
}

// The rounding on the sides the light does not come out of: what is behind it is
// bent away from the eye, so it is darker there. That is what reads as thickness.
float sgShade(Slab s, float focus, float light) {
    return s.rim * s.rim * smoothstep(0.0, 34.0, s.height + s.rim * 14.0) * (1.0 - clamp(focus * 1.6 + light * 0.8, 0.0, 1.0));
}

// What a card of the shell gets in Qt, over its background and under its text.
// Qt cannot see what is behind the card, so this is light and shade only.
vec4 sgCard2(vec2 px, vec2 p, vec2 half_, float strength, float thick) {
    vec3  relief = sgRelief(px);
    Slab  s      = sgSlab(p, half_, relief, thick);
    float light  = sgLight(p, half_, relief);
    float focus  = sgFocus(s, p, half_, relief, thick);
    float grain  = sgGrain(px) * 0.03;
    float shade  = clamp(sgShade(s, focus, light) * 0.42 + max(-grain, 0.0), 0.0, 1.0);
    float lit    = clamp(light * strength + focus * strength * 0.75 + max(grain, 0.0), 0.0, 1.0);
    return vec4(SG_WHITE * lit, lit + shade * (1.0 - lit));
}
