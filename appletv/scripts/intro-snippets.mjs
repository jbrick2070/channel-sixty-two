// Copies the app's own code between "// intro:begin <name>" and "// intro:end" into snippets.json,
// for the falling code in the intro. Nothing outside those marks can reach the screen.
//   node appletv/scripts/intro-snippets.mjs [--check]
//   node appletv/scripts/intro-snippets.mjs --from <folder> --ext py,js    your own code, in any language
// The marks are comments, so they can also start with "#", "--", ";" or "'".
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const app = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../app/Channel62TV');
const out = path.join(app, 'Resources/snippets.json');
const option = (name) => (process.argv.includes(name) ? process.argv[process.argv.indexOf(name) + 1] : null);
const from = path.resolve(option('--from') ?? app), kinds = (option('--ext') ?? 'swift').split(',').map((e) => `.${e.replace(/^\./, '')}`);
const snippets = {};
const files = fs.readdirSync(from, { recursive: true }).filter((f) => kinds.includes(path.extname(f)) && !f.includes('node_modules')).sort();
for (const file of files) {
  let name = null, comment = '//';
  for (const line of fs.readFileSync(path.join(from, file), 'utf8').split(/\r?\n/)) {
    const begin = line.match(/^\s*(\/\/|#|--|;|') ?intro:begin (\w+)/);
    if (begin) { if (name) throw new Error(`${file}: ${begin[2]} begins inside ${name}`); [, comment, name] = begin; snippets[name] ??= []; continue; }
    if (/^\s*(\/\/|#|--|;|') ?intro:end/.test(line)) { if (!name) throw new Error(`${file}: an end without a begin`); name = null; continue; }
    if (name && line.trim() && !line.trim().startsWith(comment)) snippets[name].push(line.trimEnd());
  }
  if (name) throw new Error(`${file}: ${name} never ends`);
}
if (!Object.keys(snippets).length) throw new Error(`No code marked with intro:begin in ${from}`);
const text = JSON.stringify(snippets, null, 1) + '\n';
if (process.argv.includes('--check')) {
  if (!fs.existsSync(out) || fs.readFileSync(out, 'utf8') !== text) { console.error('snippets.json is out of date. Run: node appletv/scripts/intro-snippets.mjs'); process.exit(1); }
} else fs.writeFileSync(out, text);
console.log(`${Object.keys(snippets).length} pieces of code: ${Object.keys(snippets).join(', ')}`);
