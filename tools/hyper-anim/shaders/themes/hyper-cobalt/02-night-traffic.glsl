// hyper-cobalt 02 night traffic: a city from the air. Dim blue streets run to the
// horizon; amber lights stream one way, blue-white lights the other.

const int REP = 12;   // the lights repeat every REP places, and a loop moves them by whole repeats

float lights(float along, float street, float dir, float speed) {
    float s = along * 3.2 - dir * wrap(speed) * float(REP);
    int id = int(floor(s));
    float f = fract(s) - 0.5;
    float on = step(0.52, hash1(ivec3(imod(id, REP), int(street), dir > 0.0 ? 5 : 9)));
    float tail = exp(-max(0.0, -f * dir) * 9.0) * step(f * dir, 0.05);   // a short trail behind
    return on * tail;
}

vec3 street_set(vec2 q, float across, float along, float salt, float haze) {
    float id = floor(across + 0.5);
    float d = across - id;
    float w = fwidth(across);
    bool avenue = imod(int(id), 3) == 0;
    float line = 1.0 - smoothstep(0.0, max(1.5 * w, 0.030), abs(d));
    vec3 c = C_ACCENT * line * (avenue ? 0.075 : 0.022);
    float lane = avenue ? 0.045 : 0.028;
    float lw = max(0.9 * w, 0.013);
    float speed = avenue ? 2.0 : 1.0;
    float on = avenue ? 1.0 : 0.45;
    float a = gauss(d - lane, lw) * lights(along, id * 7.0 + salt, 1.0, speed);
    float b = gauss(d + lane, lw) * lights(along + 0.17, id * 7.0 + salt, -1.0, speed);
    c += on * (C_SECOND * a * 1.7 + mix(C_ACCENT, C_BRIGHT_WHITE, 0.45) * b * 1.2);
    return c * haze;
}

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float hor = 0.44;
    float depth = 0.62 / max(hor - uv.y, 0.012);                  // a ground plane under the horizon
    vec2 g = vec2(uv.x * depth, depth);
    float a = 0.46;
    vec2 q = mat2(cos(a), sin(a), -sin(a), cos(a)) * g * 2.3;
    float haze = exp(-max(depth - 0.7, 0.0) * 0.42) * step(uv.y, hor - 0.012);
    vec3 col = street_set(q, q.x, q.y, 1.0, haze) + street_set(q, q.y, q.x, 40.0, haze);
    // a few lit windows inside the blocks
    vec2 w = q * 7.0;
    ivec2 wi = ivec2(floor(w));
    vec2 wf = fract(w) - 0.5;
    float h = hash1(wi);
    float win = step(0.86, h) * (1.0 - smoothstep(0.10, 0.22, max(abs(wf.x), abs(wf.y))));
    float blink = 0.6 + 0.4 * sin(cyc(1.0) + h * 400.0);
    col += mix(C_ACCENT, C_SECOND, step(0.96, h)) * win * blink * 0.10 * haze * exp(-fwidth(w.x) * 2.0);
    return col + C_ACCENT * 0.020 * exp(-abs(uv.y - hor) / 0.07);
}
