// Bildformeln. Bewusst nur mit Sprachmitteln, die es auch in GLSL gibt (siehe tools/preview.js).
// uv: 0…1, Ursprung oben links. t: bereits mit der Clip-Geschwindigkeit skalierte Zeit. beat: Schläge.

inline float hash21(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

inline float2 hash22(float2 p) { return float2(hash21(p), hash21(p + 71.7)); }

inline float noise2(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + float2(1.0, 0.0)), f.x),
               mix(hash21(i + float2(0.0, 1.0)), hash21(i + float2(1.0, 1.0)), f.x), f.y);
}

inline float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    float2x2 m = float2x2(1.6, 1.2, -1.2, 1.6);
    for (int i = 0; i < 5; i++) {
        v += a * noise2(p);
        p = m * p + 17.3;
        a *= 0.5;
    }
    return v;
}

inline float luma(float3 c) { return dot(c, float3(0.299, 0.587, 0.114)); }

// Schwarz → c1 → c2 → c3
inline float3 ramp(float x, float3 c1, float3 c2, float3 c3) {
    float3 c = c1 * smoothstep(0.0, 0.35, x);
    c = mix(c, c2, smoothstep(0.3, 0.65, x));
    return mix(c, c3, smoothstep(0.65, 1.0, x));
}

inline float3 fxFire(float2 uv, float aspect, float t, float amount, float scale, float3 c1, float3 c2, float3 c3) {
    float2 p = float2((uv.x - 0.5) * aspect, 1.0 - uv.y) / scale;
    float2 q = float2(p.x * 4.2, p.y * 1.9 - t * 1.7);
    float warp = fbm(q * 0.7 + float2(3.0, -t * 0.5));
    float n = fbm(q + float2(warp * 1.1, warp * 0.5));
    float tongues = 0.55 + 0.45 * noise2(float2(p.x * 3.4 + warp, t * 0.9));
    float height = (0.45 + amount * 0.95) * tongues;
    float rise = p.y / height;
    float heat = saturate(1.18 - rise) * 0.75 + (n - 0.5) * (1.1 + rise * 1.3);
    heat *= 1.0 - smoothstep(0.7, 1.6, rise);
    float3 col = ramp(saturate(heat), c1, c2, c3);
    // Funken
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float2 g = float2(p.x * (9.0 + fi * 4.0) + sin(p.y * 5.0 + t + fi) * 0.35, p.y * (5.0 + fi * 2.0) - t * (2.2 + fi * 0.7));
        float2 id = floor(g);
        float2 r = hash22(id + fi * 31.0);
        float2 d = fract(g) - 0.2 - r * 0.6;
        float on = step(0.86 - amount * 0.12, hash21(id * 1.7 + fi * 7.0));
        float s = 0.0022 / (dot(d, d) + 0.0012);
        col += mix(c2, c3, 0.4) * min(s, 1.6) * on * (1.0 - smoothstep(0.3, 1.0, p.y)) * (1.0 - smoothstep(0.1, 0.3, length(d)));
    }
    return col;
}

inline float3 fxWater(float2 uv, float aspect, float t, float amount, float scale, float3 c1, float3 c2, float3 c3) {
    float2 p = float2(uv.x * aspect, uv.y) * 3.2 / scale;
    float2 w = float2(noise2(p * 0.9 + float2(t * 0.3, t * 0.12)), noise2(p * 0.9 + float2(4.7 - t * 0.2, 9.1 + t * 0.22)));
    float2 q = p + (w - 0.5) * (1.0 + amount * 1.4);
    float a = 1.0 - abs(noise2(q * 1.5 + t * 0.25) * 2.0 - 1.0);
    float b = 1.0 - abs(noise2(q * 1.9 - t * 0.21 + 11.0) * 2.0 - 1.0);
    float caustic = pow(a, 5.0) * 0.45 + pow(b, 5.0) * 0.45 + pow(a * b, 4.0) * 1.1;
    float depth = smoothstep(1.1, 0.0, uv.y) * 0.7 + w.x * 0.4;
    float3 col = mix(c1 * 0.25, c2 * 0.65, saturate(depth));
    return col + mix(c2, c3, 0.7) * caustic * (0.35 + amount * 0.9);
}

inline float3 fxBubbles(float2 uv, float aspect, float t, float amount, float scale, float3 c1, float3 c2, float3 c3) {
    float3 col = float3(0.0);
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float size = (8.0 - fi * 1.35) / scale;
        float2 p = float2((uv.x - 0.5) * aspect, uv.y) * size;
        p.x += fi * 3.7;
        p.y += t * (0.55 + fi * 0.12);
        float2 id = floor(p);
        float2 r = hash22(id + fi * 19.0);
        if (hash21(id + fi * 53.0) > 0.2 + amount * 0.6) { continue; }
        float rad = 0.14 + 0.2 * r.x;
        float2 c = float2(0.5 + (r.y - 0.5) * (0.9 - 2.0 * rad) + sin(t * 1.3 + r.x * 40.0) * 0.05, 0.5 + (r.x - 0.5) * (0.9 - 2.0 * rad));
        float2 d = (fract(p) - c) / rad;
        float l = length(d);
        float px = 0.012 * size;
        float inside = 1.0 - smoothstep(1.0 - px / rad * 0.3, 1.0, l);
        float rim = pow(saturate(l), 5.0);
        float ang = atan2(d.y, d.x);
        float irid = 0.5 + 0.5 * sin(ang * 2.0 + l * 6.0 + t * 0.9 + r.x * 20.0);
        float3 tint = mix(mix(c1, c2, irid), c3, 0.5 + 0.5 * sin(ang * 3.0 - t + r.y * 9.0) * 0.6);
        float2 hd = d - float2(-0.38, -0.42);
        float hi = exp(-dot(hd, hd) * 22.0) + 0.35 * exp(-dot(d - float2(0.42, 0.45), d - float2(0.42, 0.45)) * 30.0);
        col += inside * (tint * (rim * 1.1 + 0.07) + hi * 0.9) * (0.45 + fi * 0.14);
    }
    return col;
}

inline float3 fxMatrix(float2 uv, float aspect, float t, float amount, float scale, float3 c1, float3 c2, float3 c3) {
    float3 col = float3(0.0);
    float rows = 34.0 / scale;
    float2 g = float2(uv.x * aspect * rows * 1.5, uv.y * rows);
    float2 id = floor(g);
    float2 f = fract(g);
    for (int i = 0; i < 2; i++) {
        float fi = float(i);
        float r = hash21(float2(id.x, 3.0 + fi * 17.0));
        if (r > 0.35 + amount * 0.65) { continue; }
        float speed = 5.0 + 11.0 * hash21(float2(id.x, 9.0 + fi * 5.0));
        float len = 9.0 + 16.0 * hash21(float2(id.x, 21.0 + fi * 3.0));
        float cycle = rows + len + 6.0;
        float head = t * speed + r * 197.0 + fi * 41.0;
        head = floor(head - cycle * floor(head / cycle));
        float dist = head - id.y;
        if (dist < 0.0 || dist > len) { continue; }
        // Schriftzeichen: 5×7 Punkte, wechselt gelegentlich
        float change = floor(t * 1.5 + hash21(id) * 13.0) * step(0.6, hash21(id + 5.0));
        float2 cell = floor(float2((f.x - 0.14) / 0.72 * 5.0, (f.y - 0.1) / 0.8 * 7.0));
        float on = 0.0;
        if (cell.x >= 0.0 && cell.x < 5.0 && cell.y >= 0.0 && cell.y < 7.0) {
            float strokeH = step(0.62, hash21(float2(cell.y * 3.1 + id.x * 7.0, id.y + change * 11.0)));
            float strokeV = step(0.62, hash21(float2(cell.x * 5.3 + id.x * 3.0 + 50.0, id.y + change * 7.0)));
            on = max(strokeH, strokeV) * step(0.22, hash21(cell + id * 7.0 + change));
        }
        float fade = pow(1.0 - dist / len, 1.6);
        float3 c = mix(c1, c2, fade) * fade;
        if (dist < 1.0) { c = mix(c2, c3, 0.8) * 1.3; }
        col = max(col, c * (on + 0.07));
    }
    return col;
}

inline float3 fxTunnel(float2 uv, float aspect, float t, float beat, float amount, float scale, float3 c1, float3 c2, float3 c3) {
    float2 p = (uv - 0.5) * float2(aspect, 1.0) / scale;
    p += 0.09 * float2(sin(t * 0.41), cos(t * 0.33));
    float r = length(p) + 0.0001;
    float a = atan2(p.y, p.x) / 6.2831853;
    float z = 0.32 / r;
    float pulse = pow(1.0 - fract(beat), 3.0);
    float3 col = float3(0.0);
    // leuchtende Ringe und Längsstreben
    float tw = a + z * 0.045 + t * 0.03;
    float ring = pow(0.5 + 0.5 * cos((z + t * 1.1) * 6.2831853), 14.0);
    float beam = pow(0.5 + 0.5 * cos(tw * 6.2831853 * 8.0), 24.0);
    float fog = exp(-z * 0.33);
    float hue = 0.5 + 0.5 * sin(z * 1.4 + t * 0.6 + sin(a * 6.2831853) * 1.5);
    col += mix(c1, c2, hue) * (ring * 0.9 + beam * 0.55) * fog * (0.7 + 0.5 * pulse);
    col += mix(c2, c1, hue) * 0.12 * fog * noise2(float2(fract(a + 0.5) * 24.0, z * 4.0 + t * 4.0));
    // Sternstreifen
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float n = 46.0 + fi * 30.0;
        float sector = floor((a + 0.5) * n);
        float h = hash21(float2(sector, fi * 13.0));
        float across = abs(fract((a + 0.5) * n) - 0.5) * 2.0;
        float along = fract(z * 0.35 + t * (0.5 + h * 0.9) + h * 17.0);
        float streak = smoothstep(0.75, 1.0, along) * (1.0 - smoothstep(0.1, 0.55, across));
        col += mix(c2, c3, 0.7) * streak * step(1.0 - 0.2 - amount * 0.55, hash21(float2(sector, fi + 40.0))) * smoothstep(0.02, 0.3, r) * 0.9;
    }
    return col + c3 * exp(-r * 13.0) * (0.35 + 0.5 * pulse);
}

// mask: scharfer Text, glow: derselbe Text weichgezeichnet. style: 0 LED, 1 Neon, 2 Titel, 3 Welle, 4 Glitch
inline float3 fxText(TEX2D mask, TEX2D glow, float2 uv, float aspect, float t, float beat, float style, float amount, float scale, float3 c1, float3 c2, float3 c3) {
    float2 p = (uv - 0.5) / scale + 0.5;
    float grad = saturate(p.y * 1.6 - 0.3);
    if (style < 0.5) {
        float rows = 72.0;
        float2 g = float2(uv.x * aspect, uv.y) * rows;
        float2 c = (floor(g) + 0.5) / rows / float2(aspect, 1.0);
        float lit = smoothstep(0.3, 0.6, TEX(mask, (c - 0.5) / scale + 0.5).r);
        float dotShape = 1.0 - smoothstep(0.4, 0.52, length(fract(g) - 0.5));
        float sweep = 0.75 + 0.25 * sin(c.x * 9.0 - t * 4.0);
        float3 on = mix(c2, c3, 0.35) * sweep * 1.5;
        return dotShape * (on * lit + c1 * 0.05) + c2 * TEX(glow, p).r * 0.35 * amount;
    }
    if (style < 1.5) {
        float flick = (0.9 + 0.1 * sin(t * 2.6)) * (1.0 - 0.35 * step(0.965, hash21(float2(floor(t * 14.0), 3.0))));
        float m = TEX(mask, p).r;
        float gl = TEX(glow, p).r;
        float tube = smoothstep(0.35, 0.75, m);
        return flick * (mix(c2, c3, 0.75) * tube + mix(c1, c2, gl) * gl * (0.7 + amount * 1.3) + c1 * pow(gl, 0.5) * 0.18 * amount);
    }
    if (style < 2.5) {
        float m = TEX(mask, p).r;
        float shine = exp(-pow((p.x + p.y * 0.25 - fract(t * 0.22) * 1.9 + 0.35) * 9.0, 2.0));
        return m * (mix(c3, c2, grad) + shine * (0.3 + amount * 0.6));
    }
    if (style < 3.5) {
        float2 q = p;
        q.y += sin(p.x * 11.0 - t * 3.2) * 0.07 * amount;
        float m = TEX(mask, q).r;
        float e = TEX(mask, q + float2(0.0, 0.02)).r;
        return m * mix(c2, c3, 0.5 + 0.5 * sin(p.x * 8.0 - t * 2.0)) + e * (1.0 - m) * c1 * 0.7;
    }
    float tick = floor(t * 11.0);
    float burst = step(0.45, hash21(float2(tick, 1.0)));
    float row = floor(p.y * 26.0);
    float shift = (hash21(float2(row, tick)) - 0.5) * 0.16 * amount * burst * step(0.6, hash21(float2(row, tick + 9.0)));
    float split = 0.004 + 0.012 * amount * burst;
    float2 q = p + float2(shift, 0.0);
    float r = TEX(mask, q + float2(split, 0.0)).r;
    float g = TEX(mask, q).r;
    float b = TEX(mask, q - float2(split, 0.0)).r;
    float3 col = float3(r, 0.0, 0.0) * c2 * 1.2 + float3(0.0, 0.0, b) * c1 * 1.2 + c3 * g;
    return col * (0.88 + 0.12 * sin(uv.y * 900.0));
}

// Bilder, Logos und Videos. Ergebnis ist mit Alpha vormultipliziert.
// anim: 0 Fest, 1 Puls, 2 Schweben, 3 Drehen 2D, 4 Drehen 3D, 5 Abprallen, 6 Glitch
inline float4 fxMedia(TEX2D tex, float2 uv, float aspect, float texAspect, float t, float beat, float anim, float amount, float scale, float fillMode) {
    float2 p = (uv - 0.5) * float2(aspect, 1.0);
    float h = mix(min(1.0, aspect / texAspect), max(1.0, aspect / texAspect), fillMode) * scale;
    float split = 0.0;
    if (anim > 0.5 && anim < 1.5) { h *= 1.0 + 0.3 * amount * pow(1.0 - fract(beat), 2.5); }
    if (anim > 1.5 && anim < 2.5) { p -= float2(sin(t * 0.8) * 0.09, sin(t * 1.3) * 0.07) * (0.4 + amount); }
    if (anim > 2.5 && anim < 3.5) {
        float c = cos(t * 0.8);
        float s = sin(t * 0.8);
        p = float2(p.x * c + p.y * s, p.y * c - p.x * s);
    }
    if (anim > 3.5 && anim < 4.5) {
        float c = cos(t);
        float s = sin(t);
        float den = c * 2.0 - p.x * s;
        if (abs(den) < 0.02) { return float4(0.0); }
        float x = p.x * 2.0 / den;
        float z = 2.0 + x * s;
        if (z < 0.1) { return float4(0.0); }
        p = float2(x, p.y * z * 0.5);
    }
    if (anim > 4.5 && anim < 5.5) {
        float2 room = max(float2(aspect, 1.0) * 0.5 - float2(h * texAspect, h) * 0.5, float2(0.0));
        float2 tri = abs(fract(float2(t * 0.11, t * 0.17 + 0.2)) * 2.0 - 1.0) * 2.0 - 1.0;
        p -= tri * room;
    }
    if (anim > 5.5) {
        float tick = floor(t * 12.0);
        float burst = step(0.5, hash21(float2(tick, 2.0)));
        float row = floor(uv.y * 30.0);
        p.x += (hash21(float2(row, tick)) - 0.5) * 0.3 * amount * burst * step(0.65, hash21(float2(row, tick + 4.0)));
        split = 0.02 * amount * burst;
    }
    float2 q = p / float2(h * texAspect, h) + 0.5;
    float2 edge = smoothstep(float2(0.0), float2(0.002), q) * smoothstep(float2(0.0), float2(0.002), 1.0 - q);
    float4 c = TEX(tex, q);
    if (split > 0.0) {
        float4 cr = TEX(tex, q + float2(split, 0.0));
        float4 cb = TEX(tex, q - float2(split, 0.0));
        c = float4(cr.r, c.g, cb.b, max(c.a, max(cr.a, cb.a)));
    }
    return c * edge.x * edge.y;
}

// Ebenen-Effekte
inline float4 fxLayer(TEX2D tex, float2 uv, float2 px, float t, float beat, float neon, float glitch, float strobe, float rate, float3 c1, float3 c2) {
    float2 q = uv;
    float split = 0.0;
    if (glitch > 0.001) {
        float tick = floor(t * 13.0);
        float burst = step(1.0 - 0.35 - glitch * 0.6, hash21(float2(tick, 7.0)));
        float row = floor(uv.y * (12.0 + 26.0 * hash21(float2(tick, 5.0))));
        q.x = fract(q.x + (hash21(float2(row, tick)) - 0.5) * 0.35 * glitch * burst * step(0.7, hash21(float2(row, tick + 3.0))));
        split = 0.018 * glitch * (0.35 + burst);
    }
    float4 c = TEX(tex, q);
    if (split > 0.0) {
        float4 cr = TEX(tex, q + float2(split, 0.0));
        float4 cb = TEX(tex, q - float2(split, 0.0));
        c = float4(cr.r, c.g, cb.b, max(c.a, max(cr.a, cb.a)));
    }
    if (neon > 0.001) {
        float edge = 0.0;
        float halo = 0.0;
        for (int i = 1; i < 4; i++) {
            float2 o = px * (float(i) * float(i) * 1.5);
            float gx = luma(TEX(tex, q + float2(o.x, 0.0)).rgb) - luma(TEX(tex, q - float2(o.x, 0.0)).rgb);
            float gy = luma(TEX(tex, q + float2(0.0, o.y)).rgb) - luma(TEX(tex, q - float2(0.0, o.y)).rgb);
            float g = length(float2(gx, gy));
            if (i == 1) { edge = g; }
            halo += g / 3.0;
        }
        float3 tint = mix(c1, c2, 0.5 + 0.5 * sin(uv.x * 4.0 + uv.y * 3.0 + t * 1.4));
        float3 glow = tint * (saturate(edge * 3.0) * 1.2 + halo * 1.3) + saturate(edge * 4.0 - 1.0) * 0.6;
        glow = saturate(glow + c.rgb * 0.12);
        c = mix(c, float4(glow, max(c.a * 0.5, max(glow.r, max(glow.g, glow.b)))), neon);
    }
    return c * mix(1.0, step(fract(beat * rate), 0.5), strobe);
}

// Reihenfolge wie enum BlendMode in Model.swift
inline float3 fxBlend(float3 b, float3 s, int mode) {
    if (mode == 1) { return min(b + s, float3(1.0)); }
    if (mode == 2) { return b * s; }
    if (mode == 3) { return 1.0 - (1.0 - b) * (1.0 - s); }
    if (mode == 4) { return mix(2.0 * b * s, 1.0 - 2.0 * (1.0 - b) * (1.0 - s), step(float3(0.5), b)); }
    if (mode == 5) { return min(b, s); }
    if (mode == 6) { return max(b, s); }
    if (mode == 7) { return abs(b - s); }
    if (mode == 8) { return b + s - 2.0 * b * s; }
    if (mode == 9) { return (1.0 - 2.0 * s) * b * b + 2.0 * s * b; }
    if (mode == 10) { return max(b - s, float3(0.0)); }
    return s;
}
