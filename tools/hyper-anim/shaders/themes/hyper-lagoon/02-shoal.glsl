// hyper-lagoon 02 shoal: a thousand small fish wheeling round an empty middle, a
// flash of light passing over them; now and then a coral one.

const int LANES = 26;

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    vec3 col = vec3(0.0);
    for (int i = 0; i < LANES; i++) {
        vec3 h = hash3(ivec2(i, 71));
        float R = 0.13 + 0.40 * (float(i) + 0.6 * h.x) / float(LANES);
        // each lane is an ellipse with its own slant, so the wheel has depth
        float squash = 0.50 + 0.16 * h.y;
        float slant = -0.25 + 0.35 * (h.z - 0.5) + 0.05 * sin(cyc(1.0) + h.x * TAU);
        vec2 p = mat2(cos(slant), sin(slant), -sin(slant), cos(slant)) * (uv - vec2(0.02 * sin(cyc(1.0)), 0.0));
        vec2 q = vec2(p.x, p.y / squash) / 1.32;
        float r = length(q);
        if (abs(r - R) > 0.05) continue;
        float th = atan(q.y, q.x);
        float count = floor(20.0 + 74.0 * R / 0.5);
        float turns = i < 9 ? 2.0 : 1.0;
        float s = (th - cyc(turns)) / TAU * count;
        for (int k = -1; k <= 1; k++) {
            float id = floor(s) + float(k);
            vec3 f = hash3(ivec2(imod(int(id), int(count)), i + 200));
            if (f.z < 0.28) continue;
            float along = (s - id - 0.5 - 0.5 * (f.x - 0.5)) / count * TAU * R * 1.32;
            float off = (r - R - 0.030 * (f.y - 0.5) - 0.006 * sin(cyc(3.0) + f.x * TAU)) * 1.32;
            float near = 0.55 - 0.45 * sin(th);
            float len = mix(5.5, 11.0, f.x) * P12 * (0.7 + 0.6 * near);
            float taper = clamp(0.5 - along / (2.4 * len), 0.0, 1.0);      // a pointed tail
            float wag = 0.7 * P12 * sin(along / len * 3.0 - cyc(9.0) + f.y * TAU);
            float body = smoothstep(1.0, 0.75, abs(along) / len)
                       * (1.0 - smoothstep(0.4, 1.5, abs(off + wag) / (P12 * (0.8 + 2.3 * (1.0 - taper) * (0.7 + 0.6 * near)))));
            float flash = pow(0.5 + 0.5 * cos(th - 2.0 + cyc(1.0) + (R - 0.3) * 5.0), 5.0);
            vec3 tint = f.y > 0.94 ? C_SECOND : mix(C_ACCENT, C_BRIGHT_WHITE, 0.30 * flash);
            col += tint * body * near * (0.30 + 1.0 * flash + (f.y > 0.94 ? 0.35 : 0.0));
        }
    }
    float rr = length(uv * vec2(0.76, 1.35));
    return col + C_ACCENT * 0.005 * exp(-pow((rr - 0.30) / 0.14, 2.0));
}
