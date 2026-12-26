#version 140

// The last step of the blur and the glass colour: the blurred backdrop is
// pulled into a luminance range, loses or gains saturation and is mixed
// with the tint. The same steps on the CPU: glasscolor.h.

uniform sampler2D texUnit;
uniform float offset;
uniform vec2 halfpixel;

uniform vec3 tint;
uniform float tintStrength;
uniform vec2 lumRange;
uniform float saturation;

// rounded corners of the window: box = centre and half size, in the
// coordinates of the vertices; rounded = 0 leaves the corners alone
uniform vec4 box;
uniform vec4 cornerRadius;
uniform float rounded;
uniform float opacity;

in vec2 uv;
in vec2 vertex;

out vec4 fragColor;

float roundedBox(vec2 point, vec2 center, vec2 halfSize, vec4 radius)
{
    // radius: top left, top right, bottom right, bottom left
    vec2 p = point - center;
    float r = p.x > 0.0 ? (p.y > 0.0 ? radius.z : radius.y) : (p.y > 0.0 ? radius.w : radius.x);
    vec2 q = abs(p) - halfSize + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

vec3 glass(vec3 c)
{
    float y = dot(c, vec3(0.2126, 0.7152, 0.0722));
    float range = lumRange.y - lumRange.x;
    c = vec3(lumRange.x + y * range) + (c - vec3(y)) * saturation * range;
    c = clamp(c, 0.0, 1.0);
    return mix(c, tint, tintStrength);
}

void main(void)
{
    vec4 sum = texture(texUnit, uv + vec2(-halfpixel.x * 2.0, 0.0) * offset);
    sum += texture(texUnit, uv + vec2(-halfpixel.x, halfpixel.y) * offset) * 2.0;
    sum += texture(texUnit, uv + vec2(0.0, halfpixel.y * 2.0) * offset);
    sum += texture(texUnit, uv + vec2(halfpixel.x, halfpixel.y) * offset) * 2.0;
    sum += texture(texUnit, uv + vec2(halfpixel.x * 2.0, 0.0) * offset);
    sum += texture(texUnit, uv + vec2(halfpixel.x, -halfpixel.y) * offset) * 2.0;
    sum += texture(texUnit, uv + vec2(0.0, -halfpixel.y * 2.0) * offset);
    sum += texture(texUnit, uv + vec2(-halfpixel.x, -halfpixel.y) * offset) * 2.0;

    // always opaque: whatever is behind never shows through unblurred
    float coverage = opacity;
    if (rounded > 0.5) {
        float f = roundedBox(vertex, box.xy, box.zw, cornerRadius);
        float df = fwidth(f);
        coverage *= 1.0 - clamp(0.5 + f / df, 0.0, 1.0);
    }
    fragColor = vec4(glass(sum.rgb / 12.0), 1.0) * coverage;
}
