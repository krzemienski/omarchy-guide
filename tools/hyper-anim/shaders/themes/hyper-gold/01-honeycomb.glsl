// hyper-gold 01 honeycomb: a dark comb whose cells fill with warm light in slow
// waves, each cell on its own, with thin gold walls between them.

vec4 hexcell(vec2 p) {                       // xy: offset from the cell centre, zw: cell id
    const vec2 s = vec2(1.0, 1.7320508);
    vec4 c = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
    vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
    return dot(h.xy, h.xy) < dot(h.zw, h.zw) ? vec4(h.xy, c.xy * 2.0) : vec4(h.zw, c.zw * 2.0 + 1.0);
}
float hexdist(vec2 p) { p = abs(p); return max(dot(p, vec2(0.5, 0.8660254)), p.x); }

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    const float S = 11.0;
    vec4 h = hexcell(uv * S + vec2(3.3, 1.7));
    ivec2 id = ivec2(floor(h.zw + 0.5));
    float rnd = hash1(id);
    vec2 centre = uv - h.xy / S;
    float n = pfbm(centre * 2.6, 3, 2);
    float wave = 0.5 + 0.5 * sin(TAU * (dot(centre, vec2(0.9, 0.6)) + n * 0.7) - cyc(1.0));
    float fill = pow(wave, 6.5) * (0.35 + 0.65 * rnd);
    float glint = pow(0.5 + 0.5 * sin(cyc(1.0 + floor(rnd * 3.0)) + rnd * 90.0), 18.0) * step(0.80, rnd);
    float d = 0.5 - hexdist(h.xy);           // 0 on the wall
    float wall = 1.0 - smoothstep(0.9 * P12 * S, 2.0 * P12 * S, d);
    float inner = smoothstep(0.045, 0.075, d);
    float rim = inner * exp(-(d - 0.05) * 7.0);
    vec3 tint = mix(C_SECOND, C_ACCENT, smoothstep(0.05, 0.6, fill + 0.5 * glint));
    vec3 col = tint * inner * (0.085 * fill + 0.13 * glint) + tint * rim * (0.26 * fill + 0.42 * glint);
    col += mix(C_SECOND, C_ACCENT, 0.5) * wall * (0.030 + 0.22 * fill);
    return col;
}
