// 02 glow drift: four light orbs (red, orange, green, a touch of Hyper pink)
// orbit slowly; they are seen through a fine rotated halftone screen, so the
// glow resolves into crisp dots instead of a blurry blob. Grain is added in
// the composite pass.

vec2 orbit(vec2 c, vec2 a, int fx, int fy, float ox, float oy) {
    return c + a * vec2(cos(cyc(float(fx)) + ox), sin(cyc(float(fy)) + oy));
}
vec3 hue(vec3 c) { return c / max(max(c.r, c.g), max(c.b, 1e-4)); }

// Orb intensities at p (red, orange, green, pink). Red, green and orange each
// keep to their own third of the screen on small orbits, so they rarely merge;
// the small pink highlight sweeps along the top and passes over them.
vec4 orb_terms(vec2 p) {
    return vec4(
        gauss(length(p - orbit(vec2(-0.47, 0.08), vec2(0.10, 0.09), 1, 1, 0.0, 1.3)), 0.105),
        gauss(length(p - orbit(vec2(0.47, 0.06), vec2(0.10, 0.10), 1, 2, 2.1, 0.4)), 0.095) * 0.95,
        gauss(length(p - orbit(vec2(0.0, -0.12), vec2(0.11, 0.08), -1, 1, 4.0, 2.2)), 0.100),
        gauss(length(p - orbit(vec2(0.0, 0.20), vec2(0.55, 0.10), 1, 2, 1.0, 5.0)), 0.058) * 0.9);
}
// Hue of a dot: a sharpened blend that is almost always one palette color, so
// overlaps stay red, orange, green or pink instead of mixing into lime, while
// the hand-over between orbs is still smooth (no dot flips color in one frame).
vec3 orb_hue(vec4 a) {
    vec4 w = pow(a + 1e-6, vec4(4.0));
    w /= w.x + w.y + w.z + w.w;
    return w.x * hue(C_RED) + w.y * hue(C_ORANGE) + w.z * hue(C_GREEN) + w.w * hue(C_CURSOR);
}
vec3 orbs(vec2 p) {
    vec4 a = orb_terms(p);
    return a.x * hue(C_RED) + a.y * hue(C_ORANGE) + a.z * hue(C_GREEN) + a.w * hue(C_CURSOR);
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();

    // halftone screen: square lattice rotated 30 degrees, pitch 1/72 of the height
    const float PITCH = 1.0 / 72.0;
    const float CA = 0.8660254, SA = 0.5;
    mat2 rot = mat2(CA, SA, -SA, CA);
    vec2 q = (rot * uv) / PITCH;
    vec2 cell = floor(q) + 0.5;
    vec2 center = transpose(rot) * (cell * PITCH);   // dot center back in scene space
    vec4 a = orb_terms(center);
    float m = a.x + a.y + a.z + a.w;
    float r = 0.47 * PITCH * sqrt(clamp(m, 0.0, 1.0));
    float d = length(q - cell) * PITCH;
    float dotCov = 1.0 - smoothstep(r - 0.8 * px, r + 0.8 * px, d);
    vec3 col = orb_hue(a) * dotCov * 0.30 * smoothstep(0.03, 0.12, m);

    // a faint wash of the true glow behind the dots, for softness
    col += orbs(uv) * 0.014;
    return col;
}
