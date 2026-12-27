// hyper-violet 03 light knot: one closed line of light, a torus knot, turning once
// per loop in space, violet to cyan along its length, with pulses running through it.

const int STEPS = 190;

vec3 knot(float s) {
    float r = 0.66 + 0.27 * cos(3.0 * s);
    return vec3(r * cos(2.0 * s), r * sin(2.0 * s), 0.34 * sin(3.0 * s));
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float a = cyc(1.0), tilt = 0.55 + 0.18 * sin(cyc(1.0));
    mat3 ry = mat3(cos(a), 0.0, -sin(a), 0.0, 1.0, 0.0, sin(a), 0.0, cos(a));
    mat3 rx = mat3(1.0, 0.0, 0.0, 0.0, cos(tilt), sin(tilt), 0.0, -sin(tilt), cos(tilt));
    mat3 m = rx * ry;
    vec3 acc = vec3(0.0);
    vec3 q = m * knot(0.0);
    vec2 prev = q.xy * (0.98 / (2.6 - q.z));
    float glow = 0.0;
    vec3 glowTint = vec3(0.0);
    for (int i = 1; i <= STEPS; i++) {
        float u = float(i) / float(STEPS);
        q = m * knot(u * TAU);
        vec2 p = q.xy * (0.98 / (2.6 - q.z));
        vec2 ab = p - prev;
        float h = clamp(dot(uv - prev, ab) / max(dot(ab, ab), 1e-9), 0.0, 1.0);
        float d = length(uv - prev - ab * h);
        float uu = (float(i - 1) + h) / float(STEPS);
        float near = smoothstep(-1.0, 1.0, q.z);           // the near side is brighter and wider
        float mixv = 0.5 + 0.5 * cos(TAU * (uu * 2.0 + wrap(1.0)));
        vec3 c = mix(C_ACCENT, C_SECOND, mixv);
        float pulse = pow(0.5 + 0.5 * cos(TAU * (uu * 3.0 - wrap(4.0))), 14.0);
        float w = mix(0.7, 2.2, near) * P12;
        float line = aa_line(d, w) * mix(0.16, 0.75, near) * (0.6 + 1.1 * pulse);
        acc = max(acc, mix(c, C_BRIGHT_WHITE, 0.35 * pulse) * line);
        float gl = halo(d, 7.0 * P12) * mix(0.02, 0.10, near) * (0.5 + 1.6 * pulse);
        if (gl > glow) { glow = gl; glowTint = c; }
        prev = p;
    }
    return acc + glowTint * glow;
}
