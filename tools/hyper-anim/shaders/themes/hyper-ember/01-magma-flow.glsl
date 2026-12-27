// hyper-ember 01 magma flow: a crust of black plates whose seams glow. The seams
// are the zero set of a domain-warped periodic noise field, so they open, shift
// and close without ever repeating a plate, then return exactly at the loop point.
// Heat per seam comes from a second slow noise: hot seams go orange and pale
// yellow at the core, cool ones stay deep red. Nothing outside the seams is lit
// except a very faint red under-glow in the valleys.

float crust(vec2 p, out float f) {
    vec2 q = p + 0.05 * vec2(cos(cyc(1.0)), sin(cyc(1.0)));
    vec2 w = vec2(pfbm(q * 0.9 + vec2(3.1, 1.7), 2, 3), pfbm(q * 0.9 + vec2(-7.3, 5.9), 2, 3));
    f = pfbm(q * 1.15 + 0.9 * w, 3, 3);
    return length(w);
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();
    float f;
    float wl = crust(uv, f);
    float fw = max(fwidth(f), 1e-5);
    float dist = abs(f) * px / fw;                 // distance to the seam, scene units
    float heat = smoothstep(-0.25, 0.55, pfbm(uv * 1.2 + vec2(11.0, 4.0), 2, 2) + 0.35 * wl);
    // seam width breathes with heat: hot seams are wider
    float core = gauss(dist, (0.7 + 1.3 * heat) * P12 * 1.6);
    float glow = gauss(dist, (3.0 + 6.0 * heat) * P12);
    float wide = gauss(dist, 0.02);
    float live = smoothstep(-0.5, 0.1, pfbm(uv * 0.8 + vec2(2.0, 9.0), 2, 2) + 0.2 * heat); // cool stretches go out
    vec3 cold = C_RED;
    vec3 warm = mix(C_ORANGE, C_BRIGHT_YELLOW, 0.25);
    vec3 seam = mix(cold, warm, smoothstep(0.15, 0.8, heat));
    vec3 col = live * seam * (0.75 * core * (0.25 + 0.75 * heat) + 0.16 * glow * (0.3 + 0.7 * heat) + 0.02 * wide);
    col += live * C_BRIGHT_YELLOW * 0.18 * core * smoothstep(0.7, 1.0, heat);
    // under-glow: the plates are not perfectly cold
    col += C_RED * 0.003 * smoothstep(-0.4, 0.5, f) * (0.5 + heat);
    return col;
}
