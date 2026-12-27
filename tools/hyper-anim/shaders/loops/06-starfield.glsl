// 06 starfield: a slow drift forward through layered stars. Each layer's depth
// cycles once per loop (fade in far away, fade out near), so the loop is exact.
// The three color channels are sampled at slightly different radial scales
// for chromatic fringes; a few stars are warm, green or pink, and the
// brightest carry short diffraction spikes.

const int LAYERS = 9;

vec3 star_color(float h) {
    if (h < 0.60) return mix(C_WHITE, C_BRIGHT_WHITE, 0.5);
    if (h < 0.78) return C_ORANGE;
    if (h < 0.87) return C_BRIGHT_RED;
    if (h < 0.94) return C_BRIGHT_GREEN;
    return C_CURSOR;
}

vec3 stars(vec2 uv, float px) {
    vec3 acc = vec3(0.0);
    for (int i = 0; i < LAYERS; i++) {
        float depth = fract(float(i) / float(LAYERS) + wrap(1.0));   // 0 far -> 1 near
        float scale = mix(4.2, 1.35, depth) * 9.0;               // cells per scene unit
        float fade = smoothstep(0.0, 0.28, depth) * smoothstep(1.0, 0.72, depth);
        float ang = hash1(i * 17 + 5) * TAU;
        mat2 rot = mat2(cos(ang), sin(ang), -sin(ang), cos(ang));
        vec2 q = rot * uv * scale + vec2(hash1(i * 17 + 1), hash1(i * 17 + 2)) * 97.0;
        ivec2 c = ivec2(floor(q));
        for (int dy = -1; dy <= 1; dy++)
        for (int dx = -1; dx <= 1; dx++) {
            ivec2 cc = c + ivec2(dx, dy);
            vec3 h = hash3(cc + ivec2(i * 1013, i * 7919));
            if (h.z > 0.065) continue;
            float h2 = hash1(ivec3(cc, i + 77));
            h2 = 1.0 - (1.0 - h2) * (1.0 - h2);  // more mid-bright stars
            vec2 sp = vec2(cc) + 0.15 + 0.7 * h.xy;
            vec2 dv = (q - sp) / scale;                           // back to scene units
            float d = length(dv);
            float size = mix(0.55, 1.5, h2 * h2) * P12 * mix(0.8, 1.3, depth);
            float core = 1.0 - smoothstep(size - 0.6 * px, size + 0.6 * px, d);
            float glow = 0.10 * halo(d, 1.8 * size);
            float tw = 0.8 + 0.2 * sin(cyc(float(2 + int(h.x * 4.0))) + h.y * TAU);
            float bright = mix(0.35, 1.0, h2) * tw * fade;
            float spikes = 0.0;
            if (h2 > 0.9997) {  // about 1.7% of stars (h2 is skewed bright)
                vec2 a = abs(dv);
                spikes = (gauss(a.y, 0.5 * P12) * exp(-a.x / 0.010) + gauss(a.x, 0.5 * P12) * exp(-a.y / 0.010)) * 0.5;
            }
            acc += star_color(fract(h2 * 7.31 + h.z)) * bright * (core + glow + spikes);
        }
    }
    return acc;
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();
    float ca = 0.0045 * length(uv);       // chromatic spread grows toward the edges
    float r = stars(uv * (1.0 + ca), px).r;
    float g = stars(uv, px).g;
    float b = stars(uv * (1.0 - ca), px).b;
    return vec3(r, g, b) * 0.85;
}
