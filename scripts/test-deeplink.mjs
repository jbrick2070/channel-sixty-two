import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { getRokuConfig } from './roku-env.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');

async function postEcp(url) {
  const res = await fetch(url, { method: 'POST' });
  const body = await res.text();
  if (!res.ok) {
    throw new Error(`ECP ${url} returned ${res.status}: ${body}`);
  }
  return res.status;
}

async function main() {
  const { host } = getRokuConfig(rootDir);
  if (!host) {
    throw new Error('ROKU_HOST is missing.');
  }
  const mode = process.argv[2] || 'input';
  const contentId = process.argv[3] || 'ch62-station-id';
  const mediaType = process.argv[4] || 'short-form';
  const qs = `contentId=${encodeURIComponent(contentId)}&mediaType=${encodeURIComponent(mediaType)}`;

  if (mode === 'launch') {
    const status = await postEcp(`http://${host}:8060/launch/dev?${qs}`);
    console.log(`Cold deep link (/launch/dev) -> HTTP ${status} (${qs})`);
  } else if (mode === 'input') {
    const status = await postEcp(`http://${host}:8060/input?${qs}`);
    console.log(`Warm deep link (/input) -> HTTP ${status} (${qs})`);
  } else {
    throw new Error(`Unknown mode "${mode}". Use "launch" or "input".`);
  }
}

main().catch((err) => {
  console.error(err?.message || err);
  process.exit(1);
});
