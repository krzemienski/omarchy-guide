// hyper-ice 03 snowfall: snow through the dark, near flakes large and soft, far ones
// fine and slow, leaning with a wind that comes and goes.

const int LAYERS = 9;

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    vec3 col = vec3(0.0);
    for (int L = 0; L < LAYERS; L++) {
        float f = float(L) / float(LAYERS - 1);                   // 0 far, 1 near
        float cells = mix(26.0, 3.2, sqrt(f));
        int rep = int(floor(mix(9.0, 7.0, f)));                   // rows moved per loop, and the repeat of the rows
        vec2 p = uv;
        p.x += (0.018 + 0.060 * f) * sin(cyc(1.0) + uv.y * 2.4 + f * 3.0);
        vec2 g = p * cells;
        g.y += wrap(1.0) * float(rep) + float(L) * 0.37;
        g.x += float(L) * 5.3;
        ivec2 c = ivec2(floor(g));
        for (int k = -1; k <= 1; k++) {
            ivec2 cc = c + ivec2(k, 0);
            vec3 h = hash3(ivec2(cc.x + 100 * L, imod(cc.y, rep)));
            if (h.z < 0.42) continue;
            vec2 q = vec2(cc) + vec2(0.5 + 0.35 * (h.x * 2.0 - 1.0) + 0.12 * sin(cyc(2.0) + h.y * TAU), 0.3 + 0.4 * h.y);
            float d = length(g - q) / cells;
            float size = mix(0.9, 1.6, h.x) * P12 * mix(1.0, 11.0, f * f);
            float soft = mix(0.6, 0.55, f) * size + P12 * 0.4;
            float disc = smoothstep(size + soft, size - soft, d);
            float ring = f > 0.6 ? 0.5 * gauss(d - size, size * 0.12) : 0.0;
            float amp = mix(0.50, 0.050, f) * (0.5 + h.z * 0.7);
            col += mix(C_SECOND, C_ACCENT, 0.25 + 0.6 * h.x) * amp * (disc + ring);
        }
    }
    float drift = 0.5 + 0.5 * pfbm(vec2(uv.x * 1.6, uv.y * 4.0), 2, 3);
    return col + C_ACCENT * 0.022 * drift * smoothstep(0.0, -0.5, uv.y);
}
