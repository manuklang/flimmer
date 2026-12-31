// Übernimmt die Effektformeln der App in die Webseite: node tools/webseite.js
const fs = require('fs'), path = require('path'), at = p => path.join(__dirname, '..', p);
const src = fs.readFileSync(at('Resources/2-Effects.metal'), 'utf8')
  .replace(/\/\/.*$/gm, '').replace(/\binline\b ?/g, '').replace(/float2x2/g, 'mat2').replace(/float([234])/g, 'vec$1').replace(/\batan2\b/g, 'atan').replace(/\n\s*\n+/g, '\n');
fs.writeFileSync(at('docs/effekte.js'), '// Erzeugt von tools/webseite.js aus Resources/2-Effects.metal\nexport default ' + JSON.stringify(src) + ';\n');
