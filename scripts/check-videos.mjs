// Checks that every piece of every Bunny video in the feed really loads.
//   npm run check-videos                 re-check only the pieces that failed last time (seconds)
//   npm run check-videos -- --id a,b     check every piece of these feed entries
//   npm run check-videos -- --all        check the whole catalog (about 10 minutes)
// The pieces that fail are saved in scripts/damaged-videos.json. Exit code 1 means some still fail.
import fs from 'node:fs';
import path from 'node:path';
import { parseArgs } from 'node:util';
import { ROOT_DIR, allItems, readFeed } from './lib/feed.mjs';

const RESULT_PATH = process.env.CH62_DAMAGED_PATH || path.join(ROOT_DIR, 'scripts', 'damaged-videos.json');
const AT_ONCE = 96;
const { values: args } = parseArgs({ options: { all: { type: 'boolean' }, id: { type: 'string' } } });

const videos = new Map(); // address of the video -> first feed entry that uses it
for (const { item } of allItems(readFeed())) {
  if (/^https:.*\/playlist\.m3u8$/.test(item.streamUrl) && !videos.has(item.streamUrl)) videos.set(item.streamUrl, item.id);
}
const previous = fs.existsSync(RESULT_PATH) ? JSON.parse(fs.readFileSync(RESULT_PATH, 'utf8')).pieces : [];

const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function load(url, headers = {}) {
  let status;
  for (let attempt = 0; attempt < 3; attempt++) {
    try {
      const res = await fetch(url, { headers, signal: AbortSignal.timeout(15000) });
      const body = await res.text();
      if (res.ok) return { body };
      status = res.status;
    } catch (err) {
      status = err.name;
    }
    await pause(500 * (attempt + 1));
  }
  return { status };
}

async function* piecesOf(entries) {
  for (const [url, id] of entries) {
    const base = url.slice(0, url.lastIndexOf('/') + 1);
    const master = await load(url);
    if (!master.body) yield { id, url };
    for (const [playlist] of (master.body || '').matchAll(/^[^#\s]+\.m3u8/gm)) {
      const quality = playlist.slice(0, playlist.lastIndexOf('/') + 1);
      const list = await load(base + playlist);
      if (!list.body) yield { id, url: base + playlist };
      for (const [piece] of (list.body || '').matchAll(/^[^#\s]\S*/gm)) yield { id, url: base + quality + piece };
    }
  }
}

let queue;
if (args.all) {
  queue = piecesOf(videos);
} else if (args.id) {
  const wanted = args.id.split(',').map((id) => allItems(readFeed()).find(({ item }) => item.id === id.trim())?.item);
  if (wanted.includes(undefined)) throw new Error(`Not every ID is in the feed: ${args.id}`);
  queue = piecesOf(wanted.map((item) => [item.streamUrl, item.id]));
} else if (previous.length) {
  queue = (async function* () { yield* previous; })();
} else {
  console.log('No failed pieces are on record. Use -- --all to check the whole catalog.');
  process.exit(0);
}

let checked = 0;
const failed = [];
await Promise.all(Array.from({ length: AT_ONCE }, async () => {
  for (;;) {
    const { value, done } = await queue.next(); // an async generator answers its callers one at a time
    if (done) return;
    checked++;
    const { status } = await load(value.url, { Range: 'bytes=0-187' });
    if (status) failed.push({ id: value.id, url: value.url, status });
  }
}));

// A check of some entries must not forget what is known about the others.
const kept = args.id ? previous.filter((old) => !args.id.split(',').map((id) => id.trim()).includes(old.id)) : [];
const pieces = [...kept, ...failed].sort((a, b) => a.id.localeCompare(b.id) || a.url.localeCompare(b.url));
fs.writeFileSync(RESULT_PATH, `${JSON.stringify({ checkedAt: new Date().toISOString(), pieces }, null, 2)}\n`);

const perVideo = Object.groupBy(failed, (piece) => piece.id);
for (const [id, list] of Object.entries(perVideo)) console.log(`${id}: ${list.length} failed`);
console.log(`Checked ${checked} pieces: ${failed.length} failed, in ${Object.keys(perVideo).length} videos.`);
process.exitCode = failed.length ? 1 : 0;
