// hyper-cobalt 03 plasma globe: thin branching arcs wander from a small bright core
// to the glass, blue along their length and amber where they touch it.

const int ARCS = 11;

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float r = length(uv);
    float th = atan(uv.y, uv.x);
    const float R = 0.43;
    vec3 col = vec3(0.0);
    for (int i = 0; i < ARCS; i++) {
        vec3 h = hash3(ivec2(i, 17));
        float base = (float(i) + 0.7 * h.x) * TAU / float(ARCS) + 0.35 * sin(cyc(1.0) + h.y * TAU);
        float bend = 0.75 * pnoise3(vec3(r * 5.0, float(i) * 7.3, uPhase * 6.0), 6)
                   + 0.20 * pnoise3(vec3(r * 17.0, float(i) * 3.1 + 50.0, uPhase * 12.0), 12);
        float off = bend * smoothstep(0.03, 0.30, r);
        float life = 0.45 + 0.55 * smoothstep(-0.4, 0.5, pnoise3(vec3(h.x * 40.0, h.y * 40.0, uPhase * 5.0), 5));
        float reach = smoothstep(R + 0.004, R - 0.006, r) * smoothstep(0.022, 0.04, r);
        vec3 tint = mix(C_ACCENT, C_SECOND, smoothstep(0.33, 0.43, r));
        for (int k = 0; k < 2; k++) {                             // the arc and one branch near its end
            float fork = float(k) * (0.10 + 0.22 * h.z) * smoothstep(0.17, 0.42, r) * (h.y > 0.5 ? 1.0 : -1.0);
            float da = th - base - off - fork;
            da = abs(da - TAU * floor(da / TAU + 0.5));
            float d = r * da * 0.75;
            float amp = k == 0 ? 1.0 : 0.45 * smoothstep(0.17, 0.24, r);
            col += reach * life * amp * (mix(tint, C_BRIGHT_WHITE, 0.45) * 0.9 * gauss(d, 1.1 * P12)
                                         + tint * 0.055 * halo(d, 8.0 * P12));
        }
        float a = base + bend;
        vec2 hit = R * vec2(cos(a), sin(a));
        col += C_SECOND * life * 0.16 * halo(length(uv - hit), 0.010);
    }
    col += C_ACCENT * (0.16 * aa_line(r - R, 0.8 * P12) + 0.030 * exp(-abs(r - R) / 0.02) * step(r, R));
    col += C_ACCENT * 0.030 * exp(-r / 0.10) + mix(C_ACCENT, C_BRIGHT_WHITE, 0.6) * smoothstep(0.026, 0.018, r) * 0.8;
    return col;
}
