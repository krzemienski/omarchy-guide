// hyper-mono 01 tesseract: a four-dimensional cube turning through itself, drawn as
// thin white wire. Sixteen corners, thirty-two edges.

vec3 corner(int i) {                          // rotated in 4D, projected to 3D; z kept for depth
    vec4 v = vec4((i & 1) != 0 ? 1.0 : -1.0, (i & 2) != 0 ? 1.0 : -1.0, (i & 4) != 0 ? 1.0 : -1.0, (i & 8) != 0 ? 1.0 : -1.0);
    float a = cyc(1.0), b = cyc(1.0) + 0.6;
    v.xw = mat2(cos(a), sin(a), -sin(a), cos(a)) * v.xw;
    v.yz = mat2(cos(b), sin(b), -sin(b), cos(b)) * v.yz;
    float t = 0.45;
    v.xz = mat2(cos(t), sin(t), -sin(t), cos(t)) * v.xz;
    vec3 p = v.xyz * (1.65 / (3.1 - v.w));
    float e = 0.42;
    p.yz = mat2(cos(e), sin(e), -sin(e), cos(e)) * p.yz;
    return p;
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    vec3 P[16];
    for (int i = 0; i < 16; i++) {
        vec3 p = corner(i);
        P[i] = vec3(p.xy * (1.32 / (4.4 - p.z)), p.z);
    }
    vec3 col = vec3(0.0);
    for (int i = 0; i < 16; i++) {
        for (int b = 0; b < 4; b++) {
            int j = i ^ (1 << b);
            if (j < i) continue;
            vec2 ab = P[j].xy - P[i].xy;
            float h = clamp(dot(uv - P[i].xy, ab) / max(dot(ab, ab), 1e-9), 0.0, 1.0);
            float d = length(uv - P[i].xy - ab * h);
            float near = smoothstep(-2.0, 2.0, mix(P[i].z, P[j].z, h));
            float run = pow(0.5 + 0.5 * cos(TAU * (h - wrap(2.0) + hash1(i * 4 + b))), 30.0);
            vec3 tint = mix(C_SECOND, C_ACCENT, near);
            col = max(col, tint * (aa_line(d, mix(0.6, 1.7, near) * P12) * (mix(0.14, 0.70, near) + 0.6 * run)));
            col += tint * 0.022 * halo(d, 7.0 * P12) * (near + run);
        }
        float dd = length(uv - P[i].xy);
        col += C_ACCENT * gauss(dd, 2.6 * P12) * mix(0.25, 0.9, smoothstep(-2.0, 2.0, P[i].z));
    }
    return col;
}
