// Cuts the intro's film clips (with their real caption tracks) and writes the data files the app carries.
//   node appletv/scripts/make-intro-media.mjs [--data-only | --only <clip name>]
//   node appletv/scripts/make-intro-media.mjs --sums     only new checksums, after you swapped a clip by hand
// Needs ffmpeg. Lengths come from Bunny through the read-only bunny-stream helper.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';
import { readFeed, allItems } from '../../scripts/lib/feed.mjs';

const run = promisify(execFile);
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const out = path.join(root, 'appletv/app/Channel62TV/Resources');
const bunny = process.env.BUNNY_HELPER || path.join(process.env.USERPROFILE || process.env.HOME, '.gemini/config/plugins/bunny-stream/skills/bunny-stream/bunny.js');
const LIBRARY = '825880';
const CLIP = 8;

// name, film, where each part starts (seconds) and how long it is
const CLIPS = [
  { name: 'clip-manhattan', film: 'featured-big-banana-ru', parts: [[59, CLIP]], captions: true },
  { name: 'clip-snake', film: 'art-year-of-the-snake', parts: [[96, CLIP]] },
  { name: 'clip-demoscene', film: 'demo-claude-demoscene', parts: [[3, 3], [18, 3], [38, 3]] },
  { name: 'clip-penguin', film: 'art-deja-vu', parts: [[29, CLIP]] },
  { name: 'clip-ski', film: 'art-codex-olympia', parts: [[424.5, 4.8]] },
  { name: 'clip-golden-preview', film: 'golden-gate-glide', parts: [[78, CLIP]] },
  { name: 'clip-golden-open', film: 'golden-gate-glide', parts: [[7, CLIP]] },
  // The end of the station's own music video. The cut to the poodle, 1.53 s in, falls on "We like you!".
  { name: 'clip-welikeyou', film: 'ch62-we-like-you', local: 'docs/media/channel62-we-like-you.mp4', parts: [[215.47, 6]] },
];
const ISO = { en: 'eng', hi: 'hin', ru: 'rus', th: 'tha', zu: 'zul' };
// Films shown in the "your own list" and "on air" demos.
const POSTERS = {
  sixtyTwo: ['shakespeare-en-words-physics', 'shakespeare-en-atoms-empires', 'demo-claude-vj-mcp', 'art-the-45-test-truthclock', 'demo-otr-engine', 'featured-false-badge', 'featured-the-false-badge', 'demo-hybrid-cinema-arch', 'featured-archival-reconstruction-pipeline'],
  half: ['art-night-bike-la', 'golden-gate-glide', 'art-bananaland', 'deep-after-hours', 'art-taipei-film', 'art-hyperlane-delays', 'deep-fluxxulf-deep', 'art-year-of-the-snake'],
  row: ['featured-doorbell-under-fifth-avenue', 'featured-christmas-yokai', 'featured-soft-city-hardens', 'featured-kids-spot-the-clue', 'featured-megatripolis-mirage'],
};

function writeSums() {
  const sums = {};
  for (const c of CLIPS) sums[c.name] = crypto.createHash('sha256').update(fs.readFileSync(path.join(out, `${c.name}.mp4`))).digest('hex');
  fs.writeFileSync(path.join(out, 'clips.json'), JSON.stringify(sums, null, 1));
}
if (process.argv.includes('--sums')) { writeSums(); console.log(`${CLIPS.length} checksums written`); process.exit(0); }

const feed = readFeed();
const items = new Map();
for (const { item } of allItems(feed)) if (!items.has(item.id)) items.set(item.id, item);
const guidOf = (item) => item.streamUrl.match(/b-cdn\.net\/([0-9a-f-]{36})\//)?.[1];
const localCaption = (url) => path.join(root, 'docs', url.split('/channel-sixty-two/')[1]);
const toSeconds = (t) => { const [h, m, s] = t.trim().replace(',', '.').split(':').map(Number); return h * 3600 + m * 60 + s; };
const toStamp = (s) => { const ms = Math.round(s * 1000); const p = (n, w = 2) => String(n).padStart(w, '0'); return `${p(Math.floor(ms / 3600000))}:${p(Math.floor(ms / 60000) % 60)}:${p(Math.floor(ms / 1000) % 60)},${p(ms % 1000, 3)}`; };

function readCaptions(file) {
  const lines = [];
  for (const block of fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '').replace(/\r/g, '').split(/\n\n+/)) {
    const rows = block.split('\n');
    const at = rows.findIndex((r) => r.includes('-->'));
    if (at < 0) continue;
    const [from, to] = rows[at].split('-->');
    lines.push({ from: toSeconds(from), to: toSeconds(to.trim().split(' ')[0]), text: rows.slice(at + 1).join('\n').trim() });
  }
  return lines;
}

// The MP4 copy when Bunny has one, otherwise the stream itself.
async function bestSource(playlist) {
  for (const size of ['1080p', '720p']) {
    const url = playlist.replace('playlist.m3u8', `play_${size}.mp4`);
    if ((await fetch(url, { headers: { Range: 'bytes=0-0' } })).ok) return url;
  }
  return playlist;
}

async function cut(clip, tmp) {
  const film = items.get(clip.film);
  const source = clip.local ? path.join(root, clip.local) : await bestSource(film.streamUrl);
  const args = ['-y', '-v', 'error'];
  for (const [start, length] of clip.parts) args.push('-ss', String(start), '-t', String(length), '-i', source);
  const n = clip.parts.length;
  const total = clip.parts.reduce((a, [, l]) => a + l, 0);
  const tracks = clip.captions ? film.subtitleTracks.map((t) => ({ code: path.basename(t.url, '.srt'), file: localCaption(t.url) })) : [];
  for (const t of tracks) {
    const [start] = clip.parts[0];
    const file = path.join(tmp, `${clip.name}-${t.code}.srt`);
    const inside = readCaptions(t.file).filter((l) => l.to > start && l.from < start + total);
    fs.writeFileSync(file, inside.map((l, i) => `${i + 1}\n${toStamp(Math.max(0, l.from - start))} --> ${toStamp(Math.min(total, l.to - start))}\n${l.text}\n`).join('\n'));
    args.push('-i', file);
  }
  const scale = 'scale=1920:1080:force_original_aspect_ratio=decrease,pad=1920:1080:-1:-1,fps=30,setsar=1';
  args.push('-filter_complex', clip.parts.map((_, i) => `[${i}:v]${scale}[v${i}]`).join(';') + `;${clip.parts.map((_, i) => `[v${i}]`).join('')}concat=n=${n}:v=1:a=0[v]`, '-map', '[v]');
  tracks.forEach((_, i) => args.push('-map', `${n + i}:0`));
  args.push('-c:v', 'libx264', '-preset', 'medium', '-crf', '26', '-maxrate', '3500k', '-bufsize', '7M', '-pix_fmt', 'yuv420p', '-g', '15', '-an');
  if (tracks.length) args.push('-c:s', 'mov_text');
  tracks.forEach((t, i) => args.push(`-metadata:s:s:${i}`, `language=${ISO[t.code]}`));
  args.push('-t', String(total), '-movflags', '+faststart', path.join(out, `${clip.name}.mp4`));
  await run('ffmpeg', args, { timeout: 180000, maxBuffer: 1e8 });
}

async function lengths() {
  const all = new Map();
  for (let page = 1; page < 10; page++) {
    const { stdout } = await run('node', [bunny, 'raw', 'GET', `/library/${LIBRARY}/videos?page=${page}&itemsPerPage=100`, '--service', 'stream', '--library', LIBRARY], { maxBuffer: 1e8 });
    const data = JSON.parse(stdout.slice(stdout.indexOf('{')));
    const list = data.items || data.data?.items || [];
    for (const v of list) all.set(v.guid, v.length);
    if (list.length < 100) break;
  }
  return all;
}

fs.mkdirSync(out, { recursive: true });

// 1. Feed with exact lengths. The public feed isn't changed.
const seconds = await lengths();
const copy = structuredClone(feed);
let missing = 0;
// Films that lie in docs/ aren't on Bunny, so ffprobe measures them.
async function measured(item) {
  const file = item.streamUrl.includes('/channel-sixty-two/') && localCaption(item.streamUrl);
  if (!file || !fs.existsSync(file)) return null;
  const { stdout } = await run('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', file]);
  return Math.round(Number(stdout) * 1000) / 1000;
}
for (const { item } of allItems(copy)) {
  const s = seconds.get(guidOf(item)) ?? await measured(item);
  if (s) item.durationSeconds = s; else if (guidOf(item)) missing++;
}
fs.writeFileSync(path.join(out, 'feed.json'), JSON.stringify(copy));

// 2. Every caption line, for search. One entry per film and language.
const index = { films: [], lines: [] };
const seen = new Set();
for (const item of items.values()) {
  const guid = guidOf(item);
  if (!guid || seen.has(guid) || !item.subtitleTracks?.length) continue;
  seen.add(guid);
  const film = index.films.push({ id: item.id, title: item.title }) - 1;
  for (const t of item.subtitleTracks) {
    const code = path.basename(t.url, '.srt');
    for (const l of readCaptions(localCaption(t.url))) index.lines.push([film, code, Math.round(l.from * 1000), l.text.replace(/\n/g, ' ')]);
  }
}
fs.writeFileSync(path.join(out, 'captions.json'), JSON.stringify(index));

// 3. Small posters for the drawn lists.
const lists = {};
for (const [key, ids] of Object.entries(POSTERS)) {
  lists[key] = ids.filter((id) => items.has(id)).slice(0, 8);
  await Promise.all(lists[key].map(async (id) => {
    const file = path.join(out, `poster-${id}.jpg`);
    if (fs.existsSync(file)) return;
    const url = items.get(id).posterUrl;
    const local = url.includes('/channel-sixty-two/') ? path.join(root, 'docs', url.split('/channel-sixty-two/')[1]) : url;
    await run('ffmpeg', ['-y', '-v', 'error', '-i', local, '-vf', 'scale=640:360:force_original_aspect_ratio=increase,crop=640:360', '-q:v', '4', file]);
  }));
}
fs.writeFileSync(path.join(out, 'lists.json'), JSON.stringify(lists));

// 4. Clips and their checksums, which the app checks for real.
if (!process.argv.includes('--data-only')) {
  const tmp = fs.mkdtempSync(path.join(process.env.TEMP || '/tmp', 'ch62-clips-'));
  const only = process.argv.includes('--only') ? process.argv[process.argv.indexOf('--only') + 1] : null;
  await Promise.all(CLIPS.filter((c) => !only || c.name === only).map((c) => cut(c, tmp)));
  fs.rmSync(tmp, { recursive: true });
}
writeSums();

const mb = CLIPS.reduce((a, c) => a + fs.statSync(path.join(out, `${c.name}.mp4`)).size, 0) / 1e6;
console.log(`${CLIPS.length} clips, ${mb.toFixed(1)} MB; ${index.lines.length} caption lines in ${index.films.length} films; ${missing} films without a length`);
