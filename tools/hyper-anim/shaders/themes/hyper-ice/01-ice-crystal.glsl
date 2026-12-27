// hyper-ice 01 ice crystal: one great six-armed crystal turning by a sixth of a turn
// per loop (which looks the same again), its side branches growing and drawing back.

float seg(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a;
    return length(p - a - ab * clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-9), 0.0, 1.0));
}

vec3 flake(vec2 uv, float size, float spin, float seed, float bright) {
    float r = length(uv) / size;
    float th = atan(uv.y, uv.x) + spin;
    float sec = TAU / 6.0;
    th = abs(th - sec * floor(th / sec + 0.5));                   // fold into half a sector
    vec2 p = r * vec2(cos(th), sin(th));
    vec3 col = vec3(0.0);
    float u = P12 / size;
    const float ARM = 0.46;
    float d = seg(p, vec2(0.0), vec2(ARM, 0.0));
    vec2 slant = vec2(cos(sec), sin(sec));
    float side = 1.0;
    for (int i = 0; i < 9; i++) {
        float at = 0.075 + 0.043 * float(i);
        float h = hash1(ivec2(i, int(seed)));
        float len = (0.035 + 0.13 * h) * smoothstep(0.52, 0.16, at) * (1.0 + 0.45 * sin(cyc(1.0) + h * TAU));
        vec2 a = vec2(at, 0.0), b = a + slant * len;
        side = min(side, seg(p, a, b));
        if (i % 2 == 0) side = min(side, seg(p, a + slant * len * 0.55, a + slant * len * 0.55 + vec2(len * 0.45, 0.0)));
    }
    float pulse = pow(0.5 + 0.5 * cos(TAU * (r * 2.2 - wrap(2.0))), 6.0);
    col += mix(C_ACCENT, C_SECOND, 0.6 + 0.4 * pulse) * (aa_line(d * size, 1.7 * P12) * (0.45 + 0.75 * pulse)
         + 0.055 * halo(d * size, 9.0 * P12));
    col += C_ACCENT * (aa_line(side * size, 1.0 * P12) * (0.34 + 0.85 * pulse) + 0.030 * halo(side * size, 8.0 * P12));
    // hexagonal plates round the heart
    float hx = p.x;                                               // distance to a hexagon in the folded sector
    for (int i = 1; i <= 3; i++) {
        float hexd = abs(r * cos(th - sec * 0.5) - 0.035 * float(i) * float(i)) * size;
        col += C_SECOND * 0.30 * aa_line(hexd, 0.8 * P12) / float(i);
    }
    return col * bright * smoothstep(0.62, 0.44, r);
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float sixth = TAU / 6.0 * wrap(1.0);
    vec3 col = flake(uv, 0.98, sixth, 3.0, 1.0);
    col += flake(uv - vec2(-0.66, 0.30), 0.36, -sixth + 0.3, 11.0, 0.34);
    col += flake(uv - vec2(0.65, -0.31), 0.42, -sixth + 0.1, 23.0, 0.30);
    col += flake(uv - vec2(0.62, 0.36), 0.20, sixth + 0.2, 31.0, 0.20);
    return col;
}
