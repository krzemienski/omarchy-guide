// 03 glyph warp: streams of dot-matrix glyphs (generated, not a font) flying out
// of a dark centre past the viewer, in Hyper pink with white-hot and orange heads.
// Columns are directions, rows are steps of log radius, so glyphs grow and speed
// up as they come closer. Every stream makes a whole number of passes per loop.

uniform uvec2 uGlyphs[64];

const int GLYPH_EPOCHS = 8;    // glyph changes per cell per loop

float glyph_bit(int g, int col, int row) {
    int bit = row * 5 + col;
    uvec2 w = uGlyphs[g];
    uint word = bit < 32 ? w.x : w.y;
    int b = bit < 32 ? bit : bit - 32;
    return float((word >> uint(b)) & 1u);
}

// Coverage of glyph g's dots at local cell coords f (x right, y down, 0..1).
float glyph_cov(int g, vec2 f, vec2 unit, float px) {
    vec2 l = vec2(f.x * 6.0 - 0.5, f.y * 8.0 - 0.5);
    ivec2 dc = ivec2(floor(l));
    if (dc.x < 0 || dc.x > 4 || dc.y < 0 || dc.y > 6) return 0.0;
    float d = length((fract(l) - 0.5) * unit);
    float r = 0.40 * unit.y;
    return glyph_bit(g, dc.x, dc.y) * (1.0 - smoothstep(r - 0.7 * px, r + 0.7 * px, d));
}

const float COLS = 84.0;       // directions around the centre
const float R0 = 0.035;        // radius of row 0

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc) - vec2(0.0, 0.02);
    float r = max(length(uv), 1e-4);
    float cw = TAU / COLS;                 // cell width in radians
    float ch = cw / 0.72;                  // cell height in log radius, same shape as on a flat screen
    float ang = atan(uv.x, uv.y) + 0.16 * sin(cyc(1.0));   // a slow sway, so the loop closes
    vec2 g = vec2(ang / cw, log(r / R0) / ch);
    int col = imod(int(floor(g.x)), int(COLS));
    int row = int(floor(g.y));
    if (row < 0) return vec3(0.0);
    vec2 f = fract(g);
    f.y = 1.0 - f.y;                       // glyph tops point away from the viewer
    vec2 unit = vec2(cw / 6.0, ch / 8.0);
    float px = px_size() / r;

    float rows = log(1.05 / R0) / ch;
    float lit = 0.0;
    vec3 tint = vec3(0.0);
    for (int k = 0; k < 2; k++) {
        vec3 h = hash3(ivec2(col * 2 + k, 4211));
        if (h.x > (k == 0 ? 0.46 : 0.16)) continue;
        float speed = float(1 + int(h.y * 3.0));           // 1 to 3 passes per loop
        float L = 6.0 + 9.0 * fract(h.z * 7.13);
        float travel = rows + L + 3.0;
        float head = -1.0 + fract(h.z + wrap(speed)) * travel;
        float dist = head - (float(row) + 0.5);
        if (dist < -1.0 || dist > L) continue;
        float trail = smoothstep(-0.7, 0.35, dist) * pow(clamp(1.0 - dist / L, 0.0, 1.0), 1.9);
        float hw = exp(-pow((dist - 0.15) / 0.75, 2.0));
        float pick = fract(h.y * 13.7 + h.z * 3.1);
        vec3 headCol = pick < 0.6 ? mix(C_BRIGHT_WHITE, C_BRIGHT_MAGENTA, 0.5) : C_ORANGE;
        vec3 trailCol = mix(C_MAGENTA * 0.55, C_CURSOR, trail);
        vec3 c = mix(trailCol, headCol * 1.05, hw);
        float b = trail * 0.95 + hw * 0.7;
        if (b > lit) { lit = b; tint = c; }
    }
    if (lit <= 0.0) return vec3(0.0);

    float e = float(GLYPH_EPOCHS) * wrap(1.0) + float(GLYPH_EPOCHS) * hash1(ivec3(col, row, 3));
    int ei = int(floor(e));
    int ga = int(hash1(ivec3(col, row, imod(ei, GLYPH_EPOCHS))) * 64.0);
    int gb = int(hash1(ivec3(col, row, imod(ei + 1, GLYPH_EPOCHS))) * 64.0);
    float cov = mix(glyph_cov(ga, f, unit, px), glyph_cov(gb, f, unit, px), smoothstep(0.82, 1.0, fract(e)));
    float depth = smoothstep(R0, 0.42, r);                 // the far end stays dark
    return tint * lit * cov * mix(0.12, 0.85, depth);
}
