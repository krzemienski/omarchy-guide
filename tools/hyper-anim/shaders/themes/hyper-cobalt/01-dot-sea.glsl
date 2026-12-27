// hyper-cobalt 01 dot sea: a sheet of points rolling like deep water toward the
// viewer, blue in the troughs, amber on the highest crests.

const int ROWS = 80;

float swell(vec2 p) {
    return 0.110 * sin(p.x * 1.7 + p.y * 1.1 - cyc(2.0))
         + 0.075 * sin(p.x * -2.3 + p.y * 1.9 - cyc(3.0) + 1.3)
         + 0.040 * sin(p.x * 4.1 + p.y * 3.3 - cyc(4.0) + 4.0);
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    vec3 col = vec3(0.0);
    const float DX = 0.105, DZ = 0.105, CAM = 0.62, HOR = 0.20;
    for (int j = 0; j < ROWS; j++) {
        float z = 0.34 + (float(j) + 1.0 - wrap(6.0)) * DZ;      // rows come nearer by whole steps
        float c0 = floor(uv.x * z / DX + 0.5);
        for (int k = -1; k <= 1; k++) {
            float x = (c0 + float(k)) * DX;
            float h = swell(vec2(x, z));
            vec2 q = vec2(x, h - CAM) / z + vec2(0.0, HOR);
            float d = length(uv - q);
            float size = clamp(2.6 / z, 0.75, 3.0) * P12;
            float fade = exp(-z * 0.30) * smoothstep(0.36, 0.80, z);
            float crest = smoothstep(0.08, 0.19, h);
            vec3 tint = mix(C_ACCENT, C_SECOND, crest) * (0.35 + 1.5 * smoothstep(-0.16, 0.18, h));
            col += tint * fade * (gauss(d, size) * 1.5 + 0.035 * halo(d, size * 2.5));
        }
    }
    return col + C_ACCENT * 0.010 * exp(-abs(uv.y - HOR) / 0.05);
}
