// hyper-phosphor 02 scope sweep: a radar turning once per loop over a polar
// graticule. Fixed contacts light up as the arm passes and fade like phosphor
// (green, a few warm). The arm's trail is a smooth falloff in angle behind it.

const vec2 SC = vec2(-0.02, -0.02);
const float SR = 0.48;

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();
    vec2 d = uv - SC;
    float r = length(d);
    float th = atan(d.y, d.x);
    float arm = cyc(1.0);
    vec3 col = vec3(0.0);

    // graticule: rings every quarter radius, a cross, ticks on the rim
    float rings = 0.0;
    for (int i = 1; i <= 4; i++) rings += aa_line(r - SR * 0.25 * float(i), (i == 4 ? 1.0 : 0.6) * P12);
    float cross = max(aa_line(d.x, 0.5 * P12), aa_line(d.y, 0.5 * P12)) * step(r, SR);
    float tickA = th * (72.0 / TAU);                      // a tick every 5 degrees
    float tk = abs(fract(tickA + 0.5) - 0.5) * r * TAU / 72.0;
    float big = step(0.5, fract(tickA / 6.0 + 0.001) + 0.0) * 0.0;
    float tick = (1.0 - smoothstep(0.6 * P12, 1.2 * P12, tk)) * step(SR - 0.018, r) * step(r, SR);
    col += C_GREEN * (0.10 * rings + 0.05 * cross + 0.22 * tick);

    // sweep: bright arm and a trail that falls off with angle behind it
    float behind = fract((arm - th) / TAU);               // 0 at the arm, 1 just ahead of it
    float inside = smoothstep(SR + 0.004, SR - 0.004, r);
    float trail = exp(-behind * 12.0) * inside;
    float armline = gauss(behind * TAU * r, 1.0 * P12 * 1.5) * inside;
    col += C_GREEN * (0.06 * trail) + C_BRIGHT_GREEN * 0.55 * armline;

    // contacts
    for (int i = 0; i < 13; i++) {
        vec3 h = hash3(ivec2(i, 91));
        float cr = SR * (0.18 + 0.78 * h.x);
        float ca = h.y * TAU;
        vec2 cp = SC + cr * vec2(cos(ca), sin(ca));
        float bd = fract((arm - ca) / TAU);                // time since the arm passed it
        float life = exp(-bd * 4.2);
        float dd = length(uv - cp);
        float dot_ = gauss(dd, 3.2 * P12) + 0.25 * halo(dd, 9.0 * P12) * 0.35;
        vec3 tint = h.z > 0.86 ? C_ORANGE : (h.z > 0.74 ? C_RED : (h.z > 0.45 ? C_BRIGHT_GREEN : C_SECOND));
        col += tint * dot_ * life * 0.75;
    }
    // far, dim outer ring marks and corner brackets keep the frame from looking empty
    vec2 a = abs(uv) - vec2(0.74, 0.46);
    col += C_GREEN * 0.07 * (aa_line(max(a.x, a.y) , 0.7 * P12) * step(-0.06, min(a.x, a.y)));
    return col;
}
