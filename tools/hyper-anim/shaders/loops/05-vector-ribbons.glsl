// 05 vector ribbons: oscilloscope traces. Three twisted ribbons, each drawn as
// a bundle of thin strands (front strands bright, back strands dim), flowing
// in ANSI red/orange, green and Hyper pink over a faint dotted graticule.

const int STRANDS = 12;

// Ribbon centre line and half-width. j selects the ribbon.
float ribbon_center(float x, int j) {
    if (j == 0) return 0.10 + 0.13 * sin(3.1 * x + cyc(1.0) + 0.4) + 0.04 * sin(7.3 * x - cyc(2.0) + 1.9);
    if (j == 1) return -0.13 + 0.11 * sin(2.4 * x - cyc(1.0) + 2.2) + 0.035 * sin(6.1 * x + cyc(2.0));
    return 0.01 + 0.18 * sin(1.7 * x + cyc(1.0) + 4.1) + 0.03 * sin(9.0 * x - cyc(3.0) + 0.7);
}
float ribbon_width(float x, int j) {
    if (j == 0) return 0.045 + 0.02 * sin(2.0 * x + cyc(1.0));
    if (j == 1) return 0.040 + 0.015 * sin(2.7 * x - cyc(1.0) + 1.0);
    return 0.022;
}
float ribbon_twist(float x, int j) {
    float tw = j == 0 ? 4.2 : (j == 1 ? 3.4 : 5.5);
    float k = j == 1 ? -1.0 : 1.0;
    return tw * x + cyc(k);
}
float strand_y(float x, int j, float theta) {
    return ribbon_center(x, j) + ribbon_width(x, j) * cos(theta + ribbon_twist(x, j));
}
vec3 ribbon_color(float x, int j) {
    if (j == 0) return mix(C_RED, C_ORANGE, 0.5 + 0.5 * sin(1.3 * x + cyc(1.0)));
    if (j == 1) return mix(C_GREEN, C_BRIGHT_GREEN, 0.3);
    return mix(C_CURSOR, C_MAGENTA, 0.3);
}

vec3 graticule(vec2 uv, float px) {
    // 10 x 8 major divisions inside a frame, dotted; centre axes with ticks
    const vec2 HALF = vec2(0.74, 0.44);
    vec2 div = HALF * 2.0 / vec2(10.0, 8.0);
    if (abs(uv.x) > HALF.x + 2.0 * px || abs(uv.y) > HALF.y + 2.0 * px) return vec3(0.0);
    vec2 g = (uv + HALF) / div;
    vec2 dl = abs(fract(g + 0.5) - 0.5) * div;     // distance to nearest major line
    float dotsAlongX = abs(fract(uv.x / (div.x / 5.0) + 0.5) - 0.5) * div.x / 5.0;
    float dotsAlongY = abs(fract(uv.y / (div.y / 5.0) + 0.5) - 0.5) * div.y / 5.0;
    float r = 0.9 * P12;
    float vdots = (1.0 - smoothstep(r - px, r + px, length(vec2(dl.x, dotsAlongY))));
    float hdots = (1.0 - smoothstep(r - px, r + px, length(vec2(dotsAlongX, dl.y))));
    // short ticks across the centre axes at every minor division
    float axes = aa_line(dotsAlongX, 0.5 * P12) * step(abs(uv.y), 0.007)
               + aa_line(dotsAlongY, 0.5 * P12) * step(abs(uv.x), 0.007);
    float frame = max(aa_line(abs(uv.x) - HALF.x, 0.5 * P12) * step(abs(uv.y), HALF.y),
                      aa_line(abs(uv.y) - HALF.y, 0.5 * P12) * step(abs(uv.x), HALF.x));
    return C_BORDER * (0.9 * max(vdots, hdots) + 0.5 * axes + 0.6 * frame);
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();
    vec3 col = graticule(uv, px);
    float edge = smoothstep(0.8, 0.62, abs(uv.x));
    const float HW = 0.0011;  // strand half-width (scene units)
    for (int j = 0; j < 3; j++) {
        // skip ribbons that cannot reach this pixel
        float cy = ribbon_center(uv.x, j);
        if (abs(uv.y - cy) > ribbon_width(uv.x, j) + 0.02) continue;
        vec3 rc = ribbon_color(uv.x, j);
        float gain = j == 2 ? 0.55 : 0.75;
        for (int i = 0; i < STRANDS; i++) {
            float theta = TAU * float(i) / float(STRANDS);
            float y = strand_y(uv.x, j, theta);
            float e = 0.002;
            float slope = (strand_y(uv.x + e, j, theta) - strand_y(uv.x - e, j, theta)) / (2.0 * e);
            float d = (uv.y - y) / sqrt(1.0 + slope * slope);
            float front = 0.5 + 0.5 * sin(theta + ribbon_twist(uv.x, j));
            float b = mix(0.18, 1.0, front * front);
            col += rc * gain * b * (aa_line(d, HW) + 0.25 * gauss(d, 3.0 * P12));
        }
    }
    return col * mix(0.35, 1.0, edge);
}
