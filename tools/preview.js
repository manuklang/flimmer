// Zeichnet die Formeln aus 2-Effects.metal per WebGL, um sie ohne Mac anzusehen.
// node preview.js ausgabe.png   (braucht Playwright mit Chromium)
const fs = require('fs'), path = require('path');
const { chromium } = require('playwright');
const src = fs.readFileSync(path.join(__dirname, '../Resources/2-Effects.metal'), 'utf8')
  .replace(/\binline\b/g, '').replace(/float2x2/g, 'mat2').replace(/float([234])/g, 'vec$1').replace(/\batan2\b/g, 'atan');
const head = `#version 300 es
precision highp float; precision highp int;
#define TEX2D sampler2D
#define TEX(t,uv) texture(t,uv)
#define saturate(x) clamp(x,0.,1.)
uniform vec2 res; uniform sampler2D mask, glow; out vec4 o;
`;
const fire = 'vec3(.55,.04,.0),vec3(1.,.42,.03),vec3(1.,.93,.6)', neon = 'vec3(.0,.55,.85),vec3(.75,.2,1.),vec3(.95,.95,1.)', green = 'vec3(.0,.25,.08),vec3(.1,.85,.35),vec3(.85,1.,.9)', sea = 'vec3(.0,.12,.35),vec3(.05,.55,.8),vec3(.8,1.,1.)';
const L = (n, g, s, r) => `fxLayer(mask,uv,1./res,2.3,1.2,${n},${g},${s},${r},vec3(0.,.8,1.),vec3(1.,.2,.8)).rgb`;
const shots = [
  `fxFire(uv,A,3.7,.6,1.,${fire})`, `fxFire(uv,A,9.1,1.,1.,${neon})`, `fxWater(uv,A,4.,.6,1.,${sea})`,
  `fxBubbles(uv,A,5.,.6,1.,${neon})`, `fxMatrix(uv,A,6.,.6,1.,${green})`, `fxTunnel(uv,A,3.,.1,.6,1.,${neon})`,
  ...[0, 1, 2, 3, 4].map(s => `fxText(mask,glow,uv,A,2.6,.2,${s}.,.6,1.,${neon})`),
  L('1.', '0.', '0.', '1.'), L('0.', '1.', '0.', '1.'),
  ...[1, 4, 5, 6].map(a => `fxMedia(mask,uv,A,A,.7,.1,${a}.,.6,.6,0.).rgb`), `fxBlend(uv.xyx,vec3(.5),9)`];
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 1280, height: 1100 } });
  p.on('console', m => console.log(m.text()));
  await p.setContent('<body style="margin:0;background:#222;font:12px sans-serif;color:#fff;display:grid;grid-template-columns:repeat(3,1fr);gap:4px"></body>');
  await p.evaluate(([head, src, shots]) => {
    const W = 640, H = 360;
    const text = blur => { const c = document.createElement('canvas'); c.width = W; c.height = H; const x = c.getContext('2d'); x.fillStyle = '#000'; x.fillRect(0, 0, W, H); x.fillStyle = '#fff'; x.font = '900 120px sans-serif'; x.textAlign = 'center'; x.textBaseline = 'middle'; if (blur) x.filter = 'blur(12px)'; x.fillText('FLIMMER', W / 2, H / 2, W * .9); return c; };
    const c = document.createElement('canvas'); c.width = W; c.height = H; const g = c.getContext('webgl2', { preserveDrawingBuffer: true });
    [text(0), text(1)].forEach((t, i) => { g.activeTexture(g.TEXTURE0 + i); g.bindTexture(g.TEXTURE_2D, g.createTexture()); g.texImage2D(g.TEXTURE_2D, 0, g.RGBA, g.RGBA, g.UNSIGNED_BYTE, t); g.texParameteri(g.TEXTURE_2D, g.TEXTURE_MIN_FILTER, g.LINEAR); g.texParameteri(g.TEXTURE_2D, g.TEXTURE_WRAP_S, g.CLAMP_TO_EDGE); g.texParameteri(g.TEXTURE_2D, g.TEXTURE_WRAP_T, g.CLAMP_TO_EDGE); });
    const sh = (t, s) => { const x = g.createShader(t); g.shaderSource(x, s); g.compileShader(x); if (!g.getShaderParameter(x, g.COMPILE_STATUS)) console.log(g.getShaderInfoLog(x)); return x; };
    for (const s of shots) {
      const pr = g.createProgram();
      g.attachShader(pr, sh(g.VERTEX_SHADER, '#version 300 es\nvoid main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0,1);}'));
      g.attachShader(pr, sh(g.FRAGMENT_SHADER, head + src + `void main(){vec2 uv=gl_FragCoord.xy/res;uv.y=1.-uv.y;float A=res.x/res.y;o=vec4(${s},1.);}`));
      g.linkProgram(pr); g.useProgram(pr); g.uniform2f(g.getUniformLocation(pr, 'res'), W, H); g.uniform1i(g.getUniformLocation(pr, 'glow'), 1); g.drawArrays(g.TRIANGLES, 0, 3);
      const i = new Image(); i.src = c.toDataURL(); i.style.width = '100%'; document.body.append(i);
    }
  }, [head, src, shots]);
  await p.waitForTimeout(500);
  await p.screenshot({ path: process.argv[2] || 'preview.png', fullPage: true });
  await b.close();
})();
