// 04 prompt pulse: a faint prompt "~ ❯" and a large block cursor breathing in
// Hyper's pink, a thin underline whose color walks red -> orange -> green ->
// pink, and a terminal cell lattice that only shows where the cursor's glow
// reaches.

uniform sampler2D uPrompt;
uniform vec4 uPromptPx;   // text width, height, cell width, ascent (pixels)

vec3 scene(vec2 fc) {
    vec2 img = vec2(fc.x, uRes.y - fc.y);           // image pixels, origin top-left
    float tw = uPromptPx.x, th = uPromptPx.y, cell = uPromptPx.z;
    float groupW = tw + cell;
    vec2 o = floor(vec2(0.5 * (uRes.x - groupW) - 0.05 * uRes.x, 0.47 * uRes.y - 0.5 * th));
    vec2 p = img - o;                                // relative to the text's top-left
    float S = uRes.y / 1200.0;                       // 1200p pixel scale
    vec3 col = vec3(0.0);

    // breathing: 4 slow breaths per loop
    float breath = 0.5 - 0.5 * cos(cyc(4.0));
    float glowI = mix(0.38, 1.0, breath);

    // cursor block: one cell wide, one line tall, pixel-aligned
    vec2 cmin = vec2(tw, 0.0), cmax = vec2(tw + cell, th);
    vec2 cc = 0.5 * (cmin + cmax);
    float inCursor = step(cmin.x, p.x) * step(p.x, cmax.x) * step(cmin.y, p.y) * step(p.y, cmax.y);
    float scan = 0.5 + 0.5 * cos(TAU * img.y / (uRes.y / 300.0));
    col += C_CURSOR * A_CURSOR * glowI * inCursor * (1.0 - 0.18 * scan) * 0.95;

    // prompt text, faint: "~" in gray, "❯" in terminal green
    if (p.x >= 0.0 && p.y >= 0.0 && p.x < tw && p.y < th) {
        float a = texelFetch(uPrompt, ivec2(int(p.x), int(th) - 1 - int(p.y)), 0).r;
        int ci = int(floor(p.x / cell));
        vec3 tc = ci == 2 ? C_CURSOR_GREEN * 0.30 : C_BRIGHT_BLACK * 0.55;
        col += tc * a;
    }

    // underline: below the line, wider than the text, color walks along it
    float uy = th + 0.16 * th;
    float uThick = max(2.0, 3.0 * S);
    float x0 = -0.6 * cell, x1 = groupW + 3.0 * cell;
    float along = clamp((p.x - x0) / (x1 - x0), 0.0, 1.0);
    float inLine = (1.0 - smoothstep(0.5 * uThick - 0.75, 0.5 * uThick + 0.75, abs(p.y - uy)))
                 * smoothstep(x0, x0 + 1.5 * cell, p.x) * smoothstep(x1, x1 - 1.5 * cell, p.x);
    col += hot_cycle(wrap(1.0) + 0.35 * along) * 0.55 * inLine;

    // cell lattice dots, lit only inside the cursor's glow radius
    vec2 lat = p / vec2(cell, th);
    vec2 nearest = floor(lat + 0.5) * vec2(cell, th);
    float dd = length(p - nearest);
    float latDot = 1.0 - smoothstep(1.1 * S, 1.9 * S, dd);
    float reach = halo(length(nearest - cc) / uRes.y, 0.16);
    col += mix(C_CURSOR, C_BRIGHT_BLACK, 0.35) * latDot * reach * 0.22 * mix(0.6, 1.0, breath);

    // a soft pool of light around the cursor (bloom adds the rest)
    col += C_CURSOR * 0.012 * glowI * halo(length(p - cc) / uRes.y, 0.12);
    return col;
}
