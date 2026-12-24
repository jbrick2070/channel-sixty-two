// Tests for add-video and sync-feed. They run on a temporary copy of the feed with a fake Bunny,
// so nothing is uploaded and docs/ is never touched.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFile } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { allItems, deriveLegacyFeed, feedText, readFeed } from './lib/feed.mjs';

const SCRIPTS = path.dirname(fileURLToPath(import.meta.url));
const REAL_DOCS = path.join(SCRIPTS, '..', 'docs');
const GUID = '11111111-2222-3333-4444-555555555555';
const SRT = '1\r\n00:00:01,000 --> 00:00:02,000\r\nHello — Привет\r\n';

function sandbox(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ch62-'));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const docs = path.join(dir, 'docs');
  fs.mkdirSync(docs);
  for (const f of ['feed-v2.json', 'feed.json']) fs.copyFileSync(path.join(REAL_DOCS, f), path.join(docs, f));
  const calls = path.join(dir, 'bunny-calls.txt');
  const fakeBunny = path.join(dir, 'fake-bunny.cjs');
  fs.writeFileSync(fakeBunny, `
    const a = process.argv.slice(2);
    require('fs').appendFileSync(${JSON.stringify(calls)}, a.join(' ') + '\\n');
    console.log(JSON.stringify(a[0] === 'entity' ? { items: [{ name: 'film & art', guid: 'col-1' }] }
      : { guid: '${GUID}', hlsPlaylistUrl: 'https://vz-7a3163dd-09e.b-cdn.net/${GUID}/playlist.m3u8' }));`);
  const srt = (name, text = SRT) => {
    const p = path.join(dir, name);
    fs.writeFileSync(p, text);
    return p;
  };
  const run = (script, ...args) => new Promise((resolve) => {
    execFile(process.execPath, [path.join(SCRIPTS, script), ...args], {
      env: { ...process.env, CH62_DOCS_DIR: docs, BUNNY_CLI: fakeBunny, CH62_BUNDLE_PATH: path.join(dir, 'bundle.json') }
    }, (err, stdout, stderr) => resolve({ code: err ? err.code : 0, out: stdout + stderr }));
  });
  const text = (f) => fs.readFileSync(path.join(docs, f), 'utf8');
  return {
    dir, docs, srt, run, text,
    feed: (f = 'feed-v2.json') => JSON.parse(text(f)),
    calls: () => (fs.existsSync(calls) ? fs.readFileSync(calls, 'utf8') : ''),
    item: (id) => allItems(JSON.parse(text('feed-v2.json'))).filter((e) => e.item.id === id)
  };
}

const video = ['--title', 'Test Film', '--row', 'visual-shorts', '--duration', '1:35:53'];

test('feed tools', { concurrency: true }, async (t) => {
  await Promise.all([
    t.test('today\'s feed.json is exactly what sync-feed writes', async (t) => {
      const s = sandbox(t);
      assert.equal(feedText(deriveLegacyFeed(readFeed())), s.text('feed.json').replace(/\r\n/g, '\n'));
      assert.equal((await s.run('sync-feed.mjs', '--check')).code, 0);
    }),
    t.test('titles that need the remote are left out of feed.json only', async (t) => {
      const s = sandbox(t);
      const ids = (f) => allItems(s.feed(f)).filter((e) => e.item.playAlong).map((e) => e.item.id);
      assert.deepEqual(ids('feed-v2.json'), ['ch62-live-show', 'ch62-code-visualizer']);
      assert.deepEqual(ids('feed.json'), []);
      assert.equal(allItems(s.feed('feed.json')).length, allItems(s.feed()).length - 2);
    }),
    t.test('sync-feed --check fails on an old feed.json and changes nothing', async (t) => {
      const s = sandbox(t);
      fs.writeFileSync(path.join(s.docs, 'feed.json'), '{}\n');
      assert.equal((await s.run('sync-feed.mjs', '--check')).code, 1);
      assert.equal(s.text('feed.json'), '{}\n');
      assert.equal((await s.run('sync-feed.mjs')).code, 0);
      assert.equal((await s.run('sync-feed.mjs', '--check')).code, 0);
    }),
    t.test('the copy inside the Roku package needs --roku-release', async (t) => {
      const s = sandbox(t);
      assert.equal((await s.run('sync-feed.mjs', '--bundle')).code, 1);
      assert.equal(fs.existsSync(path.join(s.dir, 'bundle.json')), false);
      assert.equal((await s.run('sync-feed.mjs', '--bundle', '--roku-release')).code, 0);
      assert.equal(fs.readFileSync(path.join(s.dir, 'bundle.json'), 'utf8'), s.text('feed-v2.json'));
    }),
    t.test('older Rokus never get a row with one title left over, which they would repeat', () => {
      const legacy = deriveLegacyFeed(readFeed());
      assert.equal(allItems(legacy).find((e) => e.item.id === 'ch62-station-id').row.id, 'live');
      for (const row of readFeed().sections.flatMap((s) => s.rows).filter((r) => r.items.length > 1)) {
        const old = legacy.sections.flatMap((s) => s.rows).find((r) => r.id === row.id);
        assert.ok(!old || old.items.length > 1, row.id);
      }
    }),
    t.test('a new tab becomes extra rows in App Demos for older Rokus', () => {
      const feed = readFeed();
      feed.sections.push({ id: 'new-tab', title: 'New', rows: [{ id: 'new-row', title: 'New', items: [] }] });
      const legacy = deriveLegacyFeed(feed);
      assert.deepEqual(legacy.sections.map((s) => s.id), ['featured', 'shakespeare', 'playlists', 'art', 'demos']);
      assert.deepEqual(legacy.sections[4].rows.slice(0, 2).map((r) => r.id), ['data-media-machine', 'new-row']);
    }),
    t.test('a file goes to Bunny and lands in both feeds with two captions', async (t) => {
      const s = sandbox(t);
      const film = s.srt('film.mp4', 'not really a video');
      const before = s.feed();
      const r = await s.run('add-video.mjs', '--file', film, ...video, '--captions', `en=${s.srt('a.srt')},es-mx=${s.srt('b.srt')}`);
      assert.equal(r.code, 0, r.out);
      assert.match(s.calls(), /upload --library 825880 .*--title Test Film --collection col-1/);
      const [{ item, row }] = s.item('test-film');
      assert.equal(row.items[0].id, 'test-film');
      assert.equal(item.streamUrl, `https://vz-7a3163dd-09e.b-cdn.net/${GUID}/playlist.m3u8`);
      assert.equal(item.posterUrl, `https://vz-7a3163dd-09e.b-cdn.net/${GUID}/thumbnail.jpg`);
      assert.equal(item.durationLabel, '1:35:53');
      assert.deepEqual(item.subtitleTracks.map((c) => [c.language, c.label, path.posix.basename(c.url)]),
        [['eng', 'English', 'en.srt'], ['spa', 'Spanish (MX)', 'es.srt']]);
      assert.equal(fs.readFileSync(path.join(s.docs, 'captions', GUID, 'en.srt'), 'utf8'), SRT.replace(/\r\n/g, '\n'));
      row.items.shift();
      const after = s.feed();
      after.sections.flatMap((x) => x.rows).find((x) => x.id === 'visual-shorts').items.shift();
      assert.deepEqual(after, before, 'nothing else changed');
      assert.equal((await s.run('sync-feed.mjs', '--check')).code, 0);
    }),
    t.test('running it again changes nothing and uploads nothing', async (t) => {
      const s = sandbox(t);
      const film = s.srt('film.mp4', 'x');
      await s.run('add-video.mjs', '--file', film, ...video, '--captions', `en=${s.srt('a.srt')}`);
      const [feed, calls] = [s.text('feed-v2.json'), s.calls()];
      const again = await s.run('add-video.mjs', '--file', film, ...video);
      assert.equal(again.code, 1);
      assert.match(again.out, /already in the lineup/);
      const captionsAgain = await s.run('add-video.mjs', '--id', 'test-film', '--captions', `en=${s.srt('a.srt')}`);
      assert.match(captionsAgain.out, /Nothing to change/);
      assert.equal(s.text('feed-v2.json'), feed);
      assert.equal(s.calls(), calls);
    }),
    t.test('an update keeps captions and the fields that were not given', async (t) => {
      const s = sandbox(t);
      const id = 'featured-big-banana-ru';
      const [{ item: before }] = s.item(id);
      const r = await s.run('add-video.mjs', '--id', id, '--desc', 'New text');
      assert.equal(r.code, 0, r.out);
      assert.deepEqual(s.item(id)[0].item, { ...before, description: 'New text' });
    }),
    t.test('captions reach every row that shows the same video', async (t) => {
      const s = sandbox(t);
      const before = s.item('featured-big-banana-ru')[0].item.subtitleTracks;
      const r = await s.run('add-video.mjs', '--id', 'featured-big-banana-ru', '--captions', `fr=${s.srt('f.srt')}`);
      assert.match(r.out, /all 3 entries/);
      for (const id of ['featured-big-banana-ru', 'art-big-banana-ru', 'deep-big-banana-ru']) {
        const tracks = s.item(id)[0].item.subtitleTracks;
        assert.deepEqual(tracks.slice(0, -1), before);
        assert.equal(tracks.at(-1).language, 'fre');
      }
    }),
    t.test('mistakes stop before anything is uploaded or saved', async (t) => {
      const s = sandbox(t);
      const film = s.srt('film.mp4', 'x');
      const good = s.srt('a.srt');
      const before = s.text('feed-v2.json');
      const cases = [
        [/no row "art"/, '--file', film, '--title', 'X', '--row', 'art'],
        [/must look like en=film.srt/, '--file', film, ...video, '--captions', `xx=${good}`],
        [/must look like en=film.srt/, '--file', film, ...video, '--captions', good],
        [/Caption file not found/, '--file', film, ...video, '--captions', 'en=missing.srt'],
        [/no caption times/, '--file', film, ...video, '--captions', `en=${s.srt('n.srt', 'hello')}`],
        [/isn't saved as UTF-8/, '--file', film, ...video, '--captions', `en=${s.srt('l.srt', Buffer.from([0x31, 0xe9, 0x0a]))}`],
        [/Two caption files/, '--file', film, ...video, '--captions', `es=${good},es-mx=${good}`],
        [/File not found/, '--file', 'missing.mp4', ...video],
        [/already in the row "live"/, '--id', 'featured-big-banana-ru', '--row', 'visual-shorts', '--url', 'https://a.example/b.mp4'],
        [/isn't in the lineup yet/, '--id', 'nope', '--row', 'visual-shorts', '--desc', 'x'],
        [/Unknown option --caption\b/, '--file', film, ...video, '--caption', 'x'],
        [/--title needs a value/, '--file', film, '--title', '--row', 'visual-shorts']
      ];
      const results = await Promise.all(cases.map(([, ...args]) => s.run('add-video.mjs', ...args)));
      results.forEach((r, i) => {
        assert.equal(r.code, 1, cases[i].join(' '));
        assert.match(r.out, cases[i][0]);
      });
      assert.equal(s.calls(), '');
      assert.equal(s.text('feed-v2.json'), before);
      assert.equal(fs.existsSync(path.join(s.docs, 'captions')), false);
    })
  ]);
});
