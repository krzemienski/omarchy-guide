// hyper-phosphor 03 signal ridges: forty-odd line profiles stacked front to back,
// each hiding the ones behind it. A profile is a few slow traveling waves plus
// periodic noise, tallest toward the middle. Height sets the color, from green
// at the foot to lime at the peaks. Per pixel only the five or so lines that can
// reach it are visited, front to back, and the first one whose curve is above the
// pixel decides what is seen.

const float NL = 32.0;
const float B0 = -0.42;
const float SP = 0.0275;
const float AMP = 0.13;

float prof(float x, float i) {
    float env = exp(-pow(x / 0.42, 2.0)) * (0.55 + 0.45 * sin(i * 0.7 + 1.0)) + 0.18 * exp(-pow((x - 0.43) / 0.16, 2.0));
    float n = 0.5 + 0.5 * pnoise3(vec3(x * 6.5 + i * 0.37, i * 0.21, uPhase * 3.0), 3);
    float wv = 0.5 + 0.5 * sin(x * 9.0 - cyc(2.0) + i * 0.45);
    return AMP * env * (0.15 + 0.85 * n * (0.55 + 0.45 * wv));
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float px = px_size();
    float edge = smoothstep(0.74, 0.5, abs(uv.x));
    if (edge <= 0.0) return vec3(0.0);
    float w = 0.9 * P12 * 1.4;
    float i0 = clamp(floor((uv.y - AMP - 2.0 * w - B0) / SP), 0.0, NL - 1.0);
    for (int k = 0; k < 8; k++) {
        float i = i0 + float(k);
        if (i > NL - 1.0) break;
        float b = B0 + i * SP;
        float h = prof(uv.x, i);
        float yc = b + h;
        if (uv.y <= yc + w) {
            float dy = uv.y - yc;
            float line = aa_line(dy, w);
            float t = h / AMP;
            float depth = 1.0 - 0.7 * i / NL;                 // far lines are dimmer
            vec3 c = mix(C_GREEN, mix(C_SECOND, C_BRIGHT_GREEN, 0.3), smoothstep(0.25, 0.9, t));
            vec3 glow = C_GREEN * 0.05 * exp(dy / 0.012);       // soft light spilling down the face
            return edge * depth * (c * (0.06 + 0.55 * t * t) * line + 0.3 * glow * step(dy, 0.0));
        }
    }
    return vec3(0.0);
}
