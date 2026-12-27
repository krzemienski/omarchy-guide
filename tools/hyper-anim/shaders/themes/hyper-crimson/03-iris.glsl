// hyper-crimson 03 iris: the blades of a great shutter opening and closing on a dim
// red light, their steel edges catching it.

const int BLADES = 11;

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float r = length(uv);
    vec3 col = vec3(0.0);
    const float OUT = 0.47;
    for (int s = 0; s < 2; s++) {
        float fs = float(s);
        float open = 0.5 - 0.5 * cos(cyc(1.0) + fs * 1.1);
        float R = s == 0 ? mix(0.075, 0.27, open) : mix(0.30, 0.36, open);
        float spin = (s == 0 ? 1.0 : -1.0) * (0.55 * open) + fs * 0.2;
        float inside = 1.0;
        float nearest = 1.0;
        for (int i = 0; i < BLADES; i++) {
            float a = spin + float(i) * TAU / float(BLADES);
            vec2 n = vec2(cos(a), sin(a)), t = vec2(-n.y, n.x);
            float side = dot(uv, n) - R;                          // over the blade when positive
            float along = dot(uv, t);
            inside *= 1.0 - smoothstep(-px_size(), px_size(), side);
            float len = sqrt(max(OUT * OUT - R * R, 0.0));
            float seg = smoothstep(-R * tan(PI / float(BLADES)) - 0.002, -R * tan(PI / float(BLADES)) + 0.002, along)
                      * step(along, len);
            float fade = mix(1.0, 0.12, clamp(along / len, 0.0, 1.0));
            col += mix(C_SECOND, C_ACCENT, clamp(along / len * 2.2, 0.0, 1.0)) * seg * fade
                 * (0.30 * aa_line(side, 0.8 * P12) + 0.10 * exp(-max(side, 0.0) / 0.012) * step(0.0, side))
                 * (s == 0 ? 1.0 : 0.45);
        }
        if (s == 0) {                                             // light through the opening
            float g = 0.55 + 0.45 * pfbm(uv * 5.0, 3, 3);
            col += C_ACCENT * inside * (0.05 + 0.30 * exp(-r / 0.085)) * g;
        }
    }
    col += C_SECOND * (0.16 * aa_line(r - OUT, 0.9 * P12));
    float tk = fract((atan(uv.y, uv.x) / TAU) * 90.0) - 0.5;
    col += C_SECOND * 0.12 * smoothstep(0.12, 0.05, abs(tk)) * step(OUT + 0.006, r) * step(r, OUT + 0.016);
    return col;
}
