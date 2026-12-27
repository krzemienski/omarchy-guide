// 08 contour drift: topographic contour lines over a terrain that morphs
// through time-periodic noise and drifts on a slow circle. Lines are colored
// by height (green low, orange mid, red high, a pink touch on the peaks);
// every fifth line is an index contour. A faint map graticule sits beneath.

const float LEVELS = 20.0;   // contour lines per unit of height

float terrain(vec2 p) {
    vec2 drift = 0.22 * vec2(cos(cyc(1.0)), sin(cyc(1.0)));
    return pfbm(p * 1.25 + drift + vec2(3.1, -1.7), 2, 4);
}

vec3 height_color(float h) {
    float t = clamp(h * 1.55 + 0.5, 0.0, 1.0);
    vec3 c = mix(C_GREEN, mix(C_GREEN, C_BRIGHT_GREEN, 0.3), smoothstep(0.0, 0.25, t));
    c = mix(c, C_ORANGE, smoothstep(0.32, 0.55, t));
    c = mix(c, C_RED, smoothstep(0.62, 0.82, t));
    c = mix(c, C_CURSOR, smoothstep(0.95, 1.0, t));
    return c;
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();
    float h = terrain(uv);
    float v = h * LEVELS;

    float minor = aa_grid(v, 1.3);
    float idx = aa_grid(v / 5.0, 2.4);              // every fifth level
    // fade where lines pile up (spacing under ~3 px at 1200p)
    float crowd = 1.0 - smoothstep(0.3, 0.7, fwidth(v) * uRes.y / 1200.0);
    vec3 hc = height_color(h);
    vec3 col = hc * (0.32 * minor + 0.42 * idx) * crowd;

    // map graticule: tiny crosses every 0.1 units, barely there
    vec2 g = abs(fract(uv / 0.1 + 0.5) - 0.5) * 0.1;
    float arm = 0.0045;
    float cross_ = max(aa_line(g.x, 0.5 * P12) * step(g.y, arm), aa_line(g.y, 0.5 * P12) * step(g.x, arm));
    col += C_BORDER * 0.8 * cross_;
    return col;
}
