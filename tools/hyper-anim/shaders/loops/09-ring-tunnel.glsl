// 09 ring tunnel: a very dim hexagonal tunnel. Dashed hexagon rings drift
// toward the viewer (deep red far inside, Hyper pink near), with faint spokes
// at the corners. The whole tunnel turns 60 degrees per loop, which a hexagon
// maps onto itself, so the loop is exact. Ring dash patterns repeat every
// RING_PASS rings for the same reason.

const float RING_PASS = 3.0;   // rings that pass per loop (integer)
const float SPACING = 7.0;     // rings per unit of depth

float hex_radius(vec2 p) {     // flat-topped hexagon "radius"
    p = abs(p);
    return max(p.x * 0.8660254 + p.y * 0.5, p.y);
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();
    float a = TAU / 6.0 * wrap(1.0);
    vec2 p = mat2(cos(a), sin(a), -sin(a), cos(a)) * uv;

    float r = hex_radius(p);
    float z = 0.085 / max(r, 1e-4);                  // depth
    float zc = z * SPACING + RING_PASS * wrap(1.0);     // ring coordinate, scrolls toward us
    float ring = aa_grid(zc, mix(1.0, 2.2, smoothstep(0.05, 0.5, r)));

    // dash pattern per ring, periodic in the ring index (mod RING_PASS)
    int ridx = int(floor(zc + 0.5));
    int rk = imod(ridx, int(RING_PASS));
    float ang = atan(p.y, p.x);
    float seg = fract(ang / TAU * 6.0 * float(1 + rk % 3) + hash1(rk * 31 + 7));
    float dash = smoothstep(0.0, 0.02, seg) * smoothstep(0.78, 0.76, seg);
    dash = mix(1.0, dash, step(0.5, hash1(rk * 31 + 11)) * 0.9);

    float near = smoothstep(0.04, 0.55, r);           // 0 deep inside, 1 near the viewer
    float fog = smoothstep(0.015, 0.12, r);           // the vanishing point stays black
    float rim = smoothstep(1.0, 0.62, r);             // rings leave before the corners
    vec3 rc = mix(C_RED, C_CURSOR, near);
    float beat = rk == 0 ? 1.6 : 1.0;                 // one brighter ring travels through
    vec3 col = rc * ring * dash * fog * rim * (0.20 + 0.25 * near) * beat;

    // spokes along the six corners (at 0, 60, 120, ... degrees in tunnel space)
    float corner = mod(ang, PI / 3.0);
    float cd = length(uv) * sin(min(corner, PI / 3.0 - corner));
    col += C_RED * 0.10 * aa_line(cd, 0.5 * P12) * fog * rim * smoothstep(0.03, 0.3, r);
    return col;
}
