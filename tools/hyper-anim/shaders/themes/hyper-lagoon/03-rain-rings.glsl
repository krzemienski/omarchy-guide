// hyper-lagoon 03 rain rings: single drops on still black water. Each opens a set of
// fine rings, flattened by distance, that cross one another and die away.

const int DROPS = 34;

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    const float HOR = 0.62;
    vec3 col = vec3(0.0);
    float depth = 1.0 / (HOR - uv.y);                             // water from the lower edge toward a far shore
    vec2 g = vec2(uv.x * depth, depth);
    float px = max(fwidth(g.y), fwidth(g.x));
    for (int i = 0; i < DROPS; i++) {
        vec3 h = hash3(ivec2(i, 33));
        float sy = mix(-0.52, 0.42, (float(i) + h.x) / float(DROPS));
        float dep = 1.0 / (HOR - sy);
        vec2 at = vec2(1.75 * (h.y - 0.5) * dep, dep);
        float age = fract(wrap(1.0) + h.z + float(i) * 0.618);    // each drop falls once per loop
        float t = age * 3.4;
        if (t > 1.0) continue;
        float d = length(g - at);
        float R = 0.95 * t;
        float w = max(1.0 * px, 0.0022);
        float fade = (1.0 - t) * (1.0 - t) * smoothstep(0.0, 0.03, t);
        float haze = exp(-(dep - 0.9) * 0.28);
        float ring = 0.0;
        for (int k = 0; k < 4; k++) {
            float rk = R - 0.085 * float(k) * (0.6 + 0.4 * t);
            if (rk > 0.0) ring += gauss(d - rk, w) * pow(0.62, float(k));
        }
        // the splash itself: a bright coral point and a short jet
        vec2 s = vec2(at.x / dep, sy);
        float hit = exp(-t * 26.0);
        float ds = length((uv - s) * vec2(1.0, 1.6));
        vec3 tint = mix(C_ACCENT, C_SECOND, h.x > 0.72 ? 0.85 : 0.0);
        float facing = 0.65 + 0.35 * (at.y - g.y) / max(d, 1e-3);  // the near side catches more light
        col += tint * haze * (0.62 * ring * fade * facing) + C_SECOND * haze * hit * (0.8 * gauss(ds, 3.0 * P12) + 0.08 * halo(ds, 0.012));
    }
    float sheen = 0.5 + 0.5 * pnoise3(vec3(g * vec2(1.2, 3.4), uPhase * 3.0), 3);
    return col + C_ACCENT * 0.012 * sheen * smoothstep(-0.3, 0.5, uv.y);
}
