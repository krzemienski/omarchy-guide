// Shared helpers for every hyper-black loop.
//
// Loop contract: time enters a scene ONLY through uPhase in [0, 1], and only
// through functions with period 1 in uPhase: sin/cos(TAU * k * uPhase) with
// integer k, fract(x + k * uPhase) with integer k, or noise whose time lattice
// wraps (pnoise3 with an integer period). Frame N (uPhase == 1.0) therefore
// reproduces frame 0. uFrame (= frame index mod N) seeds per-frame grain only.

uniform vec2 uRes;     // output size in pixels
uniform float uPhase;  // frame / N
uniform int uFrame;    // frame mod N

const float TAU = 6.283185307179586;
const float PI = 3.141592653589793;

// Resolution-independent scene coordinates: y in [-0.5, 0.5] (up), x in
// [-0.8, 0.8] at 16:10. One output pixel is PX scene units.
vec2 scene_uv(vec2 fc) { return (fc - 0.5 * uRes) / uRes.y; }
float px_size() { return 1.0 / uRes.y; }
// One 1200p pixel in scene units. Sizes and widths use P12 so a loop looks the
// same at any render size; px_size() is used only for anti-aliasing softness.
const float P12 = 1.0 / 1200.0;

// ---- integer hashing (Chris Wellons' lowbias32): exact and portable ----
uint hash_u(uint x) {
    x ^= x >> 16; x *= 0x7feb352du;
    x ^= x >> 15; x *= 0x846ca68bu;
    x ^= x >> 16;
    return x;
}
uint hash_u(ivec2 v) { return hash_u(uint(v.x) ^ hash_u(uint(v.y) + 0x9e3779b9u)); }
uint hash_u(ivec3 v) { return hash_u(uint(v.x) ^ hash_u(uint(v.y) ^ hash_u(uint(v.z) + 0x85ebca6bu))); }
float u01(uint h) { return float(h >> 8) * (1.0 / 16777216.0); }
float hash1(int a) { return u01(hash_u(uint(a) * 0x27d4eb2du + 0x165667b1u)); }
float hash1(ivec2 v) { return u01(hash_u(v)); }
float hash1(ivec3 v) { return u01(hash_u(v)); }
vec2 hash2(ivec2 v) { uint h = hash_u(v); return vec2(u01(h), u01(hash_u(h ^ 0x68e31da4u))); }
vec3 hash3(ivec2 v) {
    uint h = hash_u(v);
    uint h2 = hash_u(h ^ 0x68e31da4u);
    return vec3(u01(h), u01(h2), u01(hash_u(h2 ^ 0xb5297a4du)));
}

// Position within the cycle for k cycles per loop, in [0, 1). k must be an
// integer. fract() makes the wrap exact in floating point: at uPhase == 1.0,
// k * uPhase is an exact integer and wrap() returns 0, as at uPhase == 0, so
// frame N is bit-identical to frame 0. cyc(k) is the matching angle.
float wrap(float k) { return fract(k * uPhase); }
float cyc(float k) { return TAU * wrap(k); }

// Floor modulo that is defined for negative values (GLSL % is not).
int imod(int a, int b) { return a - b * int(floor(float(a) / float(b))); }

// ---- 3D gradient noise, periodic in z with an integer period ----
// pnoise3(p, P): z is the time axis; feed z = uPhase * P so the lattice wraps
// exactly once per loop. Returns roughly [-1, 1].
vec3 pgrad(ivec3 c, int P) {
    c.z = imod(c.z, P);
    uint h = hash_u(c);
    float z = u01(h) * 2.0 - 1.0;
    float a = u01(hash_u(h ^ 0x1b873593u)) * TAU;
    float r = sqrt(max(0.0, 1.0 - z * z));
    return vec3(r * cos(a), r * sin(a), z);
}
float pnoise3(vec3 p, int P) {
    ivec3 i = ivec3(floor(p));
    vec3 f = p - floor(p);
    vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float n000 = dot(pgrad(i + ivec3(0, 0, 0), P), f - vec3(0, 0, 0));
    float n100 = dot(pgrad(i + ivec3(1, 0, 0), P), f - vec3(1, 0, 0));
    float n010 = dot(pgrad(i + ivec3(0, 1, 0), P), f - vec3(0, 1, 0));
    float n110 = dot(pgrad(i + ivec3(1, 1, 0), P), f - vec3(1, 1, 0));
    float n001 = dot(pgrad(i + ivec3(0, 0, 1), P), f - vec3(0, 0, 1));
    float n101 = dot(pgrad(i + ivec3(1, 0, 1), P), f - vec3(1, 0, 1));
    float n011 = dot(pgrad(i + ivec3(0, 1, 1), P), f - vec3(0, 1, 1));
    float n111 = dot(pgrad(i + ivec3(1, 1, 1), P), f - vec3(1, 1, 1));
    float nx00 = mix(n000, n100, u.x), nx10 = mix(n010, n110, u.x);
    float nx01 = mix(n001, n101, u.x), nx11 = mix(n011, n111, u.x);
    return 1.4 * mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

// Fractal sum over space; every octave keeps the same integer time period, so
// the sum is periodic too. Octaves are rotated and offset to hide the lattice.
float pfbm(vec2 p, int P, int octaves) {
    float sum = 0.0, amp = 0.5, norm = 0.0;
    mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
    float z = uPhase * float(P);
    for (int o = 0; o < octaves; o++) {
        sum += amp * pnoise3(vec3(p, z), P);
        norm += amp;
        p = rot * p * 2.03 + vec2(17.13, -9.71);
        amp *= 0.5;
    }
    return sum / norm;
}

// ---- line and glow shapes (distances in scene units) ----
// Anti-aliased solid line of half-width w (scene units), ~1px soft edge.
float aa_line(float d, float w) {
    float px = px_size();
    return 1.0 - smoothstep(w - 0.75 * px, w + 0.75 * px, abs(d));
}
// Anti-aliased line on a coordinate whose screen-space derivative may vary
// (perspective grids, contours). widthPx is the line width in 1200p pixels.
float aa_grid(float coord, float widthPx) {
    float fw = max(fwidth(coord), 1e-6);
    float d = abs(fract(coord + 0.5) - 0.5) / fw;  // distance in output pixels
    float halfW = 0.5 * widthPx * (uRes.y / 1200.0);
    return 1.0 - smoothstep(halfW - 0.6, halfW + 0.6, d);
}
float gauss(float d, float s) { return exp(-0.5 * d * d / (s * s)); }
// Lorentzian-ish halo: soft, long tail, finite at 0.
float halo(float d, float r) { return r * r / (d * d + r * r); }

float luma709(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

// Smooth hue walk along the palette's hot colors, periodic in t (period 1):
// red -> orange -> green -> pink -> red.
vec3 hot_cycle(float t) {
    t = fract(t) * 4.0;
    vec3 a = C_RED, b = C_ORANGE, c = C_GREEN, d = C_CURSOR;
    if (t < 1.0) return mix(a, b, smoothstep(0.0, 1.0, t));
    if (t < 2.0) return mix(b, c, smoothstep(1.0, 2.0, t));
    if (t < 3.0) return mix(c, d, smoothstep(2.0, 3.0, t));
    return mix(d, a, smoothstep(3.0, 4.0, t));
}
