// Post passes shared by every loop. The engine compiles this file once per
// pass with one of these defines set:
//   PASS_DOWNSAMPLE  full-res scene -> quarter-res (4x4 box average)
//   PASS_BLUR        separable Gaussian on the quarter-res bloom buffer
//   PASS_COMPOSITE   scene + bloom, toe, soft clip, vignette, sRGB encode, grain
//   PASS_OUT_Y       BT.709 limited-range luma plane, dithered to 8 bit
//   PASS_OUT_C       one BT.709 chroma plane at half resolution, dithered
//   PASS_OUT_RGB     8-bit sRGB RGB (stills and metrics), dithered
// The composite flips rows so every later texture has image row 0 = top, and
// readback order is the top-down order ffmpeg and PNG expect.

out vec4 fragColor;

// Triangular-PDF dither in [-1, 1] LSB. Static per pixel (no time input), so
// it never adds temporal noise and costs the encoder almost nothing.
float tpdf(ivec2 p, int salt) {
    return hash1(ivec3(p, salt)) + hash1(ivec3(p, salt + 1031)) - 1.0;
}
// No dither on exact black: flat black stays flat code 16/128/128.
float dither_mask(vec3 g) {
    return smoothstep(0.0, 2.0 / 255.0, max(max(g.r, g.g), g.b));
}

#ifdef PASS_DOWNSAMPLE
uniform sampler2D uSrc;
uniform vec2 uSrcRes;
void main() {
    vec2 base = floor(gl_FragCoord.xy) * 4.0;
    vec2 inv = 1.0 / uSrcRes;
    vec3 s = texture(uSrc, (base + vec2(1.0, 1.0)) * inv).rgb
           + texture(uSrc, (base + vec2(3.0, 1.0)) * inv).rgb
           + texture(uSrc, (base + vec2(1.0, 3.0)) * inv).rgb
           + texture(uSrc, (base + vec2(3.0, 3.0)) * inv).rgb;
    fragColor = vec4(0.25 * s, 1.0);
}
#endif

#ifdef PASS_BLUR
uniform sampler2D uSrc;
uniform ivec2 uDir;
uniform float uSigma;  // in quarter-res pixels
void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    ivec2 hi = textureSize(uSrc, 0) - 1;
    int R = int(ceil(3.0 * uSigma));
    float inv2s2 = 0.5 / (uSigma * uSigma);
    vec3 acc = vec3(0.0);
    float wsum = 0.0;
    for (int i = -R; i <= R; i++) {
        float w = exp(-float(i * i) * inv2s2);
        acc += w * texelFetch(uSrc, clamp(p + i * uDir, ivec2(0), hi), 0).rgb;
        wsum += w;
    }
    fragColor = vec4(acc / wsum, 1.0);
}
#endif

#ifdef PASS_COMPOSITE
uniform sampler2D uScene;
uniform sampler2D uBloomA;
uniform sampler2D uBloomB;
uniform float uExposure;
uniform float uBloomAStr;
uniform float uBloomBStr;
uniform float uToe;       // crushes faint haze to flat black
uniform float uKnee;      // soft-clip knee (linear)
uniform float uVignette;
uniform float uGrain;     // amplitude in display units, lit areas only

vec3 softclip(vec3 x, float k) {
    vec3 over = k + (1.0 - k) * (1.0 - exp(-(x - k) / (1.0 - k)));
    return mix(x, over, step(k, x));
}
vec3 linear_to_srgb(vec3 c) {
    c = clamp(c, 0.0, 1.0);
    return mix(12.92 * c, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}
void main() {
    ivec2 o = ivec2(gl_FragCoord.xy);
    ivec2 s = ivec2(o.x, int(uRes.y) - 1 - o.y);
    vec2 tc = (vec2(s) + 0.5) / uRes;
    vec3 c = texelFetch(uScene, s, 0).rgb * uExposure;
    c += uBloomAStr * texture(uBloomA, tc).rgb + uBloomBStr * texture(uBloomB, tc).rgb;
    vec2 q = (vec2(s) + 0.5 - 0.5 * uRes) / uRes.y;
    c *= 1.0 - uVignette * smoothstep(0.35, 1.0, length(q * vec2(0.95, 1.45)));
    c = max(c, vec3(0.0));
    c = c * c / max(c + uToe, vec3(1e-6));
    c = softclip(c, uKnee);
    vec3 g = linear_to_srgb(c);
    if (uGrain > 0.0) {
        float n = hash1(ivec3(o, uFrame + 4099)) + hash1(ivec3(o, uFrame + 8209)) - 1.0;
        g += n * uGrain * smoothstep(0.03, 0.3, luma709(g));
    }
    fragColor = vec4(clamp(g, 0.0, 1.0), 1.0);
}
#endif

#ifdef PASS_OUT_Y
uniform sampler2D uDisp;
void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    vec3 g = texelFetch(uDisp, p, 0).rgb;
    float y = dot(g, vec3(0.2126, 0.7152, 0.0722));
    float code = floor(16.0 + 219.0 * y + dither_mask(g) * tpdf(p, 11) + 0.5);
    fragColor = vec4(clamp(code, 16.0, 235.0) / 255.0, 0.0, 0.0, 1.0);
}
#endif

#ifdef PASS_OUT_C
uniform sampler2D uDisp;
uniform int uPlane;  // 0 = Cb (U), 1 = Cr (V)
void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    ivec2 b = 2 * p;
    vec3 g = 0.25 * (texelFetch(uDisp, b, 0).rgb + texelFetch(uDisp, b + ivec2(1, 0), 0).rgb
                   + texelFetch(uDisp, b + ivec2(0, 1), 0).rgb + texelFetch(uDisp, b + ivec2(1, 1), 0).rgb);
    float y = dot(g, vec3(0.2126, 0.7152, 0.0722));
    float c = (uPlane == 0) ? (g.b - y) / 1.8556 : (g.r - y) / 1.5748;
    float code = floor(128.0 + 224.0 * c + dither_mask(g) * tpdf(p, 23 + uPlane) + 0.5);
    fragColor = vec4(clamp(code, 16.0, 240.0) / 255.0, 0.0, 0.0, 1.0);
}
#endif

#ifdef PASS_OUT_RGB
uniform sampler2D uDisp;
void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    vec3 g = texelFetch(uDisp, p, 0).rgb;
    float m = dither_mask(g);
    vec3 code = floor(255.0 * g + m * vec3(tpdf(p, 41), tpdf(p, 43), tpdf(p, 47)) + 0.5);
    fragColor = vec4(clamp(code, 0.0, 255.0) / 255.0, 1.0);
}
#endif
