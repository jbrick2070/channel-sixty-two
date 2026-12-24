// Writes the app's two string catalogs from languages/*.json.
//   node appletv/scripts/make-languages.mjs           write them
//   node appletv/scripts/make-languages.mjs --check   also lists every text in the feed that has no translation yet
//
// languages/app.json     every text of the app itself, with a note on where it's used
// languages/<code>.json  the translations: { "app": {English: …}, "feed": {English: …} }
// "feed" has the rows, labels, languages and descriptions. They are found by their English text, so a text that
// changes in the feed shows up in English until it's translated again.
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const here = fileURLToPath(new URL('../', import.meta.url));
const read = file => JSON.parse(readFileSync(here + file, 'utf8'));
const notes = read('languages/app.json');
const codes = readdirSync(here + 'languages').filter(f => f !== 'app.json' && f.endsWith('.json')).map(f => f.slice(0, -5)).sort();
const words = Object.fromEntries(codes.map(code => [code, read(`languages/${code}.json`)]));

// What the feed says today.
const feed = new Set();
for (const section of read('app/Channel62TV/Resources/feed.json').sections) for (const row of section.rows) {
  const films = row.items.filter(i => !i.playAlong && !i.liveShow && /^https:/.test(i.streamUrl ?? ''));
  if (films.length) feed.add(row.title);
  for (const i of films) for (const text of [i.category, i.language, i.description]) if (text) feed.add(text);
}

const problems = [];
const holes = text => (text.match(/%(\d\$)?(@|lld)/g) ?? []).map(h => h.replace(/\d\$/, '')).sort().join();
function catalog(texts, kind, note) {
  const strings = {};
  for (const text of [...texts].sort()) {
    const localizations = {};
    for (const code of codes) {
      const value = words[code][kind][text];
      if (!value) { problems.push(`${code}: no translation of "${text.slice(0, 90)}"`); continue; }
      if (kind === 'app' && holes(value) !== holes(text)) problems.push(`${code}: other placeholders in "${value}"`);
      localizations[code] = { stringUnit: { state: 'translated', value } };
    }
    // Swift asks for "%@ of %@"; the translations number them, because the order can change.
    strings[text.replace(/%\d\$/g, '%')] = { ...(note?.[text] && { comment: note[text] }), extractionState: 'manual', localizations };
  }
  return JSON.stringify({ sourceLanguage: 'en', strings, version: '1.0' }, null, 2) + '\n';
}
writeFileSync(here + 'app/Channel62TV/Localizable.xcstrings', catalog(Object.keys(notes), 'app', notes));
writeFileSync(here + 'app/Channel62TV/Channel.xcstrings', catalog(feed, 'feed'));
console.log(`${Object.keys(notes).length} texts of the app and ${feed.size} of the feed, in English and ${codes.length} more languages.`);
if (problems.length) {
  console.log(`${problems.length} still open:`);
  for (const p of process.argv.includes('--check') ? problems : problems.slice(0, 5)) console.log('  ' + p);
  if (process.argv.includes('--check')) process.exitCode = 1;
}
