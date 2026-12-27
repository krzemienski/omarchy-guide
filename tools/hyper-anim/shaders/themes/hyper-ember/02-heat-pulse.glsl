// hyper-ember 02 heat pulse: thin rings spread from a point below the screen,
// each one wobbling like air over coals. The rings move three spacings per loop, so frame N equals frame 0. A coal glow rests along the bottom edge.

vec3 rings(vec2 uv, vec2 c, float spacing, float k, float reach, vec3 near, vec3 far, float amp) {
    float wob = 0.012 * pnoise3(vec3((uv - c) * 4.0, uPhase * 2.0), 2)
              + 0.006 * pnoise3(vec3((uv - c) * 11.0 + 7.0, uPhase * 3.0), 3);
    float r = length(uv - c) + wob;
    float q = r / spacing - wrap(k);                 // k whole rings per loop, exact at the wrap
    float d = (abs(fract(q + 0.5) - 0.5)) * spacing;   // distance to the nearest ring
    float ang = atan(uv.y - c.y, uv.x - c.x);
    // rings are broken into arcs by a mask that stays put while the rings move through it
    float arc = smoothstep(-0.1, 0.35, pnoise3(vec3(cos(ang) * 1.6, sin(ang) * 1.6, r * 5.0), 1) + 0.15);
    float line = gauss(d, 1.1 * P12 * 1.5) + 0.35 * gauss(d, 7.0 * P12);
    float fade = exp(-r / reach) * smoothstep(0.05, 0.3, r);
    vec3 tint = mix(near, far, smoothstep(0.1, 1.2, r));
    return tint * line * arc * fade * amp;
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    vec3 col = vec3(0.0);
    col += rings(uv, vec2(0.42, -0.78), 0.13, 3.0, 0.45, C_BRIGHT_YELLOW * 0.5 + C_ORANGE * 0.5, C_RED, 0.55);
    // coal glow along the bottom: low, slow flicker built from periodic noise
    float fl = 0.6 + 0.4 * pnoise3(vec3(uv.x * 3.0, 2.0, uPhase * 2.0), 2);
    float edge = exp(-(uv.y + 0.5) / 0.09);
    col += mix(C_RED, C_ORANGE, 0.35 * fl) * 0.05 * edge * fl;
    col += C_RED * 0.006 * exp(-(uv.y + 0.5) / 0.35);
    return col;
}
