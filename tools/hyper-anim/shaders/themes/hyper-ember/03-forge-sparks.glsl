// hyper-ember 03 forge sparks: sparks thrown up from below the screen in long arcs,
// white-hot at first, then orange, then red, falling back under their own weight.
// Each spark lives a whole number of times per loop, so the loop is exact.

const int SPARKS = 84;

float seg(vec2 p, vec2 a, vec2 b, out float along) {
    vec2 ab = b - a;
    along = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-9), 0.0, 1.0);
    return length(p - a - ab * along);
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    vec3 acc = vec3(0.0);
    for (int i = 0; i < SPARKS; i++) {
        vec3 h = hash3(ivec2(i, 733));
        vec3 k = hash3(ivec2(i, 1931));
        float lives = float(3 + int(h.x * 3.0));           // 3 to 5 lives in 20 s
        float t = fract(h.y + wrap(lives));
        float angle = mix(-0.62, 0.62, h.z) + 0.10;        // from straight up
        float power = mix(0.95, 2.05, k.x);
        vec2 from = vec2(-0.10 + 0.16 * (k.y - 0.5), -0.56);
        vec2 v = power * vec2(sin(angle), cos(angle));
        float t0 = t, t1 = max(0.0, t - mix(0.018, 0.045, k.z));
        const float G = 2.1;
        vec2 a = from + v * t1 - vec2(0.0, 0.5 * G * t1 * t1);
        vec2 b = from + v * t0 - vec2(0.0, 0.5 * G * t0 * t0);
        float along;
        float d = seg(uv, a, b, along);
        if (d > 0.09) continue;
        float cool = smoothstep(0.05, 0.85, t);
        vec3 c = mix(mix(C_BRIGHT_WHITE, C_ORANGE, smoothstep(0.0, 0.28, cool)), C_RED, smoothstep(0.35, 1.0, cool));
        float size = mix(0.7, 1.7, k.z * k.z) * P12;
        float b0 = smoothstep(0.0, 0.03, t) * pow(1.0 - t, 1.3) * mix(0.55, 1.0, k.y);
        acc += c * b0 * mix(0.15, 1.0, along * along) * (aa_line(d, size) * 1.2 + 0.10 * halo(d, 4.0 * P12));
    }
    // the fire they come from, out of sight
    float breath = 0.85 + 0.15 * sin(cyc(2.0)) * sin(cyc(3.0) + 1.0);
    float fire = exp(-length((uv - vec2(-0.10, -0.62)) * vec2(0.8, 1.6)) * 6.0) * breath;
    return acc + mix(C_RED, C_ORANGE, fire) * fire * 0.38;
}
