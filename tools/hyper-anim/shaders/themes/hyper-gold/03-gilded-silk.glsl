// hyper-gold 03 gilded silk: cloth of fine gold threads, folding slowly. Light runs
// along the crests of the folds; the hollows stay black.

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float a = 0.38;
    vec2 p = mat2(cos(a), sin(a), -sin(a), cos(a)) * uv;
    vec3 col = vec3(0.0);
    for (int L = 0; L < 2; L++) {
        float fl = float(L);
        vec2 q = p * (1.0 + 0.35 * fl) + vec2(fl * 3.7, fl * 1.9);
        float w1 = pnoise3(vec3(q * vec2(1.1, 2.0), uPhase * 2.0), 2);
        float w2 = pnoise3(vec3(q * vec2(1.9, 3.1) + 9.0 + w1, uPhase * 2.0), 2);
        float v = q.y + 0.20 * w1 + 0.10 * w2;
        float fold = sin(v * 13.0 + 2.2 * w2 + fl * 1.7);
        float crest = pow(max(fold, 0.0), 7.0);
        float edge = pow(max(sin(v * 13.0 + 2.2 * w2 + fl * 1.7 + 0.42), 0.0), 120.0);
        float thread = aa_grid(v * 95.0, 1.1);
        float weave = 0.75 + 0.25 * sin(q.x * 420.0 + v * 60.0);
        float amp = L == 0 ? 1.0 : 0.38;
        float light = 0.45 + 0.55 * w1 + 0.25;
        vec3 tint = mix(C_SECOND, C_ACCENT, 0.35 + 0.65 * crest);
        col += amp * tint * crest * (0.022 + 0.52 * thread * weave) * max(light, 0.0);
        col += amp * mix(C_ACCENT, C_BRIGHT_WHITE, 0.12) * edge * 0.30 * max(light, 0.0);
    }
    return col;
}
