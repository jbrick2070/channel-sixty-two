import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import {
  DOCS_DIR, FEED_PATH, LEGACY_FEED_PATH, PAGES_BASE,
  allItems, deriveLegacyFeed, feedText, findRow, readFeed, rowList, writeFeed
} from './lib/feed.mjs';

const LANGUAGES = JSON.parse(
  fs.readFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), 'lib', 'caption-languages.json'), 'utf8')
);
const BUNNY_CLI = process.env.BUNNY_CLI
  || path.join(os.homedir(), '.gemini', 'config', 'plugins', 'bunny-stream', 'skills', 'bunny-stream', 'bunny.js');
const BUNNY_LIBRARY_ID = '825880';
const BUNNY_CDN_HOST = 'vz-7a3163dd-09e.b-cdn.net';

const USAGE = `Add a video to Channel 62 1/2, or update one that is already there.

  npm run add-video -- --file "C:\\path\\film.mp4" --row visual-shorts --title "My Film"
  npm run add-video -- --file film.mp4 --row visual-shorts --title "My Film" --captions en=film.en.srt,es=film.es.srt
  npm run add-video -- --url "https://cdn.example/film.m3u8" --row radio-features --title "Radio Show" --duration 28:30
  npm run add-video -- --id my-film --captions fr=film.fr.srt      (add captions to a video already in the lineup)

--file uploads to Bunny Stream. Nothing reaches viewers until you publish (Studio, or commit and push).
Options: --row, --title, --desc, --category, --language, --mediaType, --poster, --duration, --id, --live
Caption languages: ${Object.keys(LANGUAGES).join(', ')}`;

const TEXT_OPTIONS = ['file', 'url', 'row', 'title', 'desc', 'category', 'language', 'mediaType', 'poster', 'duration', 'id', 'format'];

function parseArgs(argv) {
  const opts = { captions: [] };
  for (let i = 0; i < argv.length; i += 1) {
    if (!argv[i].startsWith('--')) throw new Error(`Unexpected "${argv[i]}". Put quotes around names with spaces.`);
    const key = argv[i].slice(2);
    if (key === 'live') {
      opts.live = argv[i + 1] === 'false' ? 'false' : 'true';
      if (['true', 'false'].includes(argv[i + 1])) i += 1;
      continue;
    }
    if (key !== 'captions' && !TEXT_OPTIONS.includes(key)) throw new Error(`Unknown option --${key}.`);
    const value = argv[i + 1];
    if (value === undefined || value.startsWith('--')) throw new Error(`--${key} needs a value.`);
    i += 1;
    if (key === 'captions') opts.captions.push(value);
    else opts[key] = value;
  }
  return opts;
}

function slugify(value) {
  return value
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 48) || `item-${Date.now()}`;
}

function formatDuration(seconds) {
  const secs = Math.max(0, Math.round(Number(seconds) || 0));
  const hours = Math.floor(secs / 3600);
  const mins = Math.floor((secs % 3600) / 60);
  const rem = String(secs % 60).padStart(2, '0');
  return hours > 0 ? `${hours}:${String(mins).padStart(2, '0')}:${rem}` : `${mins}:${rem}`;
}

function probeDuration(mediaPath) {
  return formatDuration(execFileSync(
    'ffprobe',
    ['-v', 'error', '-show_entries', 'format=duration', '-of', 'default=noprint_wrappers=1:nokey=1', mediaPath],
    { encoding: 'utf8' }
  ).trim());
}

// Reads every caption file before anything is uploaded or saved, so a bad file stops the run early.
function readCaptions(specs) {
  const tracks = [];
  for (const spec of specs.flatMap((s) => s.split(/,(?=[a-z-]+=)/i))) {
    const eq = spec.indexOf('=');
    const code = spec.slice(0, eq).trim().toLowerCase();
    const known = eq > 0 ? LANGUAGES[code] : undefined;
    if (!known) {
      throw new Error(`Captions must look like en=film.srt. "${spec}" doesn't. Languages: ${Object.keys(LANGUAGES).join(', ')}`);
    }
    const srtPath = path.resolve(spec.slice(eq + 1).trim());
    if (!fs.existsSync(srtPath)) throw new Error(`Caption file not found: ${srtPath}`);
    let text;
    try {
      text = new TextDecoder('utf-8', { fatal: true }).decode(fs.readFileSync(srtPath));
    } catch {
      throw new Error(`${path.basename(srtPath)} isn't saved as UTF-8. Save it again with UTF-8 encoding.`);
    }
    text = `${text.replace(/\r\n?/g, '\n').trim()}\n`;
    if (!/^\d{1,2}:\d{2}:\d{2},\d{3} --> \d{1,2}:\d{2}:\d{2},\d{3}/m.test(text)) {
      throw new Error(`${path.basename(srtPath)} has no caption times like 00:00:01,000 --> 00:00:03,000. Is it an .srt file?`);
    }
    const file = known.file || code;
    if (tracks.some((t) => t.file === file)) throw new Error(`Two caption files were given for "${file}".`);
    tracks.push({ file, language: known.language, label: known.label, text });
  }
  return tracks;
}

function bunny(args) {
  return JSON.parse(execFileSync(process.execPath, [BUNNY_CLI, ...args], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 }));
}

function uploadToBunny(filePath, title, collectionName) {
  const library = ['--library', BUNNY_LIBRARY_ID];
  const found = (bunny(['entity', 'list', 'Collection', ...library]).items || [])
    .find((c) => (c.name || '').toLowerCase() === collectionName.toLowerCase());
  const collection = found || bunny(['create-collection', ...library, '--name', collectionName]);
  console.log(`Uploading ${path.basename(filePath)} to Bunny Stream ("${collectionName}") ...`);
  const res = bunny(['upload', ...library, '--file', filePath, '--title', title, '--collection', collection.guid]);
  return {
    streamUrl: res.hlsPlaylistUrl || `https://${BUNNY_CDN_HOST}/${res.guid}/playlist.m3u8`,
    posterUrl: res.resolvedThumbnailUrl || `https://${BUNNY_CDN_HOST}/${res.guid}/thumbnail.jpg`
  };
}

function bunnyBase(streamUrl) {
  const match = /^(https:\/\/[^/]+\.b-cdn\.net\/([0-9a-f-]{36}))\//.exec(streamUrl || '');
  return match ? { base: match[1], guid: match[2] } : null;
}

// Every entry that plays this video gets the same captions, because one film can sit in several rows.
function attachCaptions(feed, item, tracks) {
  const folder = bunnyBase(item.streamUrl)?.guid || item.id;
  const dir = path.join(DOCS_DIR, 'captions', folder);
  fs.mkdirSync(dir, { recursive: true });
  const merged = [...(item.subtitleTracks || [])];
  for (const track of tracks) {
    const srtPath = path.join(dir, `${track.file}.srt`);
    if (!fs.existsSync(srtPath) || fs.readFileSync(srtPath, 'utf8') !== track.text) {
      fs.writeFileSync(srtPath, track.text, 'utf8');
    }
    const url = `${PAGES_BASE}/captions/${folder}/${track.file}.srt`;
    const at = merged.findIndex((t) => t.url.endsWith(`/${track.file}.srt`));
    if (at >= 0) merged[at] = { ...merged[at], url };
    else merged.push({ language: track.language, label: track.label, url });
  }
  const sameVideo = allItems(feed).filter((e) => e.item.streamUrl === item.streamUrl);
  for (const entry of sameVideo) entry.item.subtitleTracks = structuredClone(merged);
  return sameVideo.length;
}

function main() {
  if (process.argv.length <= 2) {
    console.log(USAGE);
    process.exitCode = 1;
    return;
  }
  const opts = parseArgs(process.argv.slice(2));
  const feed = readFeed();

  // 1. Check everything before uploading.
  if (opts.file && opts.url) throw new Error('Use --file or --url, not both.');
  if (opts.file && !fs.existsSync(path.resolve(opts.file))) throw new Error(`File not found: ${path.resolve(opts.file)}`);
  const title = opts.title || (opts.file ? path.parse(opts.file).name : '');
  if (!opts.id && !title) throw new Error('Give the video a --title, or an --id to update one that is already there.');
  const match = allItems(feed).find((e) => e.item.id === opts.id);
  const id = match ? opts.id : slugify(opts.id || title);
  const existing = match || allItems(feed).find((e) => e.item.id === id);
  const target = opts.row ? findRow(feed, opts.row) : existing;
  if (!target) {
    throw new Error(`${opts.row ? `There is no row "${opts.row}".` : 'Choose a row with --row.'} Rows:\n${rowList(feed)}`);
  }
  if (existing && existing.row !== target.row) {
    throw new Error(`"${id}" is already in the row "${existing.row.id}". Leave out --row to update it, or give the new entry its own --id.`);
  }
  if (existing && opts.file) {
    throw new Error(`"${id}" is already in the lineup, so nothing was uploaded. Leave out --file to update it, or give the new video its own --id.`);
  }
  if (!existing && !opts.file && !opts.url) throw new Error(`"${id}" isn't in the lineup yet. Add --file or --url.`);
  const captions = readCaptions(opts.captions);

  // 2. Upload, if there is a file.
  const isLive = opts.live === 'true';
  const fields = {};
  if (opts.file) {
    const filePath = path.resolve(opts.file);
    const duration = opts.duration || probeDuration(filePath);
    Object.assign(fields, { streamFormat: 'hls', ...uploadToBunny(filePath, title, target.section.title), durationLabel: duration });
  } else if (opts.url) {
    fields.streamUrl = opts.url;
    fields.streamFormat = opts.format || (opts.url.includes('.m3u8') ? 'hls' : 'mp4');
  }

  // 3. Build the entry. An update changes only what was given and keeps the rest, captions included.
  if (opts.title) fields.title = opts.title;
  if (opts.desc) fields.description = opts.desc;
  if (opts.category) fields.category = opts.category.toUpperCase();
  if (opts.language) fields.language = opts.language;
  if (opts.mediaType) fields.mediaType = opts.mediaType;
  if (opts.poster) fields.posterUrl = opts.poster;
  if (opts.duration) fields.durationLabel = opts.duration;
  if (opts.live !== undefined) {
    fields.isLive = isLive;
    if (isLive) Object.assign(fields, { mediaType: 'live', durationLabel: 'LIVE' });
  }

  let item;
  const thumb = bunnyBase(fields.streamUrl);
  if (existing) {
    if (fields.streamUrl && fields.streamUrl !== existing.item.streamUrl) {
      // Scrubbing thumbnails and Bunny's poster belong to the old video file.
      delete existing.item.bifUrl;
      if (!fields.posterUrl && thumb && bunnyBase(existing.item.posterUrl)) fields.posterUrl = `${thumb.base}/thumbnail.jpg`;
    }
    item = Object.assign(existing.item, fields);
  } else {
    item = {
      id,
      title,
      category: target.row.title.toUpperCase(),
      language: 'English',
      description: `${title} on Channel 62 1/2.`,
      mediaType: ['shakespeare', 'playlists'].includes(target.section.id) ? 'episode' : 'short-form',
      streamFormat: 'hls',
      streamUrl: '',
      posterUrl: thumb ? `${thumb.base}/thumbnail.jpg` : 'pkg:/images/poster_id.jpg',
      durationLabel: 'VOD',
      isLive: false,
      ...fields
    };
    target.row.items.unshift(item);
  }
  const captionedEntries = captions.length > 0 ? attachCaptions(feed, item, captions) : 0;

  // 4. Save both feeds.
  if (fs.readFileSync(FEED_PATH, 'utf8').replace(/\r\n/g, '\n') === feedText(feed)) {
    console.log(`Nothing to change: "${id}" already looks like that.`);
  } else {
    writeFeed(FEED_PATH, feed);
    console.log(`${existing ? 'Updated' : 'Added'} "${item.title}" (${id}) in ${target.section.title} > ${target.row.title}.`);
  }
  if (captions.length > 0) {
    console.log(`Captions: ${captions.map((c) => c.label).join(', ')}${captionedEntries > 1 ? `, on all ${captionedEntries} entries of this video` : ''}.`);
  }
  writeFeed(LEGACY_FEED_PATH, deriveLegacyFeed(feed));
  if (opts.file) console.log(`Bunny is still preparing the video. Before you publish, check that it plays: ${item.streamUrl}`);
  console.log('Viewers see this after you publish docs/ (Studio, or commit and push).');
}

try {
  main();
} catch (err) {
  console.error(`add-video: ${err.message}`);
  process.exitCode = 1;
}
