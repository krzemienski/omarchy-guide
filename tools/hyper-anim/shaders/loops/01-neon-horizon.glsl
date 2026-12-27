// 01 neon horizon: a green perspective grid scrolling toward a striped
// red-to-orange sun, vector ridges at the sides, a few stars, faint scanlines.

const float HZ = -0.07;          // horizon height
const float GRID_SCROLL = 8.0;   // grid lines that pass per loop (integer)

// Static mountain ridge height above the horizon; open in the middle for the sun.
float ridge(float x) {
    float s = x * 6.0 + 11.0;
    int i = int(floor(s));
    float f = fract(s);
    float h = mix(hash1(i * 7 + 3), hash1((i + 1) * 7 + 3), f);
    float s2 = x * 17.0 + 5.0;
    int j = int(floor(s2));
    float f2 = fract(s2);
    h = 0.7 * h + 0.3 * mix(hash1(j * 13 + 5), hash1((j + 1) * 13 + 5), f2);
    return h * 0.10 * smoothstep(0.24, 0.62, abs(x));
}

vec3 sky(vec2 uv, float px) {
    vec3 col = vec3(0.0);
    float a = uv.y - HZ;

    // sparse stars, crisp, twinkling slowly with integer cycles
    vec2 g = uv * 60.0;
    ivec2 c = ivec2(floor(g));
    vec3 h = hash3(c + ivec2(31, 7));
    if (h.x > 0.955) {
        vec2 sp = (vec2(c) + 0.2 + 0.6 * h.yz) / 60.0;
        float d = length(uv - sp);
        float tw = 0.7 + 0.3 * sin(cyc(float(1 + int(h.y * 3.0))) + TAU * h.z * 6.0);
        vec3 sc = h.y > 0.82 ? C_ORANGE : (h.y > 0.74 ? C_CURSOR : C_WHITE);
        col += sc * 0.30 * tw * (1.0 - smoothstep(1.3 * P12 - 0.6 * px, 1.3 * P12 + 0.6 * px, d)) * smoothstep(0.03, 0.18, a);
    }

    // the sun: red at the bottom to orange at the top, sliced by drifting gaps
    vec2 sc = vec2(0.0, HZ + 0.12);
    const float R = 0.235;
    float d = length(uv - sc);
    float t = clamp((uv.y - (sc.y - R)) / (2.0 * R), 0.0, 1.0);
    vec3 sun = mix(C_RED, C_ORANGE, smoothstep(0.12, 0.92, t));
    sun = mix(sun, C_BRIGHT_YELLOW, 0.22 * smoothstep(0.82, 1.0, t));
    float below = clamp((sc.y + 0.3 * R - uv.y) / (1.3 * R), 0.0, 1.0);
    float s = below * 7.0 - wrap(2.0);  // gaps slide downward, 2 per loop
    float fw = 7.0 / (1.3 * R) * px;       // analytic d(s)/d(pixel); no derivatives in branches
    float gw = 0.5 * mix(0.05, 0.62, below);
    float gap = (1.0 - smoothstep(gw - fw, gw + fw, abs(fract(s) - 0.5))) * step(1e-4, below);
    float disc = 1.0 - smoothstep(R - px, R + px, d);
    float breathe = 0.92 + 0.08 * sin(cyc(2.0));
    col += sun * disc * (1.0 - gap) * 0.62 * breathe;
    // thin crisp rim and a short corona outside the disc
    col += sun * 0.22 * gauss(d - R, 1.2 * P12);
    col += sun * 0.10 * halo(max(d - R, 0.0), 0.035) * (1.0 - disc) * breathe;
    return col;
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();
    vec3 col = vec3(0.0);

    // floor coordinates are computed everywhere so derivatives stay defined
    float dy = max(HZ - uv.y, 1e-4);
    float z = 0.5 / dy;
    float gx = uv.x * z * 6.0;
    float gz = z * 6.0 + wrap(GRID_SCROLL);
    float wpx = mix(1.1, 2.4, smoothstep(0.0, 0.45, dy));
    float lx = aa_grid(gx, wpx);
    float lz = aa_grid(gz, wpx);
    float dens = 1.0 - smoothstep(0.18, 0.45, max(fwidth(gz), fwidth(gx) * 0.5));

    if (uv.y >= HZ) {
        col = sky(uv, px);
        // ridges: black bodies with a dim pink edge, occluding sun and stars
        float h = ridge(uv.x);
        float slope = (ridge(uv.x + px) - ridge(uv.x - px)) / (2.0 * px);
        float dist = (uv.y - HZ - h) / sqrt(1.0 + slope * slope);
        float inside = 1.0 - smoothstep(-0.5 * px, 0.5 * px, dist);
        col *= 1.0 - inside;
        float edge = aa_line(dist, 0.6 * P12) * step(0.004, h);
        col += mix(C_CURSOR, C_RED, 0.4) * 0.22 * edge;
        // two inner wire lines that follow the ridge at 1/3 and 2/3 height, very dim
        float inner = aa_line(uv.y - HZ - h / 3.0, 0.5 * P12) + aa_line(uv.y - HZ - 2.0 * h / 3.0, 0.5 * P12);
        col += C_RED * 0.07 * inner * inside * step(0.015, h);
    } else {
        float fog = smoothstep(0.0, 0.2, dy);
        vec3 lineCol = mix(C_GREEN, C_BRIGHT_GREEN, 0.25);
        col += lineCol * max(lx, lz) * 0.45 * fog * dens;
        // the sun's reflection: a faint striped streak on the floor
        float streak = gauss(uv.x, 0.09 + dy * 0.25) * exp(-dy / 0.09);
        col += mix(C_RED, C_ORANGE, 0.5) * 0.08 * streak * (0.6 + 0.4 * lz);
    }

    // horizon line and a narrow warm haze on both sides of it
    float hd = uv.y - HZ;
    col += mix(C_ORANGE, C_CURSOR, 0.35) * (0.45 * aa_line(hd, 0.7 * P12) + 0.06 * exp(-abs(hd) / 0.012));

    // faint scanlines: period of 1/300 of the height
    float scan = 0.5 + 0.5 * cos(TAU * fc.y / (uRes.y / 300.0));
    col *= 1.0 - 0.16 * scan;
    return col;
}
