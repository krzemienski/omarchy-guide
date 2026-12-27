// hyper-mono 02 dot sphere: a globe of white points turning once per loop, seen
// through to the far side, with bands of brighter points washing over it.

vec3 shell(vec2 uv, float R, float side) {
    float r2 = dot(uv, uv);
    if (r2 >= R * R) return vec3(0.0);
    vec3 n = vec3(uv, side * sqrt(R * R - r2)) / R;
    float t = 0.42;
    n.yz = mat2(cos(t), sin(t), -sin(t), cos(t)) * n.yz;
    const float ROWS = 46.0;
    float lat = asin(clamp(n.y, -1.0, 1.0));
    float row = floor(lat / PI * ROWS) + 0.5;
    float la = row * PI / ROWS;
    float count = max(floor(cos(la) * 2.0 * ROWS + 0.5), 3.0);
    float lon = atan(n.x, n.z) + cyc(1.0);
    float ci = floor(lon / TAU * count) + 0.5;
    float lo = ci / count * TAU;
    // the dot on the sphere, compared in 3D so it lies flat on the surface
    vec3 q = vec3(cos(la) * sin(lo), sin(la), cos(la) * cos(lo));
    vec3 m = vec3(cos(lat) * sin(lon), n.y, cos(lat) * cos(lon));
    float d = length(m - q);
    float band = pnoise3(vec3(q.xy * 1.9 + q.z, uPhase * 4.0), 4);
    float lit = smoothstep(-0.05, 0.55, band);
    float size = mix(0.0065, 0.0165, lit);
    float soft = 0.75 * px_size() / R / max(abs(sqrt(1.0 - r2 / (R * R))), 0.12);
    float dot_ = 1.0 - smoothstep(size - soft, size + soft, d);
    float rim = 1.0 - abs(sqrt(1.0 - r2 / (R * R)));
    vec3 tint = mix(C_SECOND, C_ACCENT, lit);
    return tint * dot_ * (side > 0.0 ? 0.20 + 0.95 * lit : 0.055 + 0.16 * lit) * (1.0 - 0.55 * rim);
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    const float R = 0.40;
    vec3 col = shell(uv, R, 1.0) + shell(uv, R, -1.0);
    float r = length(uv);
    col += C_SECOND * 0.05 * exp(-abs(r - R) / 0.012);
    // one thin orbit with a single bright satellite
    float a = 0.32;
    vec2 p = mat2(cos(a), sin(a), -sin(a), cos(a)) * uv;
    vec2 e = vec2(p.x, p.y / 0.22);
    float re = length(e);
    float d = abs(re - 0.60) / max(length(vec2(dFdx(re), dFdy(re))), 1e-6) * px_size();
    bool hidden = r < R && p.y > 0.0;
    col += hidden ? vec3(0.0) : C_SECOND * 0.13 * aa_line(d, 0.6 * P12);
    vec2 s = 0.60 * vec2(cos(cyc(2.0)), 0.22 * sin(cyc(2.0)));
    float ds = length(p - s);
    if (!(length(s) < R && s.y > 0.0)) col += C_ACCENT * (gauss(ds, 3.0 * P12) + 0.10 * halo(ds, 0.008));
    return col;
}
