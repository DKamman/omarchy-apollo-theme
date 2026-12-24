#version 440
// The light on a card of the shell, as a Qt effect. shaders/build turns this into
// shell/card.frag.qsb; the values come from [glass] in the theme's shell.toml.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    float density; // screen pixels per unit
    vec2  size;
    float radius;
    float light;
    float reach;
    float topGlow;
    float uneven;
    float dents;
    float grain;
};
#define SG_SCALE  density
#define SG_UNEVEN uneven
#define SG_GRAIN  dents
#define SG_POWDER grain
#define SG_REACH  reach
//@relief
//@light

void main() {
    vec2  half_ = size * density * 0.5;
    vec2  p     = (qt_TexCoord0 * 2.0 - 1.0) * half_ * vec2(1.0, -1.0);
    float cover = clamp(0.5 - sgBox(p, half_, radius * density, 2.0), 0.0, 1.0);
    fragColor   = sgCard((p + half_) / density, p, half_, light, topGlow) * cover * qt_Opacity;
}
