// SPIKE ONLY. Builds test HLS wrappers for one Bunny video from docs/feed-v2.json.
// Usage: node gen-wrapper.mjs <guid> <outDir>
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const feedPath = process.env.FEED || path.resolve(here, '../../../docs/feed-v2.json');
const [guid, outDir] = process.argv.slice(2);
const CDN = `https://vz-7a3163dd-09e.b-cdn.net/${guid}`;
const feed = JSON.parse(fs.readFileSync(feedPath, 'utf8'));
const item = feed.sections.flatMap((s) => s.rows).flatMap((r) => r.items).find((i) => i.streamUrl.includes(guid));
if (!item) throw new Error(`No feed item for ${guid}`);

// BCP-47 comes from the caption FILE code, because the feed uses "zho" for both Chinese scripts.
const TAG = { zh: 'zh-Hans', zht: 'zh-Hant' };
const AUDIO = { English: 'en', Russian: 'ru', Mandarin: 'zh', Japanese: 'ja', 'Français': 'fr', 'Español': 'es', Italiano: 'it', 'Português': 'pt', Punjabi: 'pa' };
const text = async (u) => { const r = await fetch(u); if (!r.ok) throw new Error(`${r.status} ${u}`); return (await r.text()).replace(/^\uFEFF/, '').replace(/\r/g, ''); };

// First video PTS, read from the first TS segment.
async function firstVideoPts(variant) {
  const media = await text(`${CDN}/${variant}`);
  const seg = media.split('\n').find((l) => l && !l.startsWith('#'));
  const b = new Uint8Array(await (await fetch(`${CDN}/${path.posix.dirname(variant)}/${seg}`, { headers: { Range: 'bytes=0-150000' } })).arrayBuffer());
  for (let o = 0; o + 188 <= b.length; o += 188) {
    const p = b.subarray(o, o + 188);
    if (p[0] !== 0x47 || !(p[1] & 0x40)) continue;
    const a = (p[3] >> 4) & 3; const k = 4 + (a & 2 ? 1 + p[4] : 0);
    if (!(a & 1) || p[k] || p[k + 1] || p[k + 2] !== 1 || p[k + 3] < 0xe0 || p[k + 3] > 0xef || !(p[k + 7] & 0x80)) continue;
    const q = p.subarray(k + 9);
    return ((q[0] >> 1) & 7) * 2 ** 30 + (q[1] << 22) + ((q[2] >> 1) << 15) + (q[3] << 7) + (q[4] >> 1);
  }
  throw new Error('no video PTS');
}

const master = (await text(`${CDN}/playlist.m3u8`)).split('\n').filter(Boolean);
const variants = [];
for (let i = 0; i < master.length; i += 1) if (master[i].startsWith('#EXT-X-STREAM-INF:')) variants.push([master[i], master[i + 1]]);
const low = variants.find(([, u]) => u.startsWith('240p')) || variants[0];
const pts = await firstVideoPts(low[1]);
const media = await text(`${CDN}/${low[1]}`);
const duration = [...media.matchAll(/#EXTINF:([\d.]+)/g)].reduce((s, m) => s + Number(m[1]), 0);
const tracks = (item.subtitleTracks || []).map((t) => { const code = t.url.split('/').pop().replace('.srt', ''); return { ...t, code, tag: TAG[code] || code }; });

const subPlaylist = (uri) => `#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:${Math.ceil(duration)}\n#EXT-X-MEDIA-SEQUENCE:0\n#EXT-X-PLAYLIST-TYPE:VOD\n#EXTINF:${duration.toFixed(3)},\n${uri}\n#EXT-X-ENDLIST\n`;
const build = (dir, trackUri, audioTag) => {
  fs.mkdirSync(path.join(outDir, dir), { recursive: true });
  const lines = ['#EXTM3U', '#EXT-X-VERSION:3', '#EXT-X-INDEPENDENT-SEGMENTS'];
  if (audioTag) lines.push(`#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="${item.language}",LANGUAGE="${audioTag}",DEFAULT=YES,AUTOSELECT=YES`);
  for (const t of tracks) {
    lines.push(`#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="subs",NAME="${t.label}",LANGUAGE="${t.tag}",DEFAULT=NO,AUTOSELECT=YES,FORCED=NO,URI="${t.code}.m3u8"`);
    fs.writeFileSync(path.join(outDir, dir, `${t.code}.m3u8`), subPlaylist(trackUri(t)));
  }
  for (const [inf, uri] of variants) lines.push(`${inf}${audioTag ? ',AUDIO="aud"' : ''},SUBTITLES="subs"`, `${CDN}/${uri}`);
  fs.writeFileSync(path.join(outDir, dir, 'master.m3u8'), `${lines.join('\n')}\n`);
};

// a1: Bunny's own VTT as it is. a2: our VTT without a timestamp map. a3: our VTT with the map.
build('a1-bunny-vtt', (t) => `${CDN}/captions/${t.code}.vtt`);
build('a2-own-vtt-nomap', (t) => `${t.code}.vtt`);
build('a3-own-vtt-map', (t) => `${t.code}.vtt`, AUDIO[item.language]);
build('f1-broken-subs', () => 'missing.vtt');
for (const t of tracks) {
  const vtt = (await text(t.url)).replace(/(\d\d:\d\d:\d\d),(\d{3})/g, '$1.$2').trim();
  fs.writeFileSync(path.join(outDir, 'a2-own-vtt-nomap', `${t.code}.vtt`), `WEBVTT\n\n${vtt}\n`);
  fs.writeFileSync(path.join(outDir, 'a3-own-vtt-map', `${t.code}.vtt`), `WEBVTT\nX-TIMESTAMP-MAP=MPEGTS:${pts},LOCAL:00:00:00.000\n\n${vtt}\n`);
}
console.log(JSON.stringify({ id: item.id, language: item.language, pts, seconds: pts / 90000, duration, variants: variants.length, tracks: tracks.map((t) => `${t.language}->${t.tag} (${t.label})`) }));
