// Effektpaket: 43 endlose Formeln, alle mit derselben Signatur. Nur Sprachmittel, die es auch in GLSL gibt (tools/preview.js).
// amount: Stärke 0…1, scale: Größe, beat: Schläge. Maße in Bildhöhen, damit jede Auflösung gleich aussieht.
// Ganzflächiges Blitzen ist absichtlich vermieden; dafür gibt es den Strobo der Ebene.

#define FX(name) inline float3 name(float2 uv, float aspect, float t, float beat, float amount, float scale, float3 c1, float3 c2, float3 c3)
#define MID ((uv - 0.5) * float2(aspect, 1.0) / scale)
#define TAU 6.2831853

inline float wrap(float x, float n) { return x - n * floor(x / n); }
inline float2 rot(float2 p, float a) { float c = cos(a); float s = sin(a); return float2(c * p.x - s * p.y, s * p.x + c * p.y); }
/// Leuchtende Linie: d Abstand, w halbe Breite
inline float glow(float d, float w) { float g = w / (abs(d) + w); return g * g; }
inline float pulse(float beat) { return pow(1.0 - fract(beat), 3.0); }
inline float3 tint(float h, float3 a, float3 b) { return mix(a, b, 0.5 + 0.5 * sin(h * TAU)); }
inline float segment(float2 p, float2 a, float2 b) {
    float2 d = b - a;
    return length(p - a - d * saturate(dot(p - a, d) / max(dot(d, d), 1e-6)));
}
/// „Radius“ eines regelmäßigen Vielecks
inline float polygon(float2 p, float n) {
    float s = TAU / n;
    float a = atan2(p.y, p.x);
    return cos(floor(0.5 + a / s) * s - a) * length(p);
}
/// Gemeinsamer Tunnel: r ist der Abstand in der Form des Querschnitts
inline float3 rings(float r, float t, float beat, float3 c1, float3 c2, float3 c3) {
    float z = 0.34 / max(r, 0.002);
    float q = z + t * 0.9;
    float id = floor(q);
    float line = glow((fract(q) - 0.5) / (1.0 + z * 0.3), 0.045);
    float fog = exp(-z * 0.2) * smoothstep(0.0, 0.05, r);
    float3 c = tint(id * 0.17 + t * 0.05, c1, c2);
    return fog * (c * line * 1.5 + c3 * line * line * line * 0.6 + c * 0.14 * hash21(float2(id, 3.0))) * (1.0 + 0.5 * pulse(beat)) + c2 * exp(-r * 20.0) * 0.5;
}

// MARK: Tunnel

FX(fx_triTunnel) {
    float2 p = MID;
    p = rot(p, t * 0.25 + log(length(p) + 0.03) * amount * 0.9);
    return rings(polygon(p, 3.0) * 1.5, t, beat, c1, c2, c3);
}
FX(fx_hexTunnel) {
    float2 p = rot(MID, sin(t * 0.2) * 0.8);
    p = rot(p, log(length(p) + 0.03) * amount * 0.35);
    float r = polygon(p, 6.0);
    float s = TAU / 6.0;
    float a = abs(wrap(atan2(p.y, p.x), s) - s * 0.5);
    float beam = glow(a * length(p), 0.004) * smoothstep(0.02, 0.3, r);
    return rings(r, t, beat, c1, c2, c3) + mix(c1, c2, 0.5) * beam * 0.8;
}
FX(fx_starTunnel) {
    float2 p = rot(MID, t * 0.2);
    float a = atan2(p.y, p.x);
    float r = length(p) * (1.0 + (0.15 + 0.35 * amount) * cos(a * 5.0));
    return rings(r, t, beat, c1, c2, c3);
}
FX(fx_squareTunnel) {
    float2 p = rot(MID, 0.25 * sin(t * 0.3));
    float2 b = abs(p);
    float r = max(b.x, b.y);
    float side = b.x > b.y ? (p.x > 0.0 ? 0.0 : 1.0) : (p.y > 0.0 ? 2.0 : 3.0);
    float along = (b.x > b.y ? p.y : p.x) / max(r, 0.001);
    float z = 0.5 / max(r, 0.003);
    float2 g = float2(along * 2.0 + 2.0, z * 1.6 + t * 1.4);
    float2 id = floor(g);
    float2 f = abs(fract(g) - 0.5);
    float h = hash21(id + side * 37.0);
    float on = smoothstep(0.75 - amount * 0.5, 1.0, 0.5 + 0.5 * sin(h * 50.0 + t * (0.6 + h * 1.4)));
    float tile = 1.0 - smoothstep(0.4, 0.46, max(f.x, f.y));
    float edge = glow(0.5 - max(f.x, f.y), 0.03);
    float fog = exp(-z * 0.17);
    float3 c = tint(h + id.y * 0.05, c1, c2);
    return fog * (c * tile * (0.06 + on) + mix(c2, c3, 0.4) * edge * 0.7) * (1.0 + 0.4 * pulse(beat));
}
FX(fx_wormhole) {
    float2 p = MID + 0.08 * float2(sin(t * 0.5), cos(t * 0.4));
    float r = length(p) + 0.001;
    float z = 0.3 / r;
    float2 d = rot(p / r, z * 0.35 + t * 0.2);
    float n = fbm(d * 2.2 + float2(z * 1.1 + t * 1.3, z * 0.7 + t * 0.9));
    float m = fbm(d * 4.0 - float2(z * 0.9 + t * 1.9, t * 0.5 - z));
    float v = smoothstep(0.42, 1.05 - 0.2 * amount, n * 0.75 + m * 0.5);
    return ramp(v, c1, c2, c3) * exp(-z * 0.1) * smoothstep(0.0, 0.12, r) + c3 * exp(-r * 12.0) * (0.7 + 0.3 * pulse(beat));
}
FX(fx_spiral) {
    float2 p = MID;
    float r = length(p) + 0.001;
    float a = atan2(p.y, p.x) / TAU;
    float s = a * 3.0 + log(r) * (0.6 + amount * 1.6) - t * 0.35;
    float line = glow(fract(s) - 0.5, 0.06);
    float dots = 0.55 + 0.45 * sin(log(r) * 26.0 - t * 6.0);
    float3 c = tint(r * 0.8 - t * 0.15, c1, c2);
    return (c * line * 1.5 + c3 * pow(line, 3.0) * dots) * smoothstep(0.0, 0.1, r) * (0.8 + 0.4 * pulse(beat));
}
FX(fx_corridor) {
    float2 p = MID + float2(0.12 * sin(t * 0.35), 0.03 * sin(t * 0.6));
    float2 q = abs(p) + 0.0005;
    float dx = 0.95 / q.x;
    float dy = 0.5 / q.y;
    float wall = step(dx, dy);
    float d = min(dx, dy);
    float z = d + t * 2.4;
    float u = wall > 0.5 ? p.y * d : p.x * d;      // quer zur Fahrtrichtung
    float half_ = wall > 0.5 ? 0.5 : 0.95;
    float frame = glow(fract(z * 0.4) - 0.5, 0.025);
    float rail = glow(half_ - abs(u), 0.018) + 0.6 * glow(abs(u) - half_ * 0.45, 0.012) * (1.0 - wall);
    float shine = (1.0 - wall) * step(0.0, p.y) * noise2(float2(u * 3.0, z * 1.5)) * 0.35;
    float id = floor(z * 0.4);
    float3 c = tint(id * 0.21, c1, c2);
    float fog = exp(-d * 0.16);
    return fog * (c * frame * (1.2 + amount) + c3 * pow(frame, 3.0) * 0.8 + mix(c2, c1, wall) * (rail + shine)) * (0.9 + 0.3 * pulse(beat));
}

// MARK: Geometrie

FX(fx_triangles) {
    float2 q = rot(MID, 0.1 * sin(t * 0.2)) * 5.5 + float2(t * 0.15, 0.0);
    float2 s = float2(q.x - q.y * 0.57735, q.y * 1.1547);
    float2 id = floor(s);
    float2 f = fract(s);
    float up = step(1.0, f.x + f.y);
    if (up > 0.5) { f = 1.0 - f; }
    float h = hash21(id + up * 57.0);
    float on = pow(0.5 + 0.5 * sin(t * (0.5 + h) + h * 40.0), 4.0 - amount * 2.5);
    float edge = min(min(f.x, f.y), 1.0 - f.x - f.y);
    float3 c = mix(tint(h, c1, c2), c3, on * on * 0.35);
    return c * (on * (0.35 + 0.65 * smoothstep(0.0, 0.33, edge)) + 0.05) + c2 * glow(edge, 0.018) * 0.55 * (0.7 + 0.5 * pulse(beat));
}
inline float4 hexCell(float2 p) {           // xy Lage in der Zelle, zw Mitte der Zelle
    float2 r = float2(1.0, 1.7320508);
    float2 a = p - r * floor(p / r) - r * 0.5;
    float2 k = p - r * 0.5;
    float2 b = k - r * floor(k / r) - r * 0.5;
    float2 g = dot(a, a) < dot(b, b) ? a : b;
    return float4(g, p - g);
}
inline float hexEdge(float2 g) { g = abs(g); return 0.5 - max(dot(g, float2(0.5, 0.8660254)), g.x); }
FX(fx_honeycomb) {
    float4 h = hexCell(MID * 8.0);
    float e = hexEdge(h.xy);
    float d = length(h.zw) * 0.16;
    float r = hash21(floor(h.zw * 2.0 + 0.5));
    float wave = pow(0.5 + 0.5 * sin(d * 7.0 - t * 2.2 + r * 1.2), 5.0 - amount * 3.0);
    float3 c = tint(d * 0.6 - t * 0.08 + r * 0.15, c1, c2);
    return c * wave * smoothstep(0.03, 0.09, e) * (0.6 + 1.2 * (0.5 - e)) + mix(c1, c3, wave * 0.5) * glow(e - 0.03, 0.02) * (0.35 + 0.6 * wave) + c2 * exp(-d * 5.0) * pulse(beat) * 0.35;
}
FX(fx_cubes) {
    float4 h = hexCell(MID * 5.0 + float2(0.0, t * 0.2));
    float a = wrap(atan2(h.y, h.x) / TAU * 3.0 + 0.25, 3.0);
    float face = floor(a);
    float r = hash21(floor(h.zw * 2.0 + 0.5));
    float wave = 0.5 + 0.5 * sin(h.z * 0.9 + h.w * 0.6 - t * 1.6 + r * 2.0 * amount);
    float shade = face < 0.5 ? 0.3 : (face < 1.5 ? 0.62 : 1.0);
    float seam = min(min(fract(a), 1.0 - fract(a)) * length(h.xy) * 2.0, hexEdge(h.xy));
    float3 c = mix(c1, c2, wave) * shade * (0.3 + 0.8 * wave);
    return mix(c, c3, pow(wave, 6.0) * shade * 0.6) + mix(c2, c3, 0.5) * glow(seam, 0.012) * 0.5 * (0.7 + 0.5 * pulse(beat));
}
FX(fx_moire) {
    float2 p = MID;
    float2 o = 0.28 * float2(sin(t * 0.5), cos(t * 0.37));
    float k = 50.0 + amount * 60.0;
    float a = 0.5 + 0.5 * sin(length(p - o) * k - t * 2.0);
    float b = 0.5 + 0.5 * sin(length(p + o) * k + t * 2.0);
    float v = a * b;
    return mix(c1, c2, a) * smoothstep(0.25, 0.75, v) * 1.1 + c3 * smoothstep(0.75, 1.0, v) * (0.5 + 0.4 * pulse(beat));
}
FX(fx_truchet) {
    float2 q = rot(MID, 0.3 + t * 0.04) * 6.0 + float2(t * 0.25, 0.0);
    float2 id = floor(q);
    float2 f = fract(q) - 0.5;
    if (hash21(id) > 0.5) { f.x = -f.x; }
    float2 s = f.x + f.y > 0.0 ? f - 0.5 : f + 0.5;
    float d = length(s) - 0.5;
    float a = atan2(s.y, s.x);
    float way = wrap(id.x + id.y, 2.0) < 0.5 ? 1.0 : -1.0;
    float run = pow(0.5 + 0.5 * sin(a * 4.0 * way - t * 4.0), 3.0);
    float3 c = tint(hash21(id + 9.0) * 0.3 + t * 0.06, c1, c2);
    float line = glow(d, 0.05 + 0.04 * amount);
    return c * line * (0.45 + run) * 1.2 + c3 * glow(d, 0.02) * run * (0.7 + 0.5 * pulse(beat));
}
FX(fx_checker) {
    float2 p = MID;
    float r = length(p);
    p *= 1.0 + (0.5 + amount) * sin(r * 5.0 - t * 1.3) * 0.35;
    p = rot(p, t * 0.15) * 15.0;
    float v = smoothstep(-0.12, 0.12, sin(p.x) * sin(p.y));
    float light = 0.45 + 0.55 * sin(r * 5.0 - t * 1.3 + 1.0);
    return mix(c1 * 0.25, mix(c2, c3, light * 0.5), v) * (0.45 + 0.6 * light) * (0.9 + 0.25 * pulse(beat));
}
inline float near2(float2 p, float2 a, float2 b, float k) {      // Abstand zur Strecke a…a+b zum Quadrat, k = 1 / |b|²
    float2 c = p - a;
    c -= b * saturate(dot(c, b) * k);
    return dot(c, c);
}
FX(fx_spirograph) {
    // Sieben gleiche, in sich gespiegelte Schleifen: p in ein Vierzehntel falten, dann genügt ein kurzer Bogen und seine Nachbarn
    float2 p = rot(MID * 2.5, -t * 0.05);
    float arm = 0.2 + 0.4 * amount + 0.1 * sin(t * 0.4);
    float turn = atan2(p.y, p.x);
    float w = TAU / 7.0;
    float fold = abs(turn - w * floor(turn / w + 0.5));
    float2 f = length(p) * float2(cos(fold), sin(fold));
    float2 m = float2(f.x, -f.y);
    float2 right = rot(f, -w);
    float2 left = rot(f, w);
    float2 other = rot(m, w);
    float2 u = float2(1.0, 0.0);
    float2 v = float2(1.0, 0.0);
    float2 du = float2(cos(TAU / 112.0), sin(TAU / 112.0));
    float2 dv = float2(cos(TAU / 44.8), -sin(TAU / 44.8));
    float2 last = u * 0.66 + v * arm;
    float d = 81.0;
    for (int i = 0; i < 16; i++) {
        u = float2(u.x * du.x - u.y * du.y, u.x * du.y + u.y * du.x);
        v = float2(v.x * dv.x - v.y * dv.y, v.x * dv.y + v.y * dv.x);
        float2 q = u * 0.66 + v * arm;
        float2 b = q - last;
        float k = 1.0 / dot(b, b);
        d = min(d, min(near2(f, last, b, k), near2(m, last, b, k)));
        d = min(d, min(near2(right, last, b, k), min(near2(left, last, b, k), near2(other, last, b, k))));
        last = q;
    }
    d = sqrt(d);
    float at = turn / TAU;
    float3 c = tint(at * 2.0 + t * 0.1, c1, c2);
    float head = pow(0.5 + 0.5 * cos((at - fract(t * 0.25)) * TAU), 12.0);
    return c * glow(d, 0.022) * 1.5 + c3 * glow(d, 0.01) * (0.35 + head + 0.3 * pulse(beat));
}
inline float2 project(float3 v, float a, float b) {
    v = float3(rot(v.xz, a), v.y).xzy;
    float2 yz = rot(v.yz, b);
    return float2(v.x, yz.x) / (3.2 + yz.y) * 1.25;
}
FX(fx_wireframe) {
    float2 p = MID;
    float3 col = float3(0.0);
    for (int k = 0; k < 2; k++) {
        float fk = float(k);
        float size = mix(1.0, 0.45, fk) * (1.0 + 0.12 * pulse(beat));
        float a = t * mix(0.5, -0.8, fk);
        float b = t * mix(0.33, 0.6, fk) + 0.6;
        float d = 9.0;
        for (int i = 0; i < 4; i++) {
            float u = (i == 0 || i == 1) ? -size : size;
            float v = (i == 0 || i == 2) ? -size : size;
            d = min(d, segment(p, project(float3(-size, u, v), a, b), project(float3(size, u, v), a, b)));
            d = min(d, segment(p, project(float3(u, -size, v), a, b), project(float3(u, size, v), a, b)));
            d = min(d, segment(p, project(float3(u, v, -size), a, b), project(float3(u, v, size), a, b)));
        }
        float3 c = fk < 0.5 ? c2 : mix(c1, c2, 0.3);
        col += c * glow(d, 0.008 + 0.01 * amount) * 1.5 + c3 * glow(d, 0.0035);
    }
    return col;
}

// MARK: Psychedelisch

FX(fx_kaleidoscope) {
    float2 p = MID;
    float r = length(p);
    float s = TAU / 8.0;
    float a = abs(wrap(atan2(p.y, p.x) + t * 0.1, s) - s * 0.5);
    float2 q = r * float2(cos(a), sin(a)) * 1.7;
    float3 col = float3(0.0);
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        q = abs(q) - 0.28 - 0.12 * sin(t * 0.3 + fi);
        q = rot(q, 0.6 + t * 0.07 + fi * 0.3);
        float d = min(abs(q.x), abs(length(q) - 0.25));
        col += tint(fi * 0.23 + r + t * 0.05, c1, c2) * glow(d, 0.012 + 0.02 * amount) * 0.8;
    }
    return col + c3 * pow(saturate(luma(col)), 3.0) * (0.5 + 0.5 * pulse(beat));
}
FX(fx_mandala) {
    float2 p = MID;
    float r = length(p);
    float a = atan2(p.y, p.x);
    float3 col = float3(0.0);
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float n = 6.0 + 2.0 * fi;
        float way = wrap(fi, 2.0) < 0.5 ? 1.0 : -1.0;
        float ring = 0.07 + fi * 0.085 + 0.01 * sin(t + fi);
        float leaf = abs(cos(0.5 * n * (a + way * t * 0.14)));
        float d = r - ring * (1.0 + (0.1 + 0.4 * amount) * (leaf - 0.5));
        float e = length(float2(r - ring, (1.0 - leaf) * 0.12)) - 0.012;
        col += tint(fi * 0.19 + t * 0.06, c1, c2) * glow(d, 0.0055) * 1.3 + c3 * glow(max(e, 0.0), 0.005) * (0.4 + 0.5 * pulse(beat - fi * 0.125));
    }
    return col;
}
FX(fx_plasma) {
    float2 p = MID * 5.0;
    float v = sin(p.x + t) + sin(p.y * 1.3 - t * 0.8) + sin((p.x + p.y) * 0.8 + t * 0.6);
    float2 c = p + 2.0 * float2(sin(t * 0.33), cos(t * 0.41));
    v += sin(length(c) * (1.2 + amount * 1.6) - t * 1.4);
    float h = 0.5 + 0.5 * sin(v * 1.6);
    float3 col = mix(c1 * 0.5, c2, h);
    return mix(col, c3, pow(0.5 + 0.5 * cos(v * 1.6 + 0.8), 8.0) * (0.45 + 0.35 * pulse(beat)));
}
FX(fx_liquid) {
    float2 p = MID * 2.2;
    float2 q = float2(fbm(p + t * 0.12), fbm(p + float2(5.2, 1.3) - t * 0.1));
    float2 w = p + q * (1.4 + amount * 2.4);
    float n = fbm(w + float2(t * 0.08, -t * 0.13));
    float bands = 0.5 + 0.5 * sin(n * 17.0 + q.x * 5.0 + t * 0.5);
    float3 col = mix(mix(c1 * 0.5, c2, smoothstep(0.15, 0.85, bands)), c1, smoothstep(0.45, 0.75, q.y) * 0.5);
    return col * (0.45 + 0.9 * n) + c3 * pow(bands, 12.0) * (0.45 + 0.3 * pulse(beat));
}
FX(fx_fractal) {
    float2 z = rot(MID, t * 0.06) * 2.5;
    float2 c = 0.7885 * float2(cos(t * 0.11 + 2.3), sin(t * 0.11 + 2.3)) * (0.94 + 0.06 * sin(t * 0.3));
    float n = 0.0;
    float m = 0.0;
    float trap = 9.0;
    for (int i = 0; i < 48; i++) {
        z = float2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
        m = dot(z, z);
        if (m > 40.0) { break; }
        trap = min(trap, abs(z.x * z.y));
        n += 1.0;
    }
    if (m > 40.0) { n = n - log2(log2(m)) + 2.0; }
    float v = saturate(n / 48.0);
    float h = 0.5 + 0.5 * sin(n * (0.25 + amount * 0.35) - t * 0.9);
    float3 col = mix(c1, c2, h) * pow(v, 0.55) * 1.2;
    return col + c3 * (pow(h, 8.0) * v * 0.7 + glow(trap, 0.004) * 0.35 * (0.6 + 0.6 * pulse(beat)));
}
FX(fx_flower) {
    float2 p = MID;
    float r = length(p);
    float a = atan2(p.y, p.x);
    float3 col = float3(0.0);
    for (int i = 0; i < 7; i++) {
        float fi = float(i);
        float grow = fract(fi / 7.0 + t * 0.06);
        float n = 5.0 + wrap(fi, 2.0) * 3.0;
        float leaf = pow(abs(cos(0.5 * n * (a + fi * 0.7 + t * 0.08))), 0.35 + 0.5 * amount);
        float edge = grow * 0.85 * (0.45 + 0.55 * leaf);
        float fade = sin(grow * 3.14159);
        float body = smoothstep(edge, edge - 0.25, r) * smoothstep(edge - 0.4, edge, r);
        col += fade * (tint(fi * 0.15 + grow * 0.5, c1, c2) * (body * 0.35 + glow(r - edge, 0.008)) + c3 * glow(r - edge, 0.003) * 0.5);
    }
    return col + c3 * glow(r, 0.03) * (0.6 + 0.6 * pulse(beat));
}
FX(fx_hypno) {
    float2 p = MID;
    float r = length(p);
    float a = atan2(p.y, p.x) / TAU;
    float s = a * 2.0 + r * (4.0 + amount * 5.0) + 0.25 * sin(r * 9.0 - t) - t * 0.5;
    float d = abs(fract(s) - 0.5);
    float v = smoothstep(0.235, 0.265, d);
    float3 col = mix(c1 * 0.2, mix(c2, c3, smoothstep(0.7, 0.0, r)), v);
    return col * (0.65 + 0.35 * cos(r * 6.0 - t)) * smoothstep(0.0, 0.03, r + 0.01) * (0.9 + 0.25 * pulse(beat));
}
FX(fx_lava) {
    float2 p = MID;
    float f = 0.0;
    for (int i = 0; i < 9; i++) {
        float fi = float(i);
        float h = hash21(float2(fi, 4.0));
        float2 c = float2((h - 0.5) * 1.3 + 0.12 * sin(t * 0.4 + fi * 2.0), 0.55 * sin(t * (0.18 + 0.2 * h) + fi * 2.4));
        float s = 0.06 + 0.09 * hash21(float2(fi, 8.0)) + 0.03 * amount;
        float2 d = p - c;
        f += s * s / (dot(d, d) + 0.002);
    }
    float in_ = smoothstep(0.92, 1.08, f);
    float3 back = c1 * (0.18 + 0.35 * uv.y) + c2 * 0.25 * saturate(f);
    float3 blob = mix(c2, c3, smoothstep(1.2, 4.5, f) * 0.8) * (0.7 + 0.3 * smoothstep(0.95, 1.6, f));
    return mix(back, blob, in_) + c3 * glow(f - 1.0, 0.03) * 0.25 * (0.6 + 0.6 * pulse(beat));
}

// MARK: Licht

FX(fx_lasers) {
    float2 p = MID * scale;
    float3 col = float3(0.0);
    float haze = 0.55 + 0.65 * fbm(p * 3.0 + float2(t * 0.3, t * 0.1));
    for (int k = 0; k < 2; k++) {
        float side = float(k) * 2.0 - 1.0;
        float2 o = float2(side * aspect * 0.36, 0.56);
        float2 d = p - o;
        float l = length(d);
        float open = (0.5 + 0.45 * sin(t * 0.7 + float(k))) * scale;
        float lean = -side * 0.4 + 0.35 * sin(t * 0.45 + float(k) * 1.7);
        float a = atan2(d.x, -d.y) - lean;
        float n = 4.0 + floor(amount * 8.0);
        float gap = max(open * 2.0 / n, 0.02);
        float id = clamp(floor(a / gap + 0.5), -n * 0.5, n * 0.5);
        float off = a - id * gap;
        float dist = abs(off) < 1.5 ? abs(sin(off)) * l : 9.0;
        float3 c = k == 0 ? mix(c1, c2, 0.15) : c2;
        col += (c * glow(dist, 0.0045) * 1.6 + c3 * glow(dist, 0.0016)) * haze + c * glow(l, 0.03);
    }
    return col * (0.8 + 0.35 * pulse(beat));
}
FX(fx_spotlights) {
    float2 p = MID * scale;
    float3 col = float3(0.0);
    float haze = 0.45 + 0.8 * fbm(p * 2.5 + float2(t * 0.15, -t * 0.08));
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float2 o = float2((fi - 2.5) / 2.5 * aspect * 0.42, -0.56);
        float2 d = p - o;
        float a = atan2(d.x, d.y) - (0.25 + 0.5 * amount) * sin(t * 0.8 + fi * 0.9);
        float l = length(d);
        float w = 0.1 * scale;
        float cone = exp(-a * a / (w * w)) * (0.35 + 0.65 * exp(-l * 1.3));
        col += tint(fi * 0.2 + t * 0.05, c1, c2) * cone * haze * 1.15 + c3 * (glow(l, 0.025) + cone * cone * 0.15);
    }
    return col * (0.85 + 0.35 * pulse(beat));
}
FX(fx_disco) {
    float2 p = MID;
    float r = length(p) / 0.3;
    float3 col = float3(0.0);
    // Lichtpunkte an den Wänden
    float2 w = rot(p, 0.1) * 6.0;
    w = w * (1.0 + 0.1 * dot(p, p)) + float2(t * 0.55, sin(w.x * 0.3) * 0.5);
    float2 id = floor(w);
    float2 q = fract(w) - 0.5 - (hash22(id) - 0.5) * 0.5;
    float spot = 1.0 - smoothstep(0.1, 0.24, length(q * float2(1.0, 1.35)));
    col += tint(hash21(id + 3.0), c1, c2) * spot * (0.35 + 0.5 * amount) * (0.5 + 0.5 * sin(t * 1.5 + hash21(id) * 30.0));
    if (r < 1.0) {
        float3 n = float3(p / 0.3, sqrt(1.0 - r * r));
        float lat = asin(clamp(n.y, -1.0, 1.0));
        float lon = atan2(n.x, n.z) + t * 0.35;
        float row = floor(lat * 7.0);
        float cols = max(4.0, floor(cos((row + 0.5) / 7.0) * 44.0));
        float2 g = float2(lon / TAU * cols, lat * 7.0);
        float2 k = float2(wrap(floor(g.x), cols), row);
        float2 f = abs(fract(g) - 0.5);
        float gap = 1.0 - smoothstep(0.4, 0.47, max(f.x, f.y));
        float h = hash21(k + 5.0);
        float flash = pow(0.5 + 0.5 * sin(h * 60.0 + t * 2.2 + floor(g.x) * 0.7), 9.0);
        float body = 0.18 + 0.5 * saturate(dot(n, normalize(float3(-0.4, -0.6, 0.7))));
        col = gap * (mix(tint(h, c1, c2), c3, 0.35) * body + c3 * flash * (0.7 + 0.5 * pulse(beat))) + c1 * 0.03;
    }
    return col + c2 * exp(-abs(r - 1.0) * 14.0) * 0.18;
}
FX(fx_bokeh) {
    float3 col = float3(0.0);
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float2 q = MID * (2.2 + fi * 1.1) + float2(fi * 7.3 + t * (0.05 + fi * 0.02), t * (0.08 + 0.03 * fi));
        float2 id = floor(q);
        float2 r = hash22(id + fi * 13.0);
        float h = hash21(id + fi * 31.0);
        if (h > 0.35 + amount * 0.5) { continue; }
        float rad = 0.16 + 0.17 * r.x;
        float d = length(fract(q) - 0.5 - (r - 0.5) * (1.0 - 2.0 * rad)) / rad;
        float soft = 0.05 + 0.1 * fi;
        float disc = 1.0 - smoothstep(1.0 - soft, 1.0, d);
        float shine = 0.65 + 0.35 * sin(t * (0.4 + r.y) + h * 50.0);
        col += mix(tint(r.y, c1, c2), c3, 0.15 + 0.2 * r.x) * disc * (0.4 + 0.5 * smoothstep(0.6, 1.0, d)) * shine * 1.3;
    }
    return col * (0.9 + 0.2 * pulse(beat));
}
FX(fx_lightning) {
    float2 p = MID;
    float3 col = c1 * 0.12 * fbm(p * 2.0 + t * 0.1);
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float q = t * 0.55 + fi * 0.27;
        float id = floor(q);
        float age = fract(q);
        if (age > 0.9) { continue; }
        float2 h = hash22(float2(id, fi * 9.0));
        float2 s = rot(p, (h.y - 0.5) * 1.2);
        float y = s.y * 3.0 + id * 7.0;
        float x = (h.x - 0.5) * 1.3 + (fbm(float2(y, fi * 5.0 + id + t * 0.3)) - 0.5) * (0.5 + 0.5 * amount) + (noise2(float2(y * 9.0, id)) - 0.5) * 0.05;
        float d = abs(s.x - x);
        float live = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.25, 0.9, age));
        col += live * (mix(c1, c2, 0.6) * (glow(d, 0.012) * 1.3 + 0.1 * exp(-d * 6.0)) + c3 * glow(d, 0.004) * 1.3);
    }
    return col;
}
FX(fx_aurora) {
    float2 p = float2((uv.x - 0.5) * aspect, 1.0 - uv.y) / scale;
    float3 col = c1 * 0.06 * (1.0 - uv.y);
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float x = p.x * (1.3 + fi * 0.25) + fi * 4.1;
        float base = 0.22 + fi * 0.1 + 0.24 * (noise2(float2(x + t * 0.12, t * 0.1 + fi)) - 0.3);
        float h = p.y - base;
        float ray = 0.45 + 0.9 * noise2(float2(x * 14.0 + sin(t * 0.3 + x) * 3.0, t * 0.5 + fi * 3.0));
        float curtain = smoothstep(-0.03, 0.03, h) * exp(-max(h, 0.0) * (6.5 - amount * 3.5) / ray);
        col += mix(c2, c1, saturate(h * 2.2)) * curtain * 0.5 + c3 * glow(h, 0.012) * ray * 0.16;
    }
    float2 g = floor(uv * float2(aspect, 1.0) * 90.0);
    float2 f = fract(uv * float2(aspect, 1.0) * 90.0) - 0.5;
    col += c3 * step(0.985, hash21(g)) * (1.0 - smoothstep(0.05, 0.3, length(f))) * 0.6 * (0.6 + 0.4 * sin(t * 2.0 + hash21(g + 2.0) * 40.0));
    return col;
}
FX(fx_bars) {
    float n = floor(18.0 / scale + 0.5);
    float x = uv.x * n;
    float id = floor(x);
    float f = abs(fract(x) - 0.5);
    float a = wrap(id / n - beat * 0.25, 1.0);
    float b = wrap(-id / n - beat * 0.25 + 0.5, 1.0);
    float on = pow(a, 5.0) + pow(b, 5.0) + 0.25 * amount * (0.5 + 0.5 * sin(id * 1.7 + t * 1.4));
    float y = abs(uv.y - 0.5) * 2.0;
    float tube = 1.0 - smoothstep(0.12, 0.2, f);
    float3 c = tint(id / n + t * 0.06, c1, c2);
    return on * (mix(c, c3, 0.55) * tube * (1.0 - smoothstep(0.9, 0.94, y)) + c * exp(-f * 5.0) * 0.5 * (1.0 - y * 0.5)) + c * tube * 0.04;
}
FX(fx_rays) {
    float2 p = MID;
    float r = length(p) + 0.001;
    float a = atan2(p.y, p.x) / TAU;
    float s = a * 16.0 + t * 0.35;
    float ray = smoothstep(0.1, 0.4, abs(fract(s) - 0.5));
    float fine = 0.5 + 0.5 * noise2(float2((a + 0.5) * 60.0, t * 0.9 + 3.0)) * amount;
    float3 c = tint(floor(s) * 0.25 + r * 0.3, c1, c2);
    float wave = 0.65 + 0.35 * sin(r * 9.0 - t * 3.0);
    return c * ray * fine * wave * (0.35 + 0.9 * exp(-r * 1.3)) + c3 * (exp(-r * 9.0) + glow(r - fract(beat) * 1.2, 0.02) * (1.0 - fract(beat)) * 0.8);
}

// MARK: Weltraum und Teilchen

FX(fx_stars) {
    float2 p = rot(MID, t * 0.05);
    float3 col = float3(0.0);
    for (int i = 0; i < 7; i++) {
        float fi = float(i);
        float d = fract(fi / 7.0 + t * 0.11);
        float2 q = p * mix(16.0, 0.6, d) + fi * 23.7;
        float2 id = floor(q);
        float2 h = hash22(id + fi);
        float2 f = fract(q) - 0.5 - (h - 0.5) * 0.6;
        float on = step(hash21(id + fi * 3.0), 0.35 + amount * 0.6);
        float fade = smoothstep(0.0, 0.3, d) * (1.0 - smoothstep(0.85, 1.0, d));
        float s = glow(length(f), 0.035) * (1.0 - smoothstep(0.15, 0.3, length(f)));
        col += on * fade * s * (c3 * 1.5 + tint(h.x, c1, c2));
    }
    float n = fbm(p * 2.0 + 5.0);
    return col + mix(c1, c2, n) * pow(n, 3.0) * 0.35 * (0.8 + 0.4 * pulse(beat));
}
FX(fx_galaxy) {
    float2 p = rot(MID, -0.35);
    p.y *= 1.9;
    float r = length(p) + 0.001;
    float a = atan2(p.y, p.x);
    float swirl = a * 2.0 + log(r) * 5.0 + t * 0.35;
    float arm = pow(0.5 + 0.5 * cos(swirl), 2.5);
    float2 q = rot(p, log(r) * 2.5 + t * 0.17);
    float dust = fbm(q * 6.0);
    float v = exp(-r * (3.6 - amount * 1.4)) * (0.15 + arm * (0.5 + dust * 1.3));
    float3 col = mix(c1, c2, dust) * v * 2.2 + c3 * (exp(-r * 11.0) + v * v * 0.8);
    float2 g = q * 38.0;
    float2 id = floor(g);
    float h = hash21(id);
    float2 f = fract(g) - 0.5 - (hash22(id + 3.0) - 0.5) * 0.6;
    col += c3 * step(0.72, h) * glow(length(f), 0.045) * (1.0 - smoothstep(0.1, 0.25, length(f))) * (0.25 + v * 5.0) * (0.6 + 0.4 * sin(t * 2.0 + h * 90.0));
    return col * (0.95 + 0.15 * pulse(beat));
}
FX(fx_confetti) {
    float3 col = float3(0.0);
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float2 q = MID * (4.0 + fi * 1.4);
        q.x += fi * 5.3 + sin(t * 0.7 + fi + q.y * 0.5) * 0.25;
        q.y -= t * (1.5 + fi * 0.25);
        float2 id = floor(q);
        float h = hash21(id + fi * 17.0);
        if (h > 0.25 + amount * 0.55) { continue; }
        float2 r = hash22(id + fi * 7.0);
        float2 f = rot(fract(q) - 0.5 - (r - 0.5) * 0.4, t * (r.x - 0.5) * 5.0 + r.y * TAU);
        float flip = cos(t * (2.0 + r.y * 3.0) + r.x * 30.0);
        float2 b = abs(f) - float2(0.16, 0.09 * max(abs(flip), 0.08));
        float in_ = 1.0 - smoothstep(0.0, 0.015, max(b.x, b.y));
        float3 c = r.x < 0.34 ? c1 * 1.4 : (r.x < 0.67 ? c2 : c3);
        col = mix(col, c * (0.55 + 0.45 * flip) * (1.0 - fi * 0.08) + c3 * pow(saturate(flip), 12.0) * 0.4, in_);
    }
    return col;
}
FX(fx_fireworks) {
    float2 p = MID;
    float3 col = float3(0.0);
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float q = t * 0.42 + fi * 0.2;
        float id = floor(q) + fi * 19.0;
        float age = fract(q);
        float2 h = hash22(float2(id, 2.0));
        float2 o = float2((h.x - 0.5) * 1.3, (h.y - 0.75) * 0.55);
        float3 c = tint(hash21(float2(id, 7.0)), c1, c2);
        if (age < 0.22) {       // Aufstieg
            float k = age / 0.22;
            float2 s = float2(o.x, mix(0.6, o.y, 1.0 - (1.0 - k) * (1.0 - k)));
            col += c3 * glow(segment(p, s, s + float2(0.0, 0.06)), 0.004) * 0.9;
            continue;
        }
        float k = (age - 0.22) / 0.78;
        float2 d = p - o - float2(0.0, 0.16 * k * k);
        float a = atan2(d.y, d.x) / TAU;
        float l = length(d);
        for (int j = 0; j < 3; j++) {
            float n = 12.0 + float(j) * 7.0;
            float sec = floor((a + 0.5) * n);
            float r = hash21(float2(sec, id + float(j) * 5.0));
            float off = ((a + 0.5) * n - sec - 0.5) / n * TAU * l;
            float reach = (0.14 + 0.24 * amount) * (0.5 + 0.5 * r + float(j) * 0.14) * (1.0 - pow(1.0 - k, 3.0));
            float tail = reach - l;
            float along = tail < 0.0 ? -tail : tail * 0.14;
            float s = glow(length(float2(off, along)), 0.0085) * pow(1.0 - k, 0.9);
            col += (c * 3.0 + c3 * 1.2) * s * (0.7 + 0.3 * sin(t * 9.0 + r * 50.0));
        }
    }
    return col;
}
FX(fx_snow) {
    float3 col = c1 * 0.1 * uv.y;
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float2 q = MID * (3.0 + fi * 1.7);
        q.y -= t * (0.9 + 0.25 * fi);
        q.x += fi * 3.1 + sin(t * 0.5 + fi * 2.0 + q.y * 0.4) * 0.35 + t * 0.12;
        float2 id = floor(q);
        float2 r = hash22(id + fi * 11.0);
        if (hash21(id + fi * 5.0) > 0.3 + amount * 0.6) { continue; }
        float rad = 0.06 + 0.08 * r.y;
        float d = length(fract(q) - 0.5 - (r - 0.5) * 0.7);
        float soft = fi < 2.0 ? 0.9 : 0.5;
        col += mix(c2, c3, 0.5 + 0.5 * r.x) * (1.0 - smoothstep(rad * (1.0 - soft), rad * 1.3, d)) * (0.95 - fi * 0.11);
    }
    return col;
}
inline float2 node(float2 id, float t) { float2 h = hash22(id); return id + 0.5 + 0.38 * float2(sin(t * (0.4 + h.x) + h.y * 40.0), cos(t * (0.4 + h.y) + h.x * 40.0)); }
FX(fx_network) {
    float3 col = float3(0.0);
    for (int k = 0; k < 2; k++) {
        float fk = float(k);
        float2 q = rot(MID, 0.15 * sin(t * 0.1) + fk) * (5.0 + fk * 4.0) + fk * 30.0 + t * 0.12;
        float2 id = floor(q);
        float2 me = node(id, t);
        float2 near[9];
        float line = 0.0;
        float dots = 0.0;
        for (int y = -1; y <= 1; y++) { for (int x = -1; x <= 1; x++) {
            float2 o = node(id + float2(float(x), float(y)), t);
            near[y * 3 + x + 4] = o;
            float l = length(o - me);
            line += glow(segment(q, me, o), 0.014) * smoothstep(1.5, 0.7, l);
            float h = hash21(id + float2(float(x), float(y)) + 8.0);
            dots += glow(length(q - o), 0.05) * (0.5 + 0.5 * sin(t * 1.5 + h * 40.0));
        } }
        float2 n = near[7];
        float2 e = near[5];
        float2 s = near[1];
        float2 w = near[3];
        line += glow(segment(q, n, e), 0.014) * smoothstep(1.5, 0.7, length(n - e)) + glow(segment(q, e, s), 0.014) * smoothstep(1.5, 0.7, length(e - s));
        line += glow(segment(q, s, w), 0.014) * smoothstep(1.5, 0.7, length(s - w)) + glow(segment(q, w, n), 0.014) * smoothstep(1.5, 0.7, length(w - n));
        col += (tint(length(MID) - t * 0.1 + fk * 0.4, c1, c2) * line * (0.4 + amount * 0.8) + c3 * dots * (0.7 + 0.5 * pulse(beat))) * (1.0 - fk * 0.6);
    }
    return col;
}

// MARK: Retro und Technik

FX(fx_synthwave) {
    float2 p = float2((uv.x - 0.5) * aspect, 0.56 - uv.y);
    float3 col;
    if (p.y > 0.0) {
        col = mix(c2 * 0.35, c1 * 0.12, saturate(p.y * 2.2));
        float2 s = p - float2(0.0, 0.17);
        float r = length(s) / (0.25 * scale);
        float cut = s.y / (0.25 * scale);
        float gap = smoothstep(0.0, 0.06, abs(fract(cut * 5.0 - t * 0.25) - 0.5) * 2.0 - saturate(0.25 - cut) * 0.75);
        float sun = (1.0 - smoothstep(0.985, 1.0, r)) * (cut > 0.25 ? 1.0 : gap);
        col = mix(col, mix(c2, c3, saturate(cut * 0.5 + 0.5)), sun) + c2 * exp(-max(r - 1.0, 0.0) * 4.0) * 0.35;
        float2 g = float2(p.x, p.y) * 60.0;
        float2 id = floor(g);
        col += c3 * (1.0 - step(r, 1.05)) * step(0.975, hash21(id)) * (1.0 - smoothstep(0.05, 0.3, length(fract(g) - 0.5))) * (0.5 + 0.5 * sin(t * 2.0 + hash21(id + 4.0) * 40.0));
    } else {
        float z = 0.12 / (-p.y + 0.004);
        float2 g = float2(p.x * z * 5.0, z * 2.6 + t * (1.0 + amount));
        float2 f = abs(fract(g) - 0.5);
        float wide = 0.02 + z * 0.006;
        float line = glow(0.5 - f.x, wide) + glow(0.5 - f.y, wide);
        col = (mix(c1, c2, 0.5) * line * 1.1 + c3 * pow(line, 3.0) * 0.12) * exp(-z * 0.11) + c1 * 0.06;
    }
    return col + mix(c2, c3, 0.5) * glow(p.y, 0.005) * (0.9 + 0.4 * pulse(beat));
}
FX(fx_equalizer) {
    float n = floor(28.0 / scale + 0.5);
    float id = floor(uv.x * n);
    float f = abs(fract(uv.x * n) - 0.5);
    float x = id / n;
    float h = 0.2 + 0.5 * noise2(float2(id * 0.7, t * 2.3)) + 0.25 * noise2(float2(id * 2.1 + 9.0, t * 4.1));
    h *= 0.55 + 0.6 * amount + 0.45 * pulse(beat) * (1.0 - x * 0.6);
    float rows = 26.0;
    float y = (1.0 - uv.y) * 1.08 - 0.04;
    float row = floor(y * rows);
    float g = abs(fract(y * rows) - 0.5);
    float cell = (1.0 - smoothstep(0.34, 0.4, f)) * (1.0 - smoothstep(0.3, 0.38, g)) * step(0.0, y);
    float on = step(row / rows, h);
    float top = step(abs(row - floor(h * rows) - 2.0), 0.1);
    float3 c = mix(c1, c2, smoothstep(0.0, 0.6, y));
    c = mix(c, c3, smoothstep(0.55, 0.95, y));
    return cell * (c * on * 1.15 + c3 * top * 0.9 + c1 * 0.06);
}
FX(fx_scope) {
    float2 p = MID;
    float3 col = float3(0.0);
    float env = exp(-p.x * p.x * 2.2);
    for (int i = 0; i < 7; i++) {
        float fi = float(i);
        float y = env * (0.1 + 0.25 * amount + 0.08 * pulse(beat)) * sin(p.x * (5.0 + fi * 0.9) + t * (1.4 + fi * 0.22) + fi * 0.5);
        y += env * 0.03 * sin(p.x * 23.0 - t * 5.0 + fi);
        float d = abs(p.y - y) * 0.75;
        col += tint(fi / 7.0 + t * 0.05, c1, c2) * glow(d, 0.006) * 0.9 + c3 * glow(d, 0.002) * 0.45;
    }
    return col;
}
FX(fx_glitch) {
    float tick = floor(t * 5.0);
    float3 col = float3(0.0);
    for (int i = 0; i < 4; i++) {
        float fi = float(i);
        float slow = floor((t + fi * 0.31) * (1.2 + fi * 0.5));
        float2 size = float2(3.0 + fi * 4.0, 7.0 + fi * 11.0) / scale;
        float2 id = floor(float2(uv.x * aspect + hash21(float2(slow, fi)) * 3.0, uv.y) * size);
        float h = hash21(id + slow * 3.7 + fi * 41.0);
        float on = step(0.88 - amount * 0.16, h);
        float stripe = 0.55 + 0.45 * step(0.5, fract(uv.x * aspect * (30.0 + 60.0 * hash21(id + 2.0)) + t * (h - 0.9) * 30.0));
        float3 c = h > 0.97 ? c3 : tint(hash21(id + 6.0), c1, c2);
        col = mix(col, c * stripe * (0.9 - fi * 0.1), on);
    }
    float row = floor(uv.y * 90.0);
    col += c2 * step(0.965, hash21(float2(row, tick))) * hash21(float2(floor(uv.x * 40.0), row + tick)) * 0.6;
    float roll = fract(uv.y + t * 0.12);
    return col * (0.8 + 0.2 * sin(uv.y * 900.0)) + c1 * (0.05 + 0.15 * exp(-roll * 9.0)) + c3 * 0.03 * hash21(floor(uv * float2(aspect, 1.0) * 220.0) + tick);
}
FX(fx_pixels) {
    float2 q = MID * 18.0;
    float2 id = floor(q);
    float2 f = abs(fract(q) - 0.5);
    float n = fbm(id * 0.14 + float2(t * 0.35, -t * 0.22));
    float h = hash21(id);
    float v = smoothstep(0.35, 0.75, n + (h - 0.5) * 0.25 * amount + 0.12 * pulse(beat) * step(0.6, h));
    v = floor(v * 6.0 + 0.5) / 6.0;
    float cell = 1.0 - smoothstep(0.42, 0.46, max(f.x, f.y));
    return cell * (ramp(v, c1, c2, c3) + c1 * 0.05) + ramp(v, c1, c2, c3) * 0.12;
}
FX(fx_hearts) {
    float3 col = c1 * 0.1;
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float2 q = MID * (6.0 - fi * 0.9);
        q.x += fi * 3.3;
        q.y += t * (0.35 + fi * 0.1);
        float2 id = floor(q);
        float h = hash21(id + fi * 23.0);
        if (h > 0.3 + amount * 0.5) { continue; }
        float2 r = hash22(id + fi * 3.0);
        float2 f = fract(q) - 0.5 - (r - 0.5) * 0.3 - float2(0.05 * sin(t * 1.2 + h * 30.0), 0.0);
        float s = (0.2 + 0.16 * r.x) * (1.0 + 0.16 * pulse(beat));
        float2 k = rot(f, 0.2 * sin(t + h * 20.0)) / s;
        k.y -= 0.15;
        float x = k.x;
        float y = k.y + 0.75 * sqrt(abs(x));
        float d = (sqrt(x * x + y * y * 1.25) - 0.75);
        float in_ = 1.0 - smoothstep(-0.03, 0.03, d);
        float3 c = mix(mix(c2, c1, r.y * 0.45), c3, 0.15 + 0.3 * smoothstep(0.0, -0.7, d));
        col = mix(col, c * (0.5 + 0.12 * fi), in_) + c2 * glow(max(d, 0.0), 0.05) * 0.22 * (1.0 - in_);
    }
    return col;
}
