// hyper-ice 02 cracked ice: a frozen lake from above. Straight cracks split it into
// plates; a cold light passes underneath and shows them, deeper cracks below.

vec2 site(ivec2 c, float salt) {
    vec2 h = hash2(c + ivec2(int(salt) * 57));
    return 0.5 + 0.40 * (h * 2.0 - 1.0) + 0.05 * vec2(sin(cyc(1.0) + h.x * TAU), cos(cyc(1.0) + h.y * TAU));
}

vec3 plates(vec2 p, float salt) {             // x: distance to the nearest crack, yz: plate id
    ivec2 c = ivec2(floor(p));
    vec2 f = p - floor(p);
    vec2 mr = vec2(0.0); ivec2 mg = ivec2(0);
    float md = 9.0;
    for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
        ivec2 g = ivec2(i, j);
        vec2 r = vec2(g) + site(c + g, salt) - f;
        float d = dot(r, r);
        if (d < md) { md = d; mr = r; mg = g; }
    }
    float e = 9.0;
    for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) {
        ivec2 g = mg + ivec2(i, j);
        vec2 r = vec2(g) + site(c + g, salt) - f;
        if (dot(mr - r, mr - r) > 1e-5) e = min(e, dot(0.5 * (mr + r), normalize(r - mr)));
    }
    return vec3(e, vec2(c + mg));
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    vec2 lamp = vec2(0.52 * sin(cyc(1.0)), 0.24 * sin(cyc(2.0)));
    float under = exp(-dot(uv - lamp, uv - lamp) / 0.085);
    float n = 0.5 + 0.5 * pfbm(uv * 2.2 + 5.0, 2, 3);
    vec3 col = vec3(0.0);
    for (int L = 0; L < 3; L++) {
        float s = 3.1 + 2.3 * float(L);
        vec2 q = uv + lamp * 0.030 * float(L);                   // deeper layers shift with the light
        vec3 v = plates(q * s + 7.0 * float(L), float(L));
        float d = v.x / s;
        float h = hash1(ivec2(v.yz) + 91 * L);
        float dim = L == 0 ? 1.0 : (L == 1 ? 0.33 : 0.15);
        float lit = 0.07 + 1.1 * under + 0.16 * n;
        col += mix(C_ACCENT, C_SECOND, L == 0 ? 0.6 : 0.1) * dim * lit
             * (0.75 * aa_line(d, (L == 0 ? 1.1 : 0.7) * P12) + 0.10 * exp(-d / 0.007));
        if (L == 0) {                                             // a faint sheen, different on each plate
            float glint = pow(0.5 + 0.5 * cos(cyc(1.0) + h * TAU), 10.0);
            col += C_ACCENT * (0.017 * under * (0.4 + h) + 0.006 * glint);
        }
    }
    return col;
}
