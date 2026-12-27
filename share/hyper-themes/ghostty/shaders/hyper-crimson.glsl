// Hyper Crimson: a very dim, slow background for Ghostty (custom-shader).
//
// The edges of the window breathe a dark red, with a double beat like a resting
// heart, and each beat sends one faint steel ring outward.
// It is drawn only where the terminal is black, so text, selections, the cursor and
// panels keep their own colors and contrast.
//
// Uniforms used: iChannel0 (the terminal), iResolution, iTime. Nothing else. One
// texture fetch, no loops, no derivatives, no dynamic indexing, so it translates to
// Metal as is.
//
// Time: every motion has a period of 600 s; `fract(iTime / 600.0)` keeps the
// phase exact however long the terminal has been open.
// Add to config:   custom-shader = /path/to/hyper-crimson.glsl
// Make it still:   custom-shader-animation = false

const float TAU = 6.28318530718;

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec4 term = texture(iChannel0, uv);
    float t = fract(iTime / 600.0);
    vec2 p = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
    float px = 1.0 / iResolution.y;

    vec3 red = vec3(1.000, 0.169, 0.290);      // #FF2B4A
    vec3 steel = vec3(0.663, 0.729, 0.796);    // #A9BACB

    // 100 beats per period: one every six seconds, a strong one and a weaker one
    float beat = fract(100.0 * t);
    float lub = exp(-beat * 5.0) * smoothstep(0.0, 0.05, beat);
    float dub = beat > 0.22 ? exp(-(beat - 0.22) * 6.0) * smoothstep(0.22, 0.27, beat) : 0.0;
    float pulse = 0.40 + 0.60 * lub + 0.35 * dub;

    // the edge glow, thickest in the corners
    vec2 e = abs(uv - 0.5) * 2.0;
    float edge = pow(e.x, 6.0) * 0.55 + pow(e.y, 6.0) * 0.55;
    // the ring, starting under the middle of the window and dying on its way out
    float r = length(p);
    float w = (r - beat * 1.05) / 0.018;
    float ring = exp(-w * w) * (1.0 - beat) * (1.0 - beat);

    vec3 glow = red * 0.062 * edge * pulse + mix(steel, red, 0.45) * 0.030 * ring;

    // keep only where the terminal is black; text edges fade the glow out
    float m = max(term.r, max(term.g, term.b));
    float free_ = 1.0 - smoothstep(0.02, 0.12, m);
    // one code value of dither so the dim gradients do not band
    float n = fract(sin(dot(fragCoord, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    glow += (n / 255.0) * smoothstep(0.0, 0.01, max(glow.r, max(glow.g, glow.b)));
    glow = max(glow, vec3(0.0));

    fragColor = vec4(term.rgb + glow * free_ * term.a, term.a);   // premultiplied: glow follows the background opacity
}
