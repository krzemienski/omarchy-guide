// 03 phosphor rain: sparse columns of 5x7 dot-matrix glyphs (generated, not a
// font) lit by slow falling drops: green phosphor trails with red, orange or
// rare pink heads, a heavy fade, and CRT bloom from the post pass. Glyph swaps
// crossfade, so nothing flickers hard.

uniform uvec2 uGlyphs[64];

const float ROWS = 34.0;       // glyph rows on screen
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

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();
    float ch = 1.0 / ROWS;
    float cw = ch * 0.72;
    vec2 unit = vec2(cw / 6.0, ch / 8.0);

    vec2 g = vec2((uv.x + 0.8) / cw, (0.5 - uv.y) / ch);   // x right, y down
    int col = int(floor(g.x));
    int row = int(floor(g.y));
    vec2 f = fract(g);

    float lit = 0.0;
    vec3 tint = vec3(0.0);
    for (int k = 0; k < 2; k++) {
        vec3 h = hash3(ivec2(col * 2 + k, 911));
        float density = k == 0 ? 0.40 : 0.13;
        if (h.x > density) continue;
        float speed = float(1 + int(h.y * 2.0));          // 1 or 2 passes per loop
        float L = 7.0 + 15.0 * fract(h.z * 7.13);          // trail length in rows
        float travel = ROWS + L + 4.0;
        float head = -2.0 + fract(h.z + wrap(speed)) * travel;
        float dist = head - (float(row) + 0.5);            // rows behind the head
        if (dist < -1.0 || dist > L) continue;
        float trail = smoothstep(-0.7, 0.35, dist) * pow(clamp(1.0 - dist / L, 0.0, 1.0), 2.4);
        float hw = exp(-pow((dist - 0.15) / 0.75, 2.0));   // soft head, spans ~2 cells
        float pick = fract(h.y * 13.7 + h.z * 3.1);
        vec3 headCol = pick < 0.45 ? C_ORANGE : (pick < 0.88 ? C_BRIGHT_RED : C_CURSOR);
        vec3 trailCol = mix(C_GREEN, C_BRIGHT_GREEN, 0.55 * trail);
        vec3 c = mix(trailCol, headCol * 1.6, hw);
        float b = trail * 0.9 + hw * 0.8;
        if (b > lit) { lit = b; tint = c; }
    }
    if (lit <= 0.0) return vec3(0.0);

    // glyph identity changes GLYPH_EPOCHS times per loop, crossfaded
    float e = float(GLYPH_EPOCHS) * wrap(1.0) + float(GLYPH_EPOCHS) * hash1(ivec3(col, row, 3));
    int ei = int(floor(e));
    int ga = int(hash1(ivec3(col, row, imod(ei, GLYPH_EPOCHS))) * 64.0);
    int gb = int(hash1(ivec3(col, row, imod(ei + 1, GLYPH_EPOCHS))) * 64.0);
    float xf = smoothstep(0.82, 1.0, fract(e));
    float cov = mix(glyph_cov(ga, f, unit, px), glyph_cov(gb, f, unit, px), xf);

    vec3 color = tint * lit * cov * 0.85;
    float scan = 0.5 + 0.5 * cos(TAU * fc.y / (uRes.y / 300.0));
    return color * (1.0 - 0.12 * scan);
}
