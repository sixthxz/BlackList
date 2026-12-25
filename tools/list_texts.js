// Lists every text the addon shows through L[...] (Locale.lua), in English, and checks the
// Locale_*.lua files: texts missing, left over, or with other %d/%s marks than the English.
// Usage: node tools/list_texts.js [--list]   (needs luaparse; LUAPARSE is its path when it is not installed here)
const fs = require('fs'), path = require('path');
const lp = require(process.env.LUAPARSE || 'luaparse');
const root = path.join(__dirname, '..');
const code = ['Core', 'Guard', 'Keys', 'Keystone', 'UI', 'Settings', 'Menu'];
const parse = (f, on) => lp.parse(fs.readFileSync(path.join(root, f), 'utf8'), { luaVersion: '5.1', encodingMode: 'none', comments: false, onCreateNode: on });
const str = n => n && n.type === 'StringLiteral' ? new Function('return ' + n.raw.replace(/\n/g, '\\n'))() : null;
const texts = new Set(), add = t => { if (t) texts.add(t); };
const strings = n => { // every string under a node, for the tables shown later through L[...]
  if (!n || typeof n !== 'object') return;
  if (Array.isArray(n)) return n.forEach(strings);
  if (n.type === 'TableKeyString') { if (['label', 'sub', 'header'].includes(n.key.name)) add(str(n.value)); return; }
  if (n.type === 'StringLiteral') return;
  for (const k in n) if (k !== 'loc') strings(n[k]);
};
for (const f of code) parse(f + '.lua', n => {
  if (n.type === 'IndexExpression' && n.base.type === 'Identifier' && n.base.name === 'L') {
    const pick = e => { if (e.type === 'StringLiteral') add(str(e)); };
    pick(n.index);
  }
  if (n.type === 'CallExpression' && /^Amount$/.test((n.base.identifier || {}).name || '') && n.arguments.length === 3) n.arguments.slice(1).forEach(a => add(str(a)));
  if (n.type === 'LocalStatement') {
    const name = n.variables[0].name, v = n.init[0];
    if (['BLOCK_TOGGLES', 'MYTHIC_TOGGLES'].includes(name)) strings(v);
    if (['MYTHIC_SECTIONS', 'RANGES'].includes(name)) v.fields.forEach(x => add(str(x.value)));
    if (['HELP'].includes(name)) v.fields.forEach(x => add(str(x.value.fields[1].value)));
    if (['GUIDE'].includes(name)) v.fields.forEach(x => x.value.fields.slice(1).forEach(y => add(str(y.value))));
    if (name === 'rows' && f === 'Menu') v.fields.forEach(x => { const y = x.value.fields; if (y[0].value.type === 'NumericLiteral') add(str(y[1].value)); });
  }
});
// The dungeons, through BL:DungeonName.
['Eye of Azshara', 'Darkheart Thicket', 'Black Rook Hold', 'Halls of Valor', "Neltharion's Lair", 'Vault of the Wardens', 'Maw of Souls', 'The Arcway', 'Court of Stars', 'Return to Karazhan: Lower', 'Cathedral of Eternal Night', 'Return to Karazhan: Upper', 'Seat of the Triumvirate'].forEach(add);
// Values shown through L[variable].
['Automatic', 'Performance', 'Target', 'Name', 'Chat', 'Tank', 'Healer', 'DPS', 'Whisper', 'Say', 'Party', 'Raid', 'Raid Warning', 'Instance', 'System',
  'kicked', 'left', 'offline', 'AFK', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'].forEach(add);
if (process.argv.includes('--list')) { console.log(JSON.stringify([...texts], null, 1)); process.exit(); }
// Left in English on purpose (players say them so in every language, or they are only numbers).
const KEEP = new Set(['+%d chest player', 'Tank', 'Healer', 'DPS', 'AFK', '1200 - 1399', '1000 - 1199', '706 - 999', '0 - 705']);
let bad = 0; const marks = s => (s.replace(/%%/g, '').match(/%[+.\d]*[a-z]/g) || []).join(' ');
for (const f of fs.readdirSync(root).filter(f => /^Locale_\w+\.lua$/.test(f))) {
  const have = {};
  parse(f, n => { if (n.type === 'TableKey' && str(n.key) !== null) { if (str(n.key) in have) { console.log(f, 'twice:', str(n.key)); bad++; } have[str(n.key)] = str(n.value); } });
  for (const t of texts) if (!(t in have) && !KEEP.has(t)) { console.log(f, 'missing:', t); bad++; }
  for (const t in have) {
    if (!texts.has(t.replace(/\|few$/, ''))) { console.log(f, 'left over:', t); bad++; }
    else if (marks(t) !== marks(have[t])) { console.log(f, 'other marks:', t, '->', have[t]); bad++; }
  }
  console.log(f + ':', Object.keys(have).length, 'texts');
}
console.log(texts.size, 'texts in English,', bad, 'problems'); process.exit(bad ? 1 : 0);
