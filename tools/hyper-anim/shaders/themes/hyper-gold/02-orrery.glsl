// hyper-gold 02 orrery: a clockwork of tilted brass rings with fine teeth, small
// worlds running round them at whole turns per loop, and a warm sun.

const int RINGS = 7;

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float a = -0.30;
    vec2 p = mat2(cos(a), sin(a), -sin(a), cos(a)) * uv;
    vec2 q = vec2(p.x, p.y / 0.42);                               // the plane of the rings, seen at a slant
    float r = length(q), th = atan(q.y, q.x);
    float px = length(vec2(dFdx(r), dFdy(r)));
    vec3 col = vec3(0.0);
    for (int i = 0; i < RINGS; i++) {
        vec3 h = hash3(ivec2(i, 5));
        float R = 0.17 + 0.105 * float(i);
        float dir = (i % 2 == 0) ? 1.0 : -1.0;
        float d = abs(r - R) / max(px, 1e-6) * px_size();          // distance on the screen
        float depth = 0.55 - 0.45 * sin(th);                      // the near half is brighter
        col += mix(C_SECOND, C_ACCENT, h.x) * depth * (0.20 * aa_line(d, 0.6 * P12) + 0.012 * halo(d, 9.0 * P12));
        // teeth on every other ring, turning with it
        if (i % 2 == 1) {
            float teeth = float(60 + 24 * i);
            float t = fract((th - dir * cyc(1.0)) / TAU * teeth);
            float band = smoothstep(0.0, 1.5 * px, r - R) * smoothstep(0.016 + 1.5 * px, 0.016, r - R);
            col += C_SECOND * depth * 0.17 * band * smoothstep(0.40, 0.30, abs(t - 0.5));
        }
        // worlds: inner ones run faster
        float turns = float(max(1, 4 - i / 2));
        for (int k = 0; k < 2; k++) {
            float ang = dir * cyc(turns) + (h.y + 0.43 * float(k)) * TAU;
            vec2 w = R * vec2(cos(ang), 0.42 * sin(ang));
            float dd = length(p - w);
            float size = (k == 0 ? 3.0 + 4.5 * h.z : 1.8) * P12;
            float near = 0.60 - 0.40 * sin(ang);
            // a short arc of light behind each world
            float behind = fract(dir * (ang - th) / TAU);
            col += C_ACCENT * near * 0.60 * exp(-behind * 16.0) * aa_line(d, 1.1 * P12);
            col += mix(C_ACCENT, C_BRIGHT_WHITE, 0.35) * near * (smoothstep(size + P12, size - P12, dd) + 0.16 * halo(dd, size * 2.0));
        }
    }
    float s = length(uv);
    col += C_ACCENT * (0.75 * smoothstep(0.036, 0.030, s) + 0.10 * exp(-s / 0.05));
    return col;
}
