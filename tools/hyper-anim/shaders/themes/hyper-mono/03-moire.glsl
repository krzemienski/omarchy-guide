// hyper-mono 03 moire: two sets of hairline circles whose centres circle each other.
// Where the lines fall together large slow figures appear that neither set holds.

float rings(vec2 p, float pitch, float w) {
    float r = length(p) / pitch;
    float d = abs(fract(r) - 0.5) * pitch;
    return aa_line(d, w * P12);
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float a = cyc(1.0);
    vec2 o = 0.085 * vec2(cos(a), 0.7 * sin(a));
    const float PITCH = 0.0125;
    float A = rings(uv - o, PITCH, 1.5);
    float B = rings(uv + o, PITCH, 1.5);
    float both = A * B;
    float phase = (length(uv - o) - length(uv + o)) / PITCH;       // the slow figure, smooth
    float fig = pow(0.5 + 0.5 * cos(TAU * phase), 3.0);
    float env = exp(-dot(uv, uv) * 2.0);
    vec3 col = C_SECOND * 0.035 * max(A, B) * env;
    col += C_ACCENT * both * (0.08 + 0.55 * fig) * env;
    return col;
}
