// Zeichnet die Formeln aus 2-Effects.metal und 2-Loops.metal per WebGL, um sie ohne Mac anzusehen (braucht Playwright mit Chromium).
// node preview.js ausgabe.png     alle Formeln mit Namen
// node preview.js --webseite      docs/flimmer-effekte.jpg: alle Live-Effekte außer dem Rauch, der keine reine Formel ist
const fs = require('fs'), path = require('path');
const { chromium } = require('playwright');
const at = f => path.join(__dirname, '..', f), read = f => fs.readFileSync(at(f), 'utf8'), web = process.argv[2] === '--webseite';
const loops = read('Resources/2-Loops.metal'), model = read('Sources/Model.swift');
const src = (read('Resources/2-Effects.metal') + loops)
  .replace(/\binline\b/g, '').replace(/float2x2/g, 'mat2').replace(/float([234])/g, 'vec$1').replace(/\batan2\b/g, 'atan');
const head = `#version 300 es
precision highp float; precision highp int;
#define TEX2D sampler2D
#define TEX(t,uv) texture(t,uv)
#define saturate(x) clamp(x,0.,1.)
uniform vec2 res; uniform sampler2D maske, schein; out vec4 o;
`;
// Farben und Vorgabe je Effekt stehen in Model.swift
const farben = Object.fromEntries([...model.matchAll(/case \.(\w+): return \[\[(.+?)\], \[(.+?)\], \[(.+?)\]\]/g)].map(m => [m[1], m.slice(2).map(c => `vec3(${c.split(',').map(x => (+x).toFixed(3))})`).join()]));
const vorgabe = Object.fromEntries([...model.split('var defaultPalette')[1].split('default:')[0].matchAll(/case (.+): return \.(\w+)/g)].flatMap(m => m[1].split(', ').map(n => [n.slice(1), m[2]])));
const pal = n => farben[vorgabe[n] || 'neon'];
const L = (n, g, s, r) => `fxLayer(maske,uv,1./res,2.3,1.2,${n},${g},${s},${r},vec3(0.,.8,1.),vec3(1.,.2,.8)).rgb`;
const effekte = [
  ['Feuer', `fxFire(uv,A,3.7,.6,1.,${pal('fire')})`], ['Wasser', `fxWater(uv,A,4.,.6,1.,${pal('water')})`], ['Blasen', `fxBubbles(uv,A,5.,.6,1.,${pal('bubbles')})`],
  ['Matrix-Regen', `fxMatrix(uv,A,6.,.6,1.,${pal('matrix')})`], ['Tunnel', `fxTunnel(uv,A,3.,.1,.6,1.,${pal('tunnel')})`], ['Text', `fxText(maske,schein,uv,A,2.6,.2,1.,.6,1.,${pal('text')})`],
  ...[...loops.matchAll(/^FX\(fx_(\w+)\)/gm)].map(([, n]) => [n, `fx_${n}(uv,A,5.9,11.9,.6,1.,${pal(n)})`])];
const weitere = [
  ...[0, 2, 3, 4].map(s => ['Textstil ' + s, `fxText(maske,schein,uv,A,2.6,.2,${s}.,.6,1.,${pal('text')})`]), ['Neon', L('1.', '0.', '0.', '1.')], ['Glitch', L('0.', '1.', '0.', '1.')],
  ...[1, 4, 5, 6].map(a => ['Bewegung ' + a, `fxMedia(maske,uv,A,A,.7,.1,${a}.,.6,.6,0.).rgb`]), ['Mischen', 'fxBlend(uv.xyx,vec3(.5),9)']];
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 1484, height: 600 } });
  p.on('console', m => m.text().includes('GL Driver Message') || console.log(m.text()));
  await p.setContent('<body style="margin:0;background:#222;font:11px sans-serif;color:#fff;display:grid;align-content:start;grid-template-columns:repeat(7,1fr);gap:4px"></body>');
  await p.evaluate(async ([head, src, shots, web]) => {
    const W = 640, H = 360;
    if (web) document.body.style.background = '#fff';
    const text = blur => { const c = document.createElement('canvas'); c.width = W; c.height = H; const x = c.getContext('2d'); x.fillStyle = '#000'; x.fillRect(0, 0, W, H); x.fillStyle = '#fff'; x.font = '900 120px sans-serif'; x.textAlign = 'center'; x.textBaseline = 'middle'; if (blur) x.filter = 'blur(12px)'; x.fillText('FLIMMER', W / 2, H / 2, W * .9); return c; };
    const c = document.createElement('canvas'); c.width = W; c.height = H; const g = c.getContext('webgl2', { preserveDrawingBuffer: true });
    [text(0), text(1)].forEach((t, i) => { g.activeTexture(g.TEXTURE0 + i); g.bindTexture(g.TEXTURE_2D, g.createTexture()); g.texImage2D(g.TEXTURE_2D, 0, g.RGBA, g.RGBA, g.UNSIGNED_BYTE, t); g.texParameteri(g.TEXTURE_2D, g.TEXTURE_MIN_FILTER, g.LINEAR); g.texParameteri(g.TEXTURE_2D, g.TEXTURE_WRAP_S, g.CLAMP_TO_EDGE); g.texParameteri(g.TEXTURE_2D, g.TEXTURE_WRAP_T, g.CLAMP_TO_EDGE); });
    const sh = (t, s) => { const x = g.createShader(t); g.shaderSource(x, s); g.compileShader(x); if (!g.getShaderParameter(x, g.COMPILE_STATUS)) console.log(g.getShaderInfoLog(x)); return x; };
    for (const [name, s] of shots) {
      const pr = g.createProgram();
      g.attachShader(pr, sh(g.VERTEX_SHADER, '#version 300 es\nvoid main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0,1);}'));
      g.attachShader(pr, sh(g.FRAGMENT_SHADER, head + src + `void main(){vec2 uv=gl_FragCoord.xy/res;uv.y=1.-uv.y;float A=res.x/res.y;o=vec4(${s},1.);}`));
      g.linkProgram(pr); g.useProgram(pr); g.uniform2f(g.getUniformLocation(pr, 'res'), W, H); g.uniform1i(g.getUniformLocation(pr, 'schein'), 1); g.drawArrays(g.TRIANGLES, 0, 3);
      const d = document.createElement('div'), i = new Image(); i.src = c.toDataURL(); i.style.cssText = 'width:100%;display:block'; await i.decode(); d.append(i); if (!web) d.append(name); document.body.append(d);
    }
  }, [head, src, web ? effekte : [...effekte, ...weitere], web]);
  await p.screenshot(web ? { path: at('docs/flimmer-effekte.jpg'), fullPage: true, type: 'jpeg', quality: 84 } : { path: process.argv[2] || 'preview.png', fullPage: true });
  await b.close();
})();
