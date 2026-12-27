// hyper-crimson 01 eclipse: a black sun. Red streamers breathe out from behind it,
// a steel-white bead of light travels once round the rim.

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    const float R = 0.205;
    float r = length(uv);
    vec2 dir = uv / max(r, 1e-5);
    float th = atan(uv.y, uv.x);
    float o = max(r - R, 0.0);
    // streamers: noise over the direction (so there is no seam) and a little over the radius
    float n1 = pnoise3(vec3(dir * 2.2 + o * 0.8, uPhase * 3.0), 3);
    float n2 = pnoise3(vec3(dir * 7.0 - dir * o * 2.5 + 20.0, uPhase * 5.0), 5);
    float n3 = pnoise3(vec3(dir * 21.0 + 40.0, uPhase * 4.0), 4);
    float reach = 0.075 * (1.0 + 0.9 * n1 + 0.45 * n2);
    float ray = exp(-o / max(reach, 0.012)) * (0.65 + 0.35 * n3 + 0.25 * n2);
    float out_ = smoothstep(R - 0.0012, R + 0.0012, r);
    vec3 col = C_ACCENT * max(ray, 0.0) * 0.50 * out_;
    col += C_ACCENT * 0.045 * exp(-o / 0.22) * out_ * (1.0 + 0.6 * n1);
    // thin chromosphere, brighter near the bead
    float ba = -cyc(1.0) + 0.9;
    float da = abs(th - ba); da = min(mod(da, TAU), TAU - mod(da, TAU));
    float rim = gauss(r - R, 1.3 * P12);
    col += mix(C_ACCENT, C_SECOND, exp(-da * 1.6)) * rim * (0.40 + 1.3 * exp(-da * 2.4));
    // the bead, with a long flat flare
    vec2 b = R * vec2(cos(ba), sin(ba));
    vec2 e = uv - b;
    float bd = length(e);
    float flare = exp(-abs(dot(e, vec2(sin(ba), -cos(ba)))) / 0.09) * gauss(dot(e, vec2(cos(ba), sin(ba))), 0.9 * P12);
    col += mix(C_SECOND, C_BRIGHT_WHITE, 0.5) * (1.1 * gauss(bd, 5.0 * P12) + 0.14 * halo(bd, 0.013) + 0.45 * flare);
    return col;
}
