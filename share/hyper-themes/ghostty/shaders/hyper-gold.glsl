// Hyper Gold: a very dim, slow background for Ghostty (custom-shader).
//
// A honeycomb of hairlines, barely there; slow warm waves pass over it and fill
// single cells with a breath of gold.
// It is drawn only where the terminal is black, so text, selections, the cursor and
// panels keep their own colors and contrast.
//
// Uniforms used: iChannel0 (the terminal), iResolution, iTime. Nothing else. One
// texture fetch, no loops, no derivatives, no dynamic indexing, so it translates to
// Metal as is.
//
// Time: every motion has a period of 600 s; `fract(iTime / 600.0)` keeps the
// phase exact however long the terminal has been open.
// Add to config:   custom-shader = /path/to/hyper-gold.glsl
// Make it still:   custom-shader-animation = false

const float TAU = 6.28318530718;

float hash(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord / iResolution.xy;
    vec4 term = texture(iChannel0, uv);
    float t = fract(iTime / 600.0);
    vec2 p = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
    float px = 1.0 / iResolution.y;

    vec3 gold = vec3(1.000, 0.776, 0.161);     // #FFC629
    vec3 bronze = vec3(0.910, 0.529, 0.227);   // #E8873A

    // hexagon cells: the nearer of two offset rectangular grids
    const vec2 s = vec2(1.0, 1.7320508);
    vec2 q = p * 9.0;
    vec2 ia = floor(q / s) + 0.5, ib = floor((q - vec2(0.5, 0.8660254)) / s) + 0.5;
    vec2 a = q - ia * s, b = q - vec2(0.5, 0.8660254) - ib * s;
    bool first = dot(a, a) < dot(b, b);
    vec2 h = first ? a : b;
    vec2 c = q - h;                                   // centre of the cell
    float rnd = hash(first ? ia : ib + 31.7);
    vec2 ah = abs(h);
    float wall = 0.5 - max(dot(ah, vec2(0.5, 0.8660254)), ah.x);

    // 12 slow waves per period, and each cell with its own small delay
    float wave = 0.5 + 0.5 * sin(dot(c, vec2(0.42, 0.30)) + 1.3 * rnd - TAU * 12.0 * t);
    wave *= wave; wave *= wave;
    float line = 1.0 - smoothstep(0.5 * px * 9.0, 1.8 * px * 9.0, wall);
    float inner = smoothstep(0.03, 0.06, wall);
    vec3 glow = bronze * line * (0.020 + 0.035 * wave)
              + mix(bronze, gold, wave) * inner * wave * rnd * (0.018 + 0.028 * exp(-wall * 8.0));

    // keep only where the terminal is black; text edges fade the glow out
    float m = max(term.r, max(term.g, term.b));
    float free_ = 1.0 - smoothstep(0.02, 0.12, m);
    // one code value of dither so the dim gradients do not band
    float n = fract(sin(dot(fragCoord, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    glow += (n / 255.0) * smoothstep(0.0, 0.01, max(glow.r, max(glow.g, glow.b)));
    glow = max(glow, vec3(0.0));

    fragColor = vec4(term.rgb + glow * free_ * term.a, term.a);   // premultiplied: glow follows the background opacity
}
