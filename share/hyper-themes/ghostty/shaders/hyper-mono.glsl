// Hyper Mono: a very dim, slow background for Ghostty (custom-shader).
//
// Two sets of hairline circles whose centres wander around each other. The lines
// alone are almost invisible; where they meet, slow figures form.
// It is drawn only where the terminal is black, so text, selections, the cursor and
// panels keep their own colors and contrast.
//
// Uniforms used: iChannel0 (the terminal), iResolution, iTime. Nothing else. One
// texture fetch, no loops, no derivatives, no dynamic indexing, so it translates to
// Metal as is.
//
// Time: every motion has a period of 600 s; `fract(iTime / 600.0)` keeps the
// phase exact however long the terminal has been open.
// Add to config:   custom-shader = /path/to/hyper-mono.glsl
// Make it still:   custom-shader-animation = false

const float TAU = 6.28318530718;

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec4 term = texture(iChannel0, uv);
    float t = fract(iTime / 600.0);
    vec2 p = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
    float px = 1.0 / iResolution.y;

    vec3 white = vec3(0.961, 0.961, 0.961);    // #F5F5F5
    vec3 silver = vec3(0.604, 0.639, 0.686);   // #9AA3AF

    vec2 o = 0.10 * vec2(cos(TAU * 6.0 * t), 0.7 * sin(TAU * 6.0 * t));
    float ra = length(p - vec2(0.45, -0.25) - o) * 44.0;
    float rb = length(p - vec2(0.45, -0.25) + o) * 44.0;
    float lw = 44.0 * px;
    float la = 1.0 - smoothstep(0.6 * lw, 1.8 * lw, abs(fract(ra) - 0.5));
    float lb = 1.0 - smoothstep(0.6 * lw, 1.8 * lw, abs(fract(rb) - 0.5));
    float fig = 0.5 + 0.5 * cos(TAU * (ra - rb));
    fig *= fig;
    float env = exp(-dot(p, p) * 0.9);

    vec3 glow = (silver * 0.018 * max(la, lb) + white * 0.050 * max(la, lb) * fig) * env;

    // keep only where the terminal is black; text edges fade the glow out
    float m = max(term.r, max(term.g, term.b));
    float free_ = 1.0 - smoothstep(0.02, 0.12, m);
    // one code value of dither so the dim gradients do not band
    float n = fract(sin(dot(fragCoord, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    glow += (n / 255.0) * smoothstep(0.0, 0.01, max(glow.r, max(glow.g, glow.b)));
    glow = max(glow, vec3(0.0));

    fragColor = vec4(term.rgb + glow * free_ * term.a, term.a);   // premultiplied: glow follows the background opacity
}
