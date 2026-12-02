import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const docsFeedPath = path.join(rootDir, 'docs', 'feed.json');
const docsMediaDir = path.join(rootDir, 'docs', 'media');
const PAGES_BASE = 'https://jbrick2070.github.io/channel-sixty-two';

function parseArgs(argv) {
  const opts = {};
  for (let i = 0; i < argv.length; i += 1) {
    const token = argv[i];
    if (token.startsWith('--')) {
      const key = token.slice(2);
      const val = argv[i + 1] && !argv[i + 1].startsWith('--') ? argv[++i] : 'true';
      opts[key] = val;
    }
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

function formatDuration(secondsStr) {
  const secs = Math.max(0, Math.round(Number(secondsStr) || 0));
  const mins = Math.floor(secs / 60);
  const rem = secs % 60;
  return `${mins}:${String(rem).padStart(2, '0')}`;
}

function probeDuration(mediaPath) {
  const out = execFileSync(
    'ffprobe',
    ['-v', 'error', '-show_entries', 'format=duration', '-of', 'default=noprint_wrappers=1:nokey=1', mediaPath],
    { encoding: 'utf8' }
  ).trim();
  return formatDuration(out);
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  const rowId = opts.row || 'art';
  const fileArg = opts.file;
  const urlArg = opts.url;

  if (!fileArg && !urlArg) {
    console.log(
      'Usage:\n' +
      '  npm run add-video -- --file "C:\\path\\to\\video.mp4" --row art --title "My Title"\n' +
      '  npm run add-video -- --url "https://cdn.example/video.mp4" --row otr --title "Radio Show" --duration "28:30"\n' +
      'Options: --row (live|otr|art|demos), --title, --desc, --category, --mediaType, --poster, --id, --live'
    );
    process.exit(1);
  }

  const feed = JSON.parse(fs.readFileSync(docsFeedPath, 'utf8'));
  const targetRow = feed.rows.find((r) => r.id === rowId);
  if (!targetRow) {
    throw new Error(`Row "${rowId}" not found. Valid rows: ${feed.rows.map((r) => r.id).join(', ')}`);
  }

  const title = opts.title || (fileArg ? path.parse(fileArg).name : 'Untitled Broadcast');
  const slug = slugify(opts.id || title);
  let streamUrl = urlArg || '';
  let posterUrl = opts.poster || `pkg:/images/poster_${rowId === 'live' ? 'live' : rowId}.jpg`;
  let durationLabel = opts.duration || '';
  const isLive = opts.live === 'true';
  const streamFormat = opts.format || (streamUrl.includes('.m3u8') ? 'hls' : 'mp4');

  if (fileArg) {
    const absInput = path.resolve(fileArg);
    if (!fs.existsSync(absInput)) {
      throw new Error(`File not found: ${absInput}`);
    }
    fs.mkdirSync(docsMediaDir, { recursive: true });
    const outMp4 = path.join(docsMediaDir, `${slug}.mp4`);
    const outJpg = path.join(docsMediaDir, `${slug}.jpg`);

    console.log(`Encoding ${path.basename(absInput)} -> docs/media/${slug}.mp4 ...`);
    execFileSync(
      'ffmpeg',
      [
        '-y', '-i', absInput,
        '-c:v', 'libx264', '-profile:v', 'high', '-level', '4.0', '-pix_fmt', 'yuv420p',
        '-crf', '23', '-maxrate', '1350k', '-bufsize', '2700k',
        '-c:a', 'aac', '-b:a', '128k', '-movflags', '+faststart',
        outMp4
      ],
      { stdio: 'inherit' }
    );

    const sizeMb = fs.statSync(outMp4).size / (1024 * 1024);
    if (sizeMb > 95) {
      console.warn(`Warning: ${slug}.mp4 is ${sizeMb.toFixed(1)} MB (GitHub blocks files >100 MB; host on R2/S3 and pass --url instead).`);
    }

    if (!opts.poster) {
      execFileSync(
        'ffmpeg',
        ['-y', '-ss', '8', '-i', outMp4, '-frames:v', '1', '-update', '1', '-vf', 'scale=640:360', outJpg],
        { stdio: 'inherit' }
      );
      posterUrl = `${PAGES_BASE}/media/${slug}.jpg`;
    }

    if (!durationLabel) {
      durationLabel = probeDuration(outMp4);
    }
    streamUrl = `${PAGES_BASE}/media/${slug}.mp4`;
  }

  const newItem = {
    id: slug,
    title,
    category: (opts.category || targetRow.title).toUpperCase(),
    description: opts.desc || `${title} on Channel 62 1/2.`,
    mediaType: opts.mediaType || (isLive ? 'live' : 'short-form'),
    streamFormat,
    streamUrl,
    posterUrl,
    durationLabel: isLive ? 'LIVE' : durationLabel || 'VOD',
    isLive
  };

  const existingIdx = targetRow.items.findIndex((item) => item.id === newItem.id);
  if (existingIdx >= 0) {
    targetRow.items[existingIdx] = newItem;
  } else {
    targetRow.items.unshift(newItem);
  }

  fs.writeFileSync(docsFeedPath, `${JSON.stringify(feed, null, 2)}\n`, 'utf8');
  console.log(`Updated docs/feed.json (${rowId} -> ${newItem.id}). Commit and push main to publish.`);
}

main();
