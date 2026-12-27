// Hyper Violet: a very dim, slow background for Ghostty (custom-shader).
//
// Soft ribbons of violet drift diagonally across the window and shade to cyan
// toward the upper right, over a faint pool of light in the lower left. Drawn only
// where the terminal is black, so text, selections, the cursor and panels keep
// their own colors and contrast.
//
// Uniforms used: iChannel0 (the terminal), iResolution, iTime. Nothing else.
// Cost per pixel: 1 texture fetch, 3 sin, 2 pow, 1 exp, about 60 ALU ops. No
// loops, no derivatives, no dynamic indexing, so it translates to Metal as is.
// Peak added light is about 6% of full scale (about 15/255), usually 1 to 3%.
//
// Time: every motion has a period of 600 s; `fract(iTime / 600.0)` keeps the
// phase exact however long the terminal has been open.
// Add to config:   custom-shader = /path/to/hyper-violet.glsl
// Make it still:   custom-shader-animation = false

const float TAU = 6.28318530718;

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec4 term = texture(iChannel0, uv);
    float t = fract(iTime / 600.0);
    vec2 p = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;

    vec3 violet = vec3(0.616, 0.420, 1.000);   // #9D6BFF
    vec3 cyan = vec3(0.133, 0.847, 1.000);     // #22D8FF

    // ribbons: bands of a warped sine along a diagonal, 10 slow cycles per period
    float along = dot(p, vec2(0.80, 0.60));
    float across = dot(p, vec2(-0.60, 0.80));
    float warp = 1.6 * sin(across * 3.2 + TAU * 10.0 * t) + 0.9 * sin(across * 7.1 - TAU * 17.0 * t);
    float rib = 0.5 + 0.5 * sin(along * 6.0 + warp + TAU * 5.0 * t);
    rib = pow(rib, 5.0);
    // fade toward the edges of the window so the ribbons do not reach the corners hard
    float env = exp(-dot(p * vec2(0.8, 1.2), p * vec2(0.8, 1.2)) / 0.45);

    float pool = exp(-length(p - vec2(-0.75, -0.45)) / 0.35);
    vec3 tint = mix(violet, cyan, smoothstep(-0.5, 0.7, along));
    vec3 glow = tint * 0.050 * rib * env + violet * 0.020 * pool;

    float m = max(term.r, max(term.g, term.b));
    float free_ = 1.0 - smoothstep(0.02, 0.12, m);
    float n = fract(sin(dot(fragCoord, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    glow += (n / 255.0) * smoothstep(0.0, 0.01, rib * env + pool);

    fragColor = vec4(term.rgb + glow * free_ * term.a, term.a);   // premultiplied: glow follows the background opacity
}
