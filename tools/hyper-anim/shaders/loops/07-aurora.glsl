// 07 aurora: two curtains with fine vertical ray striations and a crisp bright
// hem, colored by height from green at the hem through orange to red at the
// top, over a black ridge line with a faint green rim and sparse stars.
// Curtain folds and rays move through time-periodic noise.

float ground(float x) {
    float n = pnoise3(vec3(x * 2.3 + 3.0, 1.7, 0.0), 1) * 0.6 + pnoise3(vec3(x * 7.1, 4.2, 0.0), 1) * 0.25;
    return -0.37 + 0.035 * n + 0.02 * sin(x * 2.0 + 1.0);
}

// One curtain. span = (x_left, x_right) where it lives; folds are large,
// slow S-curves so the hem never reads as a straight band.
vec3 curtain(vec2 uv, float base, float amp, float height, float seed, float gain, vec2 span) {
    float x = uv.x + 0.035 * sin(cyc(1.0) + seed);
    float fold = pfbm(vec2(x * 0.75 + seed * 7.3, seed * 1.7), 2, 3)
               + 0.45 * sin(x * 3.2 + seed + 0.6 * sin(cyc(1.0) + seed * 2.0));
    float yb = base + amp * fold;
    float dy = uv.y - yb;
    if (dy < -0.02 || dy > 3.5 * height) return vec3(0.0);
    // rays: tall, thin, slowly shimmering; warped so they lean with the folds
    float warp = pfbm(vec2(x * 2.1, 4.0 + seed), 3, 2);
    float r = pnoise3(vec3(x * 70.0 + warp * 4.0 + dy * 5.0, seed * 3.1, uPhase * 3.0), 3);
    float r2 = pnoise3(vec3(x * 21.0 - warp * 2.0, seed * 5.7 + 9.0, uPhase * 2.0), 2);
    float rays = clamp(0.40 + 0.60 * r + 0.45 * r2, 0.0, 1.0);
    rays = rays * rays * rays;
    float edge = smoothstep(-0.004, 0.003, dy);
    float fall = exp(-max(dy, 0.0) / height);
    float hem = gauss(dy, 0.0045);
    float I = edge * fall * (0.08 + 0.92 * rays) + 0.8 * hem * (0.30 + 0.70 * rays);
    float t = max(dy, 0.0) / height;
    vec3 c = mix(C_BRIGHT_GREEN, C_GREEN, smoothstep(0.0, 0.25, t));
    c = mix(c, C_ORANGE, smoothstep(0.30, 0.85, t));
    c = mix(c, C_RED, smoothstep(0.85, 1.6, t));
    float env = smoothstep(span.x, span.x + 0.35, x) * smoothstep(span.y, span.y - 0.35, x);
    return c * I * gain * env;
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();
    vec3 col = vec3(0.0);

    float gy = ground(uv.x);
    float above = uv.y - gy;

    if (above > 0.0) {
        // sparse stars
        vec2 g = uv * 55.0;
        ivec2 c = ivec2(floor(g));
        vec3 h = hash3(c + ivec2(5, 3));
        if (h.x > 0.96) {
            vec2 sp = (vec2(c) + 0.2 + 0.6 * h.yz) / 55.0;
            float d = length(uv - sp);
            float tw = 0.75 + 0.25 * sin(cyc(float(1 + int(h.y * 3.0))) + h.z * TAU);
            col += C_WHITE * 0.22 * tw * (1.0 - smoothstep(1.1 * P12 - 0.6 * px, 1.1 * P12 + 0.6 * px, d));
        }
        col += curtain(uv, -0.02, 0.10, 0.24, 0.0, 0.46, vec2(-0.95, 0.45));
        col += curtain(uv, -0.16, 0.07, 0.15, 3.7, 0.30, vec2(-0.15, 0.98));
        // a whisper of green airglow near the ridge
        col += C_GREEN * 0.018 * exp(-above / 0.05);
    }
    // ridge rim light, then black ground
    float slope = (ground(uv.x + px) - ground(uv.x - px)) / (2.0 * px);
    float dist = above / sqrt(1.0 + slope * slope);
    col *= smoothstep(-0.5 * px, 0.5 * px, dist);
    col += mix(C_GREEN, C_BRIGHT_GREEN, 0.4) * 0.22 * aa_line(dist, 0.6 * P12);
    return col;
}
