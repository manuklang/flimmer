// Übernimmt die Effektformeln der App in die Webseite: node tools/webseite.js
const fs = require('fs'), path = require('path'), at = p => path.join(__dirname, '..', p);
const src = ['2-Effects', '2-Loops'].map(n => fs.readFileSync(at(`Resources/${n}.metal`), 'utf8')).join('\n')
  .replace(/\/\/.*$/gm, '').replace(/\binline\b ?/g, '').replace(/float2x2/g, 'mat2').replace(/float([234])/g, 'vec$1').replace(/\batan2\b/g, 'atan').replace(/\n\s*\n+/g, '\n');
fs.writeFileSync(at('docs/effekte.js'), '// Erzeugt von tools/webseite.js aus Resources/2-Effects.metal und 2-Loops.metal\nexport default ' + JSON.stringify(src) + ';\n');
