// Hyper Lagoon: a very dim, slow background for Ghostty (custom-shader).
//
// Still black water: here and there a drop opens two fine teal rings that widen
// and die, a few of them coral, under a slow shimmer from above.
// It is drawn only where the terminal is black, so text, selections, the cursor and
// panels keep their own colors and contrast.
//
// Uniforms used: iChannel0 (the terminal), iResolution, iTime. Nothing else. One
// texture fetch, no loops, no derivatives, no dynamic indexing, so it translates to
// Metal as is.
//
// Time: every motion has a period of 600 s; `fract(iTime / 600.0)` keeps the
// phase exact however long the terminal has been open.
// Add to config:   custom-shader = /path/to/hyper-lagoon.glsl
// Make it still:   custom-shader-animation = false

const float TAU = 6.28318530718;

float hash(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec4 term = texture(iChannel0, uv);
    float t = fract(iTime / 600.0);
    vec2 p = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
    float px = 1.0 / iResolution.y;

    vec3 teal = vec3(0.090, 0.914, 0.769);     // #17E9C4
    vec3 coral = vec3(1.000, 0.498, 0.420);    // #FF7F6B

    // one drop per cell of a coarse grid. The rings stay inside their own cell, so no
    // neighbour lookups are needed. 60 drops per cell and period, one every 10 s.
    vec2 g = p * 2.6 + vec2(0.3, 0.6);
    vec2 id = floor(g);
    float h = hash(id), k = hash(id.yx + 5.3);
    float age = fract(60.0 * t + h);
    vec2 c = vec2(0.5 + 0.12 * (h - 0.5), 0.5 + 0.12 * (k - 0.5));
    float d = length((fract(g) - c) * vec2(1.0, 1.35));
    float R = 0.42 * smoothstep(0.0, 1.0, age);
    float w = 2.2 * 2.6 * px;
    float a1 = (d - R) / w, a2 = (d - R * 0.72) / w;
    float ring = exp(-a1 * a1) + 0.55 * exp(-a2 * a2);
    float fade = (1.0 - age) * (1.0 - age) * smoothstep(0.0, 0.05, age);

    float shimmer = exp(-(1.0 - uv.y) / 0.22) * (0.6 + 0.25 * sin(p.x * 7.0 + TAU * 9.0 * t) + 0.15 * sin(p.x * 17.0 - TAU * 14.0 * t));
    vec3 glow = mix(teal, coral, step(0.80, k)) * 0.090 * ring * fade + teal * 0.022 * shimmer;

    // keep only where the terminal is black; text edges fade the glow out
    float m = max(term.r, max(term.g, term.b));
    float free_ = 1.0 - smoothstep(0.02, 0.12, m);
    // one code value of dither so the dim gradients do not band
    float n = fract(sin(dot(fragCoord, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    glow += (n / 255.0) * smoothstep(0.0, 0.01, max(glow.r, max(glow.g, glow.b)));
    glow = max(glow, vec3(0.0));

    fragColor = vec4(term.rgb + glow * free_ * term.a, term.a);   // premultiplied: glow follows the background opacity
}
