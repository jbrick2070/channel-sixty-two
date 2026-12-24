// Shared feed helpers. docs/feed-v2.json is the one file people and tools edit.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const ROOT_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
// Tests set CH62_DOCS_DIR so they never touch the real docs/ folder.
export const DOCS_DIR = process.env.CH62_DOCS_DIR || path.join(ROOT_DIR, 'docs');
export const FEED_PATH = path.join(DOCS_DIR, 'feed-v2.json');
export const LEGACY_FEED_PATH = path.join(DOCS_DIR, 'feed.json');
export const PAGES_BASE = 'https://jbrick2070.github.io/channel-sixty-two';

// Roku 1.3.2 and older read feed.json and were built around these five tabs.
const LEGACY_TABS = ['featured', 'shakespeare', 'playlists', 'art', 'demos'];

export function readFeed(feedPath = FEED_PATH) {
  return JSON.parse(fs.readFileSync(feedPath, 'utf8'));
}

export function feedText(feed) {
  return `${JSON.stringify(feed, null, 2)}\n`;
}

// Write beside the file and swap it in, so a crash can't leave half a feed behind.
export function writeFeed(feedPath, feed) {
  const tmp = `${feedPath}.tmp`;
  fs.writeFileSync(tmp, feedText(feed), 'utf8');
  fs.renameSync(tmp, feedPath);
}

export function deriveLegacyFeed(feed) {
  const legacy = structuredClone(feed);
  legacy.channel.remoteFeedUrl = `${PAGES_BASE}/feed.json`;
  // Those versions can't answer the remote during a video, so leave out the titles that need it.
  for (const { row, item } of allItems(legacy)) {
    if (item.playAlong || item.liveShow) row.items.splice(row.items.indexOf(item), 1);
  }
  // In a row with one video, they play that video again and again. So a row that is down to one goes to the end of the first row.
  for (const section of legacy.sections) {
    const [first, ...others] = section.rows;
    for (const row of others) {
      const full = findRow(feed, row.id).row.items.length;
      if (row.items.length < full && row.items.length < 2) first.items.push(...row.items.splice(0));
    }
    section.rows = section.rows.filter((r) => r.items.length > 0 || findRow(feed, r.id).row.items.length === 0);
  }
  const extraTabs = legacy.sections.filter((s) => !LEGACY_TABS.includes(s.id));
  if (extraTabs.length > 0) {
    const demos = legacy.sections.find((s) => s.id === 'demos');
    if (!demos) {
      throw new Error('feed-v2.json has no "demos" section, so older Roku versions have nowhere to show the newer tabs.');
    }
    demos.rows.unshift(...extraTabs.flatMap((s) => s.rows));
    legacy.sections = legacy.sections.filter((s) => LEGACY_TABS.includes(s.id));
  }
  return legacy;
}

export function allItems(feed) {
  return feed.sections.flatMap((section) =>
    section.rows.flatMap((row) => row.items.map((item) => ({ section, row, item })))
  );
}

export function findRow(feed, rowId) {
  for (const section of feed.sections) {
    const row = section.rows.find((r) => r.id === rowId);
    if (row) return { section, row };
  }
  return null;
}

export function rowList(feed) {
  return feed.sections
    .map((s) => `  ${s.title}: ${s.rows.map((r) => r.id).join(', ')}`)
    .join('\n');
}
