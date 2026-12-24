#version 440
// A whole pane of the glass as a Qt effect: what is behind it, bent and dimmed like
// acrylicfinish.frag does, then the light and shadow of card.frag. For the lock
// screen, where Hyprland does not blur anything. source is an already blurred
// picture of the screen. shaders/build turns this into shell/lock/pane.frag.qsb.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    float density; // screen pixels per unit
    vec2  size;    // of the pane
    vec2  screen;  // of what source shows
    vec2  origin;  // where the pane lies on it
    float radius;
    float light;
    float reach;
    float topGlow;
    float uneven;
    float dents;
    float grain;
    float bend;
    float pad;     // room around the pane for the shadow
    float shadow;
    vec4  tint;    // the pane's own color, premultiplied
};
layout(binding = 1) uniform sampler2D source;
#define SG_SCALE  density
#define SG_UNEVEN uneven
#define SG_GRAIN  dents
#define SG_POWDER grain
#define SG_REACH  reach
//@relief
//@light

void main() {
    vec2  half_ = size * density * 0.5;
    vec2  p     = (qt_TexCoord0 * 2.0 - 1.0) * (half_ + pad * density) * vec2(1.0, -1.0);
    float box   = sgBox(p, half_, radius * density, 2.0);
    float cover = clamp(0.5 - box, 0.0, 1.0);
    vec2  px    = (p + half_) / density;
    vec3  relief = sgRelief(px);

    // From here y counts down, as on the screen.
    vec2  shift = relief.yz * vec2(30.0, -30.0);
    float bulb  = 26.0 * density;
    float edge  = 1.0 - smoothstep(0.0, bulb * (0.55 + 0.9 * relief.x), -box);
    shift -= sgOutward(p, half_, bulb) * vec2(1.0, -1.0) * edge * edge * bend * (0.4 + 1.2 * relief.x);
    vec2  at    = origin + size * 0.5 + p * vec2(1.0, -1.0) / density + shift;
    vec3  color = texture(source, clamp(at / screen, vec2(0.0), vec2(1.0))).rgb;

    color *= 1.0 + dot(relief.yz, SG_LIGHT) * 0.05;
    float grey = dot(color, vec3(0.2126, 0.7152, 0.0722));
    color  = clamp(mix(vec3(grey), color, 1.5), 0.0, 1.0);
    color *= mix(1.0, 0.66, smoothstep(0.3, 1.0, grey)) * 0.85;

    color  = tint.rgb + color * (1.0 - tint.a);
    vec4 lit = sgCard(px, p, half_, light, topGlow);
    fragColor = vec4(lit.rgb + color * (1.0 - lit.a), 1.0) * cover;
    float away = sgBox(p + vec2(0.0, 8.0 * density), half_, radius * density, 2.0) / (36.0 * density);
    fragColor.a += pow(clamp(1.0 - away, 0.0, 1.0), 3.0) * shadow * (1.0 - cover);
    fragColor  *= qt_Opacity;
}
