// LED-Wand im Kopf der Seite: Effekt in echter LED-Auflösung rechnen, dann als Leuchtpunkte zeichnen
import formeln from './effekte.js';

const canvas = document.querySelector('#wand'), pitch = document.querySelector('#pitch'), info = document.querySelector('#info'), stop = document.querySelector('#stop');
const pitches = [10, 8, 6, 5, 4.81, 3.91, 2.98, 2.6, 2, 1.95, 1.56, 1.25];
const neon = 'vec3(.0,.55,.85),vec3(.75,.2,1.),vec3(.95,.95,1.)';
const magenta = 'vec3(.35,.0,.45),vec3(1.,.12,.55),vec3(1.,.8,.9)';
const effekte = {
  tunnel: `fxTunnel(uv,2.,t,t*.5,.6,1.,${neon})`,
  feuer: `fxFire(uv,2.,t,.6,1.,vec3(.55,.04,.0),vec3(1.,.42,.03),vec3(1.,.93,.6))`,
  wasser: `fxWater(uv,2.,t,.6,1.,vec3(.0,.12,.35),vec3(.05,.55,.8),vec3(.8,1.,1.))`,
  blasen: `fxBubbles(uv,2.,t,.6,1.,${neon})`,
  matrix: `fxMatrix(uv,2.,t,.6,1.,vec3(.0,.25,.08),vec3(.1,.85,.35),vec3(.85,1.,.9))`,
  text: `fxText(maske,schein,uv,2.,t,t*.5,3.,.6,1.,${neon})`,
  synthwave: `fx_synthwave(uv,2.,t,t*.5,.6,1.,${magenta})`,
  kaleidoskop: `fx_kaleidoscope(uv,2.,t,t*.5,.6,1.,${neon})`,
  disco: `fx_disco(uv,2.,t,t*.5,.6,1.,${neon})`,
  waben: `fx_honeycomb(uv,2.,t,t*.5,.6,1.3,${neon})`,
  sterne: `fx_stars(uv,2.,t,t*.5,.6,1.5,${neon})`,
  equalizer: `fx_equalizer(uv,2.,t,t*.5,.6,1.,${neon})`,
};
const g = canvas.getContext('webgl2', { alpha: false });
const kopf = `#version 300 es
precision highp float; precision highp int;
#define TEX2D sampler2D
#define TEX(t,uv) texture(t,uv)
#define saturate(x) clamp(x,0.,1.)
uniform vec2 res, leds; uniform float t; uniform sampler2D maske, schein, bild; out vec4 o;
`;
function programm(body) {
  const p = g.createProgram();
  for (const [art, text] of [[g.VERTEX_SHADER, '#version 300 es\nvoid main(){vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(p*2.-1.,0,1);}'], [g.FRAGMENT_SHADER, kopf + body]]) {
    const s = g.createShader(art);
    g.shaderSource(s, text); g.compileShader(s); g.attachShader(p, s);
  }
  g.linkProgram(p);
  if (!g.getProgramParameter(p, g.LINK_STATUS)) throw new Error('Shader');
  g.useProgram(p);
  ['maske', 'schein', 'bild'].forEach((n, i) => g.uniform1i(g.getUniformLocation(p, n), i));
  return { p, res: g.getUniformLocation(p, 'res'), leds: g.getUniformLocation(p, 'leds'), t: g.getUniformLocation(p, 't') };
}
function textur(i, quelle, filter) {
  const x = g.createTexture();
  g.activeTexture(g.TEXTURE0 + i); g.bindTexture(g.TEXTURE_2D, x);
  if (quelle) g.texImage2D(g.TEXTURE_2D, 0, g.RGBA, g.RGBA, g.UNSIGNED_BYTE, quelle);
  for (const [k, v] of [[g.TEXTURE_MIN_FILTER, filter], [g.TEXTURE_MAG_FILTER, filter], [g.TEXTURE_WRAP_S, g.CLAMP_TO_EDGE], [g.TEXTURE_WRAP_T, g.CLAMP_TO_EDGE]]) g.texParameteri(g.TEXTURE_2D, k, v);
  return x;
}
function schrift(weich) {
  const c = Object.assign(document.createElement('canvas'), { width: 1024, height: 512 }), x = c.getContext('2d');
  x.fillRect(0, 0, 1024, 512);
  x.fillStyle = '#fff'; x.font = '900 190px Anybody, sans-serif'; x.textAlign = 'center'; x.textBaseline = 'middle';
  if (weich) x.filter = 'blur(18px)';
  x.fillText('FLIMMER', 512, 256, 900);
  return c;
}

if (g) start(); else document.querySelector('.regler').hidden = true;

async function start() {
  await document.fonts.load('900 190px Anybody').catch(() => {});
  textur(0, schrift(false), g.LINEAR); textur(1, schrift(true), g.LINEAR);
  const bild = textur(2, null, g.NEAREST), puffer = g.createFramebuffer(), fertig = {};
  const punkte = programm(`void main(){
    vec2 q=gl_FragCoord.xy/res*leds; vec3 c=TEX(bild,(floor(q)+.5)/leds).rgb;
    float groesse=res.x/leds.x, d=length(fract(q)-.5);
    float punkt=smoothstep(.46,.46-1.2/groesse,d)*1.25+.05;
    c*=mix(1.,punkt,smoothstep(2.5,5.,groesse));
    vec2 naht=abs(fract(gl_FragCoord.xy/res*vec2(4.,2.)+.5)-.5)*res/vec2(4.,2.);
    c*=.55+.45*step(1.,min(naht.x,naht.y)); o=vec4(c,1.);}`);
  let name = 'tunnel', leds = [0, 0], zeit = 3, letzte = 0, sichtbar = true, rahmen = 0;
  let laeuft = !matchMedia('(prefers-reduced-motion: reduce)').matches;

  function zeichne() {
    const e = fertig[name] ??= programm(formeln + `void main(){vec2 uv=gl_FragCoord.xy/res;uv.y=1.-uv.y;o=vec4(${effekte[name]},1.);}`);
    g.bindFramebuffer(g.FRAMEBUFFER, puffer); g.viewport(0, 0, ...leds);
    g.useProgram(e.p); g.uniform2f(e.res, ...leds); g.uniform1f(e.t, zeit); g.activeTexture(g.TEXTURE2); g.bindTexture(g.TEXTURE_2D, null); g.drawArrays(g.TRIANGLES, 0, 3);
    g.bindTexture(g.TEXTURE_2D, bild);
    g.bindFramebuffer(g.FRAMEBUFFER, null); g.viewport(0, 0, canvas.width, canvas.height);
    g.useProgram(punkte.p); g.uniform2f(punkte.res, canvas.width, canvas.height); g.uniform2f(punkte.leds, ...leds); g.drawArrays(g.TRIANGLES, 0, 3);
  }
  function schritt(jetzt) {
    rahmen = 0;
    if (!laeuft || !sichtbar) return;
    zeit += Math.min(0.05, (jetzt - letzte) / 1000); letzte = jetzt;
    zeichne();
    rahmen = requestAnimationFrame(schritt);
  }
  const weiter = () => { if (!rahmen) { letzte = performance.now(); rahmen = requestAnimationFrame(schritt); } };
  function groesse() {
    const k = Math.min(devicePixelRatio, 2), w = Math.round(canvas.clientWidth * k);
    if (w && w !== canvas.width) { canvas.width = w; canvas.height = Math.round(w / 2); zeichne(); }
  }
  function neuerPitch() {
    const mm = pitches[pitch.value], n = Math.round(1000 / mm / 2);
    leds = [n * 2, n];
    g.activeTexture(g.TEXTURE2); g.bindTexture(g.TEXTURE_2D, bild);
    g.texImage2D(g.TEXTURE_2D, 0, g.RGBA, ...leds, 0, g.RGBA, g.UNSIGNED_BYTE, null);
    g.bindFramebuffer(g.FRAMEBUFFER, puffer); g.framebufferTexture2D(g.FRAMEBUFFER, g.COLOR_ATTACHMENT0, g.TEXTURE_2D, bild, 0);
    const label = 'P' + mm.toLocaleString('de');
    info.textContent = `${label}: ${leds[0]} × ${leds[1]} Leuchtpunkte auf 1 × 0,5 m`;
    pitch.setAttribute('aria-valuetext', label);
    zeichne();
  }
  const knopf = () => { stop.textContent = laeuft ? 'Anhalten' : 'Abspielen'; };
  neuerPitch(); groesse(); knopf(); weiter();
  pitch.addEventListener('input', neuerPitch);
  stop.addEventListener('click', () => { laeuft = !laeuft; knopf(); weiter(); });
  for (const r of document.querySelectorAll('[name=effekt]')) {
    r.addEventListener('change', () => { name = r.value; zeichne(); });
    if (r.checked) { name = r.value; zeichne(); }
  }
  new ResizeObserver(groesse).observe(canvas);
  new IntersectionObserver(([e]) => { sichtbar = e.isIntersecting; weiter(); }).observe(canvas);
}
