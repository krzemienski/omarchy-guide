// hyper-crimson 02 heartbeat: a monitor trace written from left to right, a beat
// every five seconds of width, fading behind the pen; steel rulings behind it.

float bump(float x, float c, float w) { float k = (x - c) / w; return exp(-k * k); }
float ecg(float x) {                                            // one beat, x in [0, 1)
    return 0.10 * bump(x, 0.24, 0.035) - 0.10 * bump(x, 0.385, 0.012) + 1.0 * bump(x, 0.415, 0.013)
         - 0.28 * bump(x, 0.447, 0.014) + 0.20 * bump(x, 0.64, 0.055);
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    vec3 col = vec3(0.0);
    // rulings
    vec2 g = uv * 20.0;
    float fine = max(aa_grid(g.x, 0.8), aa_grid(g.y, 0.8));
    float wide = max(aa_grid(g.x / 5.0, 1.0), aa_grid(g.y / 5.0, 1.0));
    col += C_SECOND * (0.010 * fine + 0.022 * wide) * exp(-dot(uv, uv) * 1.6);
    // two traces: the large one, and a quiet steel one under it
    for (int k = 0; k < 2; k++) {
        float amp = k == 0 ? 0.27 : 0.055;
        float base = k == 0 ? 0.0 : -0.34;
        float beats = k == 0 ? 4.0 : 6.0;
        float x = uv.x / 1.6 + 0.5;                             // 0..1 across a 16:10 screen
        float e = 1.0 / uRes.y;
        // distance to the curve: nearest of a few points either side
        float d = 1.0;
        vec2 prev = vec2(0.0);
        for (int i = -14; i <= 14; i++) {
            float sx = uv.x + float(i) * 1.6 * P12;
            vec2 q = vec2(sx, base + amp * ecg(fract((sx / 1.6 + 0.5) * beats)));
            if (i > -14) {
                vec2 ab = q - prev;
                float h = clamp(dot(uv - prev, ab) / dot(ab, ab), 0.0, 1.0);
                d = min(d, length(uv - prev - ab * h));
            }
            prev = q;
        }
        float pen = wrap(k == 0 ? 2.0 : 1.0) * 1.10 - 0.05;      // starts and ends off the screen
        float behind = pen - x;
        behind += behind < 0.0 ? 1.10 : 0.0;
        float ink = exp(-behind * (k == 0 ? 2.3 : 3.0)) * smoothstep(1.10, 1.00, behind)
                  * smoothstep(0.0, 0.018, behind);              // lights up over a few frames, so a spike does not blink
        vec3 tint = k == 0 ? C_ACCENT : C_SECOND;
        float hot = exp(-behind * 34.0);
        col += mix(tint, C_BRIGHT_WHITE, 0.7 * hot) * ink * (k == 0 ? 1.0 : 0.38)
             * (aa_line(d, 1.5 * P12) * (0.75 + hot) + 0.09 * halo(d, 9.0 * P12));
    }
    return col;
}
