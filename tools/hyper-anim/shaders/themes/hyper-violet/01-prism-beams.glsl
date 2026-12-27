// hyper-violet 01 prism beams: long soft beams fan out from two points below the
// screen, violet from the left one and cyan from the right one, each swinging a
// few degrees once or twice per loop. Dust in the haze makes the beams shimmer
// along their length. Where a violet and a cyan beam cross, the light adds.

vec3 fan(vec2 uv, vec2 o, vec3 tint, float seed, float dir) {
    vec2 d = uv - o;
    float r = length(d);
    float ang = atan(d.x, d.y);                     // 0 = straight up, grows to the right
    vec3 acc = vec3(0.0);
    for (int j = 0; j < 4; j++) {
        float fj = float(j);
        float base = dir * (0.12 + 0.26 * fj) - dir * 0.3 + 0.0;
        float sw = 0.10 * sin(cyc(1.0 + mod(fj, 2.0)) + seed + fj * 1.9);
        float da = ang - (base + sw);
        float width = 0.011 + 0.008 * hash1(j + int(seed * 10.0));
        width *= 0.6 + 0.5 * r;                      // beams widen with distance
        float beam = exp(-0.5 * da * da / (width * width));
        float dust = 0.55 + 0.45 * pnoise3(vec3(r * 5.0 + fj * 3.0, da * 16.0, uPhase * 2.0), 2);
        acc += beam * dust * (0.5 + 0.5 * hash1(j * 7 + int(seed * 3.0)));
    }
    float fall = exp(-r * 0.9) * smoothstep(0.1, 0.55, r);
    return tint * acc * fall;
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    vec3 col = vec3(0.0);
    col += fan(uv, vec2(-0.55, -0.82), C_ACCENT, 0.3, 1.0) * 0.20;
    col += fan(uv, vec2(0.55, -0.82), C_SECOND, 2.1, -1.0) * 0.15;
    // faint haze pooled near the bottom, between the two origins
    col += mix(C_ACCENT, C_SECOND, 0.5) * 0.010 * exp(-(uv.y + 0.5) / 0.22);
    return col;
}
