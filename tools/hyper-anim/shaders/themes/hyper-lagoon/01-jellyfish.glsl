// hyper-lagoon 01 jellyfish: three of them hanging in deep water, bells opening and
// closing, long threads trailing; teal glass with coral hearts.

vec3 jelly(vec2 uv, vec2 at, float size, float seed, float beats, float bright) {
    float beat = cyc(beats) + seed * 2.1;
    float sq = 0.5 + 0.5 * sin(beat);                             // 1: bell drawn in
    vec2 p = (uv - at) / size;
    float lean = 0.16 * sin(cyc(1.0) + seed);
    p = mat2(cos(lean), sin(lean), -sin(lean), cos(lean)) * p;
    float u = P12 / size;
    float W = mix(1.08, 0.80, sq), H = mix(0.78, 0.98, sq);
    vec3 col = vec3(0.0);
    // bell: the upper half of an ellipse, a little flared at the hem
    float hem = -0.10 + 0.05 * sin(atan(p.x, 0.6) * 11.0 + beat);
    vec2 e = vec2(p.x / W, (p.y + 0.10) / H);
    float r = length(e);
    float above = smoothstep(hem - 0.02, hem + 0.02, p.y);
    float g = length(vec2(dFdx(r), dFdy(r)));
    float skin = abs(r - 1.0) / max(g, 1e-5) * px_size();
    float in_ = smoothstep(1.0, 0.985, r) * above;
    col += C_ACCENT * above * (0.62 * aa_line(skin, 1.3 * P12) + 0.055 * halo(skin, 0.010));
    col += C_ACCENT * in_ * (0.018 + 0.16 * pow(r, 7.0));
    // ribs: meridians of the bell
    float lonx = clamp(e.x / max(sqrt(max(1.0 - e.y * e.y, 1e-4)), 1e-3), -1.0, 1.0);
    float rib = abs(fract(asin(lonx) / PI * 12.0) - 0.5);
    col += C_ACCENT * in_ * 0.085 * smoothstep(0.42, 0.5, rib) * smoothstep(1.0, 0.2, e.y);
    // heart: four soft coral loops
    for (int i = 0; i < 4; i++) {
        vec2 c = vec2((float(i) - 1.5) * 0.27 * W, 0.24 * H - 0.05 * (float(i) - 1.5) * (float(i) - 1.5));
        float d = abs(length((p - c) * vec2(1.0, 0.72)) - 0.105);
        col += C_SECOND * in_ * (0.24 * gauss(d, 0.026) * smoothstep(c.y - 0.10, c.y + 0.03, p.y) + 0.035 * exp(-d / 0.10));
    }
    // threads from the hem, swaying more the lower they hang
    float below = hem - p.y;
    if (below > -0.02) {
        for (int i = 0; i < 13; i++) {
            float k = (float(i) - 6.0) / 6.0;
            float h = hash1(ivec2(i, int(seed * 10.0)));
            float len = mix(1.5, 3.2, h);
            float x = k * W * 0.93 * mix(1.0, 0.72, clamp(below / 2.5, 0.0, 1.0))
                    + 0.13 * below * sin(below * 2.6 - cyc(2.0) + h * TAU) * (0.5 + 0.5 * h)
                    + 0.10 * below * sin(cyc(1.0) + seed);
            float d = abs(p.x - x) * size;
            float fade = smoothstep(-0.02, 0.03, below) * smoothstep(len, 0.0, below);
            float bead = 0.55 + 0.45 * sin(below * 26.0 + cyc(3.0) + h * 50.0);
            vec3 tint = i % 4 == 2 ? C_SECOND : C_ACCENT;
            col += tint * fade * (0.30 * bead * aa_line(d, 0.8 * P12) + 0.014 * halo(d, 0.006));
        }
        // the thicker frilled arms in the middle
        for (int i = 0; i < 3; i++) {
            float k = float(i) - 1.0;
            float x = 0.17 * k + 0.10 * below * sin(below * 3.4 - cyc(2.0) + k * 1.4);
            float w = 0.055 * (1.0 + 0.5 * sin(below * 21.0 + k)) * smoothstep(1.7, 0.0, below);
            col += C_SECOND * 0.13 * smoothstep(-0.02, 0.1, below) * smoothstep(1.7, 0.2, below) * gauss(p.x - x, w + 0.004);
        }
    }
    return col * bright;
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float b1 = 0.022 * sin(cyc(1.0)), b2 = 0.018 * sin(cyc(1.0) + 2.0), b3 = 0.012 * sin(cyc(1.0) + 4.0);
    vec3 col = jelly(uv, vec2(-0.27, 0.13 + b1), 0.165, 1.0, 4.0, 1.0);
    col += jelly(uv, vec2(0.36, 0.23 + b2), 0.100, 2.0, 5.0, 0.60);
    col += jelly(uv, vec2(0.12, -0.10 + b3), 0.048, 3.0, 6.0, 0.35);
    // motes in the water
    vec2 g = uv * 13.0 + vec2(0.0, -wrap(1.0) * 6.0);
    ivec2 c = ivec2(floor(g));
    vec3 h = hash3(ivec2(c.x, imod(c.y, 6)));
    float d = length(fract(g) - 0.2 - 0.6 * h.xy) / 13.0;
    col += C_ACCENT * step(0.55, h.z) * 0.12 * gauss(d, 1.2 * P12);
    return col + C_ACCENT * 0.012 * smoothstep(-0.1, 0.6, uv.y);
}
