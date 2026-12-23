// Writes docs/feed.json (for Roku 1.3.2 and older) from docs/feed-v2.json.
//   npm run sync-feed             write it
//   npm run sync-feed -- --check  change nothing, fail if it is out of date
//   npm run sync-feed -- --bundle --roku-release
//                                 also refresh src/data/feed.json, the copy inside the Roku package
import fs from 'node:fs';
import path from 'node:path';
import { FEED_PATH, LEGACY_FEED_PATH, ROOT_DIR, deriveLegacyFeed, feedText, readFeed, writeFeed } from './lib/feed.mjs';

const args = new Set(process.argv.slice(2));

try {
  if (args.has('--bundle') && !args.has('--roku-release')) {
    throw new Error('--bundle changes the Roku package. Add --roku-release only when you are making a new Roku release.');
  }
  const feed = readFeed();
  const legacy = deriveLegacyFeed(feed);
  const current = fs.existsSync(LEGACY_FEED_PATH) ? fs.readFileSync(LEGACY_FEED_PATH, 'utf8').replace(/\r\n/g, '\n') : '';

  if (current === feedText(legacy)) {
    console.log('feed.json is up to date.');
  } else if (args.has('--check')) {
    throw new Error('feed.json is out of date. Run: npm run sync-feed');
  } else {
    writeFeed(LEGACY_FEED_PATH, legacy);
    console.log('Updated feed.json from feed-v2.json.');
  }

  if (args.has('--bundle') && !args.has('--check')) {
    const bundlePath = process.env.CH62_BUNDLE_PATH || path.join(ROOT_DIR, 'src', 'data', 'feed.json');
    fs.copyFileSync(FEED_PATH, bundlePath);
    console.log('Updated the feed inside the Roku package.');
  }
} catch (err) {
  console.error(`sync-feed: ${err.message}`);
  process.exit(1);
}
