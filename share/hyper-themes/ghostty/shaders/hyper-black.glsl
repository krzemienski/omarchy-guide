// Hyper Black: a very dim, slow background for Ghostty (custom-shader).
//
// Two soft pools of light, Hyper pink and orange, drift on slow orbits behind
// the text, with a faint halftone of dots in the pink. It is drawn only where the
// terminal is black: any pixel that carries text, a selection, a cursor or a
// panel colour keeps its own color, so contrast and selections are unchanged.
//
// Uniforms used: iChannel0 (the terminal), iResolution, iTime. Nothing else.
// Cost per pixel: 1 texture fetch, 2 exp, 6 sin/cos, 1 sqrt, about 70 ALU ops.
// No loops, no derivatives, no dynamic indexing, so it translates to Metal as is.
// Peak added light is about 7% of full scale (about 18/255), usually under 3%.
//
// Time: everything has a period of 600 s (10 minutes); `fract(iTime / 600.0)`
// keeps the phase exact however long the terminal has been open.
// Add to config:   custom-shader = /path/to/hyper-black.glsl
// Make it still:   custom-shader-animation = false

const float TAU = 6.28318530718;

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec4 term = texture(iChannel0, uv);

    float t = fract(iTime / 600.0);
    vec2 p = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;

    // pink pool on a wide orbit, orange pool counter-rotating on a smaller one
    vec2 c1 = vec2(0.55 * cos(TAU * t), 0.30 * sin(TAU * t)) + vec2(-0.25, 0.05);
    vec2 c2 = vec2(0.45 * cos(-2.0 * TAU * t + 2.0), 0.28 * sin(-2.0 * TAU * t + 2.0)) + vec2(0.30, -0.05);
    float g1 = exp(-dot(p - c1, p - c1) / 0.16);
    float g2 = exp(-dot(p - c2, p - c2) / 0.10);

    // halftone: dots on a coarse grid, a little larger where the pink is strong
    vec2 cell = fract(fragCoord / (iResolution.y / 48.0)) - 0.5;
    float dots = 1.0 - smoothstep(0.10, 0.34 + 0.10 * g1, length(cell));

    vec3 pink = vec3(0.973, 0.110, 0.898);     // #F81CE5
    vec3 orange = vec3(1.000, 0.541, 0.239);   // #FF8A3D
    vec3 glow = pink * (0.030 * g1 + 0.030 * g1 * dots) + orange * 0.040 * g2;

    // keep only where the terminal is black; text edges fade the glow out
    float m = max(term.r, max(term.g, term.b));
    float free_ = 1.0 - smoothstep(0.02, 0.12, m);
    // one code value of dither so the dim gradients do not band
    float n = fract(sin(dot(fragCoord, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    glow += (n / 255.0) * smoothstep(0.0, 0.01, g1 + g2);

    fragColor = vec4(term.rgb + glow * free_ * term.a, term.a);   // premultiplied: glow follows the background opacity
}
