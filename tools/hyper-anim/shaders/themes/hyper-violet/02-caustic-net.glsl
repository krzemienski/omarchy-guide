// hyper-violet 02 caustic net: light focused by a rippling surface. Six plane waves
// make a height field h; the focus brightness is 1 / |det(I + s * Hessian(h))|,
// whose singular lines form the bright net. The Hessian is computed exactly from
// the waves (no sampling), and every wave's phase turns a whole number of times
// per loop. A slow patchwork envelope keeps most of the screen dark.

vec3 scene(vec2 fc) {
    vec2 uv = scene_uv(fc);
    float hxx = 0.0, hxy = 0.0, hyy = 0.0;
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float a = 0.5 + fi * 1.0472 + 0.35 * sin(fi * 2.3);          // wave direction
        float k = 34.0 + 8.0 * sin(fi * 1.7 + 0.5);                   // wave number
        float m = (i % 2 == 0) ? 1.0 : -1.0;
        float ph = cyc(m) + fi * 1.3;
        vec2 kv = k * vec2(cos(a), sin(a));
        float s = -sin(dot(kv, uv) + ph);                             // second derivative factor
        float amp = 0.0058;
        hxx += amp * s * kv.x * kv.x;
        hxy += amp * s * kv.x * kv.y;
        hyy += amp * s * kv.y * kv.y;
    }
    float det = (1.0 + hxx) * (1.0 + hyy) - hxy * hxy;
    float net = 1.0 / (1.0 + pow(det / 1.1, 2.0));                  // lines where det -> 0
    float patch_ = smoothstep(-0.55, 0.05, pfbm(uv * 1.3 + vec2(4.0, 2.0), 2, 3));
    float hot = smoothstep(0.55, 1.0, net);
    vec3 col = mix(C_ACCENT, C_SECOND, 0.0 + 0.8 * hot) * net * net * patch_;
    return col * 0.30;
}
