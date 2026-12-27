// 10 ember field: sparse orange and red embers rising and swaying in three
// parallax layers, fading as they climb, over a thin green horizon with a
// faint haze. Each layer's field repeats vertically every R rows and scrolls
// up k*R rows per loop (integer), so the loop is exact.

vec3 ember_color(float h) {
    if (h < 0.50) return C_ORANGE;
    if (h < 0.80) return C_BRIGHT_RED;
    if (h < 0.92) return C_RED;
    if (h < 0.97) return mix(C_ORANGE, C_BRIGHT_YELLOW, 0.55);
    return C_CURSOR;
}

vec3 ember_layer(vec2 uv, float cell, int R, int k, int seed, float density, float gain, float size, float px) {
    vec2 q = uv / cell;
    q.y -= float(R) * wrap(float(k));
    ivec2 c = ivec2(floor(q));
    vec3 acc = vec3(0.0);
    for (int dy = -1; dy <= 1; dy++)
    for (int dx = -1; dx <= 1; dx++) {
        ivec2 cc = c + ivec2(dx, dy);
        ivec2 hc = ivec2(cc.x, imod(cc.y, R));
        vec3 h = hash3(hc + ivec2(seed * 1009, seed * 71));
        if (h.z > density) continue;
        float h2 = hash1(ivec3(hc, seed + 5));
        float sway = 0.24 * sin(cyc(float(1 + int(h.x * 2.0))) + h.y * TAU)
                   + 0.08 * sin(cyc(3.0) + h2 * TAU);
        vec2 sp = vec2(cc) + vec2(0.5 + sway, 0.15 + 0.7 * h.y);
        vec2 dv = (q - sp) * cell;
        dv.y /= 2.4;                                   // a short vertical streak
        float d = length(dv);
        float s = size * mix(0.7, 1.3, h2);
        float core = 1.0 - smoothstep(s - 0.6 * px, s + 0.6 * px, d);
        float glow = 0.16 * halo(d, 2.2 * s);
        float flick = 0.72 + 0.28 * sin(cyc(float(2 + int(h2 * 4.0))) + h.x * TAU);
        vec3 ec = ember_color(fract(h2 * 5.37 + h.x));
        acc += mix(ec, C_BRIGHT_YELLOW, 0.25 * core) * (core + glow) * flick * gain;
    }
    return acc;
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();
    const float HY = -0.40;   // horizon

    vec3 col = vec3(0.0);
    col += ember_layer(uv, 0.050, 20, 1, 1, 0.16, 0.50, 1.0 * P12, px);
    col += ember_layer(uv, 0.085, 12, 1, 2, 0.17, 0.80, 1.6 * P12, px);
    col += ember_layer(uv, 0.150, 7, 2, 3, 0.14, 1.20, 2.6 * P12, px);
    // embers die as they climb
    col *= smoothstep(0.52, -0.25, uv.y);

    // horizon: a thin green line, a narrow haze, a warm glow low in the middle
    float hd = uv.y - HY;
    col += mix(C_GREEN, C_BRIGHT_GREEN, 0.3) * (0.18 * aa_line(hd, 0.6 * P12) + 0.016 * exp(-abs(hd) / 0.02));
    col += C_GREEN * 0.006 * exp(-max(hd, 0.0) / 0.06) * step(0.0, hd);
    col += C_RED * 0.022 * gauss(length((uv - vec2(0.0, HY - 0.08)) * vec2(0.45, 1.0)), 0.12);
    return col;
}
