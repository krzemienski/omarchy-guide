// Hyper Ice: a very dim, slow background for Ghostty (custom-shader).
//
// Sparse snow: two depths of tiny flakes sink through the dark and lean with a
// slow wind, over a breath of cold light along the bottom.
// It is drawn only where the terminal is black, so text, selections, the cursor and
// panels keep their own colors and contrast.
//
// Uniforms used: iChannel0 (the terminal), iResolution, iTime. Nothing else. One
// texture fetch, no loops, no derivatives, no dynamic indexing, so it translates to
// Metal as is.
//
// Time: every motion has a period of 600 s; `fract(iTime / 600.0)` keeps the
// phase exact however long the terminal has been open.
// Add to config:   custom-shader = /path/to/hyper-ice.glsl
// Make it still:   custom-shader-animation = false

const float TAU = 6.28318530718;

float hash(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }

// one flake in some cells of a grid that sinks by whole cells per period; the rows
// repeat after `rows` cells, which is what makes the period exact
float flakes(vec2 p, float cells, float rows, float t, float size, float salt) {
    vec2 g = p * cells + vec2(salt, t * rows);
    vec2 id = vec2(floor(g.x), mod(floor(g.y), rows));
    float h = hash(id + salt), k = hash(id.yx + salt * 3.0);
    vec2 c = vec2(0.5 + 0.30 * sin(TAU * (h + 30.0 * t)), 0.25 + 0.5 * k);
    float d = length(fract(g) - c) / cells;
    return step(0.74, h) * (0.5 + 0.5 * k) * (1.0 - smoothstep(size * 0.4, size, d));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec4 term = texture(iChannel0, uv);
    float t = fract(iTime / 600.0);
    vec2 p = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
    float px = 1.0 / iResolution.y;

    vec3 ice = vec3(0.435, 0.890, 1.000);      // #6FE3FF
    vec3 frost = vec3(0.875, 0.965, 1.000);    // #DFF6FF

    vec2 q = p + vec2(0.05 * sin(TAU * 9.0 * t + p.y * 2.0), 0.0);
    float far = flakes(q, 13.0, 260.0, t, 0.0028, 4.0);
    float near = flakes(q, 6.0, 200.0, t, 0.0052, 17.0);
    float ground = exp(-uv.y / 0.16) * (0.75 + 0.25 * sin(p.x * 3.0 + TAU * 8.0 * t));

    vec3 glow = ice * (0.085 * far + 0.020 * ground) + frost * 0.080 * near;

    // keep only where the terminal is black; text edges fade the glow out
    float m = max(term.r, max(term.g, term.b));
    float free_ = 1.0 - smoothstep(0.02, 0.12, m);
    // one code value of dither so the dim gradients do not band
    float n = fract(sin(dot(fragCoord, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    glow += (n / 255.0) * smoothstep(0.0, 0.01, max(glow.r, max(glow.g, glow.b)));
    glow = max(glow, vec3(0.0));

    fragColor = vec4(term.rgb + glow * free_ * term.a, term.a);   // premultiplied: glow follows the background opacity
}
