struct V { float4 pos [[position]]; float2 uv; };

// Gleiches Layout wie struct Uniforms in GPU.swift
struct U {
    float4 a;           // Seitenverhältnis, Zeit, Schlag, Hintergrund-Deckkraft
    float4 b;           // Stärke, Größe, Stil/Animation, Füllen
    float4 c1, c2, c3;  // Palette
    float4 f;           // je Durchgang
};

vertex V v_full(uint i [[vertex_id]]) {
    float2 p = float2((i << 1) & 2, i & 2);
    V o;
    o.pos = float4(p.x * 2.0 - 1.0, 1.0 - p.y * 2.0, 0.0, 1.0);
    o.uv = p;
    return o;
}

static float4 cover(float3 c, float bg) {
    c = saturate(c);
    return float4(c, max(bg, max(c.r, max(c.g, c.b))));
}

#define GEN(name) fragment float4 name(V in [[stage_in]], constant U &u [[buffer(0)]])
#define ARGS u.b.x, u.b.y, u.c1.rgb, u.c2.rgb, u.c3.rgb

GEN(f_fire)    { return cover(fxFire(in.uv, u.a.x, u.a.y, ARGS), u.a.w); }
GEN(f_water)   { return cover(fxWater(in.uv, u.a.x, u.a.y, ARGS), u.a.w); }
GEN(f_bubbles) { return cover(fxBubbles(in.uv, u.a.x, u.a.y, ARGS), u.a.w); }
GEN(f_matrix)  { return cover(fxMatrix(in.uv, u.a.x, u.a.y, ARGS), u.a.w); }
GEN(f_tunnel)  { return cover(fxTunnel(in.uv, u.a.x, u.a.y, u.a.z, ARGS), u.a.w); }

// Effektpaket aus 2-Loops.metal
#define LOOP(name) GEN(f_##name) { return cover(fx_##name(in.uv, u.a.x, u.a.y, u.a.z, ARGS), u.a.w); }
LOOP(triTunnel)
LOOP(hexTunnel)
LOOP(starTunnel)
LOOP(squareTunnel)
LOOP(wormhole)
LOOP(spiral)
LOOP(corridor)
LOOP(triangles)
LOOP(honeycomb)
LOOP(cubes)
LOOP(moire)
LOOP(truchet)
LOOP(checker)
LOOP(spirograph)
LOOP(wireframe)
LOOP(kaleidoscope)
LOOP(mandala)
LOOP(plasma)
LOOP(liquid)
LOOP(fractal)
LOOP(flower)
LOOP(hypno)
LOOP(lava)
LOOP(lasers)
LOOP(spotlights)
LOOP(disco)
LOOP(bokeh)
LOOP(lightning)
LOOP(aurora)
LOOP(bars)
LOOP(rays)
LOOP(stars)
LOOP(galaxy)
LOOP(confetti)
LOOP(fireworks)
LOOP(snow)
LOOP(network)
LOOP(synthwave)
LOOP(equalizer)
LOOP(scope)
LOOP(glitch)
LOOP(pixels)
LOOP(hearts)

#define IN1 V in [[stage_in]], constant U &u [[buffer(0)]], texture2d<float> t0 [[texture(0)]]
#define IN2 IN1, texture2d<float> t1 [[texture(1)]]

fragment float4 f_text(IN2) {
    return cover(fxText(t0, t1, in.uv, u.a.x, u.a.y, u.a.z, u.b.z, ARGS), u.a.w);
}
fragment float4 f_media(IN1) {
    float4 c = fxMedia(t0, in.uv, u.a.x, u.f.x, u.a.y, u.a.z, u.b.z, u.b.x, u.b.y, u.b.w);
    return float4(c.rgb, max(c.a, u.a.w));
}
fragment float4 f_layer(IN1) {
    // Strichbreite gilt für 1080p, damit Neon in 4K gleich aussieht
    float2 px = max(1.0 / float2(t0.get_width(), t0.get_height()), 1.0 / float2(1920.0, 1080.0));
    return fxLayer(t0, in.uv, px, u.a.y, u.a.z, u.f.x, u.f.y, u.f.z, u.f.w, u.c1.rgb, u.c2.rgb);
}
fragment float4 f_blend(IN2) {
    float4 b = TEX(t0, in.uv);
    float4 s = TEX(t1, in.uv);
    float3 src = saturate(s.rgb / max(s.a, 0.0001));
    return float4(mix(b.rgb, fxBlend(b.rgb, src, int(u.f.x + 0.5)), saturate(s.a) * u.f.y), 1.0);
}
fragment float4 f_copy(IN1) { return float4(TEX(t0, in.uv).rgb, 1.0); }
fragment float4 f_flip(IN1) { return TEX(t0, float2(in.uv.x, u.f.x > 0.5 ? 1.0 - in.uv.y : in.uv.y)); }
static float3 slice(texture2d<float> t, float2 q, float turns, float4 area) {
    int turn = int(turns + 0.5);
    if (turn == 1) { q = float2(q.y, 1.0 - q.x); }
    if (turn == 2) { q = 1.0 - q; }
    if (turn == 3) { q = float2(1.0 - q.y, q.x); }
    return TEX(t, area.xy + q * area.zw).rgb;
}
fragment float4 f_slice(IN1) {           // f Ausschnitt, b.x Vierteldrehungen im Uhrzeigersinn
    return float4(slice(t0, in.uv, u.b.x, u.f), 1.0);
}
fragment float4 f_quad(IN1) {            // wie f_slice, c1…c3 rechnen Zielpixel in den Schnitt (0…1) um
    float3 p = float3(in.pos.xy, 1.0);
    float3 h = float3(dot(u.c1.xyz, p), dot(u.c2.xyz, p), dot(u.c3.xyz, p));
    float2 q = h.xy / h.z;
    float2 edge = min(q, 1.0 - q) / max(fwidth(q), 1e-7) + 0.5;     // Abstand zum Rand in Pixeln, für glatte Kanten
    float a = h.z > 0.0 ? saturate(min(edge.x, edge.y)) : 0.0;
    return float4(slice(t0, saturate(q), u.b.x, u.f) * a, a);
}
fragment float4 f_average(IN1) {         // f.xy Größe eines Zielpixels in uv
    float3 c = 0.0;
    for (int y = 0; y < 8; y++) { for (int x = 0; x < 8; x++) {
        c += TEX(t0, in.uv + (float2(x, y) / 8.0 - 0.4375) * u.f.xy).rgb;
    } }
    return float4(c / 64.0, 1.0);
}
fragment float4 f_black(V in [[stage_in]]) { return float4(0, 0, 0, 1); }
fragment float4 f_zero(V in [[stage_in]]) { return float4(0); }

// Flüssigkeit: Geschwindigkeit in Gitterzellen pro Sekunde, f.xy = Größe einer Zelle in uv
fragment float4 f_advect(IN2) {          // t0 Geschwindigkeit, t1 Größe; f.z dt, f.w Abklingen
    float2 q = in.uv - u.f.z * TEX(t0, in.uv).xy * u.f.xy;
    return TEX(t1, q) / (1.0 + u.f.w * u.f.z);
}
fragment float4 f_splat(IN1) {           // f.xy Ort, f.z Radius, c1 Wert
    float2 d = (in.uv - u.f.xy) * float2(u.a.x, 1.0);
    return TEX(t0, in.uv) + u.c1 * exp(-dot(d, d) / u.f.z);
}
fragment float4 f_curl(IN1) {
    float2 e = u.f.xy;
    float dvdx = TEX(t0, in.uv + float2(e.x, 0)).y - TEX(t0, in.uv - float2(e.x, 0)).y;
    float dudy = TEX(t0, in.uv + float2(0, e.y)).x - TEX(t0, in.uv - float2(0, e.y)).x;
    return float4(0.5 * (dvdx - dudy));
}
fragment float4 f_vorticity(IN2) {       // t0 Geschwindigkeit, t1 Wirbel; f.z dt, f.w Stärke
    float2 e = u.f.xy;
    float l = abs(TEX(t1, in.uv - float2(e.x, 0)).x), r = abs(TEX(t1, in.uv + float2(e.x, 0)).x);
    float a = abs(TEX(t1, in.uv - float2(0, e.y)).x), b = abs(TEX(t1, in.uv + float2(0, e.y)).x);
    float2 n = 0.5 * float2(r - l, b - a);
    n /= length(n) + 0.0001;
    float2 v = TEX(t0, in.uv).xy + u.f.w * u.f.z * TEX(t1, in.uv).x * float2(n.y, -n.x);
    return float4(clamp(v, -800.0, 800.0), 0, 0);
}
fragment float4 f_divergence(IN1) {      // am Rand prallt die Strömung ab
    float2 e = u.f.xy;
    float2 c = TEX(t0, in.uv).xy;
    float l = in.uv.x - e.x < 0.0 ? -c.x : TEX(t0, in.uv - float2(e.x, 0)).x;
    float r = in.uv.x + e.x > 1.0 ? -c.x : TEX(t0, in.uv + float2(e.x, 0)).x;
    float a = in.uv.y - e.y < 0.0 ? -c.y : TEX(t0, in.uv - float2(0, e.y)).y;
    float b = in.uv.y + e.y > 1.0 ? -c.y : TEX(t0, in.uv + float2(0, e.y)).y;
    return float4(0.5 * (r - l + b - a));
}
fragment float4 f_pressure(IN2) {        // t0 Druck, t1 Divergenz
    float2 e = u.f.xy;
    float s = TEX(t0, in.uv - float2(e.x, 0)).x + TEX(t0, in.uv + float2(e.x, 0)).x
            + TEX(t0, in.uv - float2(0, e.y)).x + TEX(t0, in.uv + float2(0, e.y)).x;
    return float4((s - TEX(t1, in.uv).x) * 0.25);
}
fragment float4 f_gradient(IN2) {        // t0 Geschwindigkeit, t1 Druck
    float2 e = u.f.xy;
    float2 g = float2(TEX(t1, in.uv + float2(e.x, 0)).x - TEX(t1, in.uv - float2(e.x, 0)).x,
                      TEX(t1, in.uv + float2(0, e.y)).x - TEX(t1, in.uv - float2(0, e.y)).x);
    return float4(TEX(t0, in.uv).xy - 0.5 * g, 0, 0);
}
fragment float4 f_smoke(IN1) {
    float3 d = max(TEX(t0, in.uv).rgb, 0.0);
    float2 e = u.f.xy;
    float gx = luma(TEX(t0, in.uv + float2(e.x, 0)).rgb) - luma(TEX(t0, in.uv - float2(e.x, 0)).rgb);
    float gy = luma(TEX(t0, in.uv + float2(0, e.y)).rgb) - luma(TEX(t0, in.uv - float2(0, e.y)).rgb);
    float light = clamp(1.0 + 1.6 * (gx + gy), 0.6, 1.7);
    return cover((1.0 - exp(-d * 1.5)) * light, u.a.w);
}
