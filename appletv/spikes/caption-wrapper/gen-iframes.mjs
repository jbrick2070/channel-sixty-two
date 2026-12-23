// SPIKE ONLY. Builds an I-frame playlist (scrubbing thumbnails) that points into Bunny's own 240p segments.
// Usage: node gen-iframes.mjs <guid> <wrapperDir>
import fs from 'node:fs'; import path from 'node:path';
const [guid, dir] = process.argv.slice(2);
const base = `https://vz-7a3163dd-09e.b-cdn.net/${guid}/240p`;
const media = await (await fetch(`${base}/video.m3u8`)).text();
const segs = [...media.matchAll(/#EXTINF:([\d.]+),\s*\n(\S+)/g)].map((m) => ({ dur: Number(m[1]), uri: m[2] }));
// Each segment opens with PAT/PMT then a key frame. The key frame ends where the second video PES starts.
async function firstFrameBytes(uri) {
  const b = new Uint8Array(await (await fetch(`${base}/${uri}`, { headers: { Range: 'bytes=0-130000' } })).arrayBuffer());
  let seen = 0;
  for (let o = 0; o + 188 <= b.length; o += 188) {
    if (b[o] !== 0x47 || !(b[o + 1] & 0x40)) continue;
    const a = (b[o + 3] >> 4) & 3; const k = o + 4 + (a & 2 ? 1 + b[o + 4] : 0);
    if (!(a & 1) || b[k] || b[k + 1] || b[k + 2] !== 1 || b[k + 3] < 0xe0 || b[k + 3] > 0xef) continue;
    if (seen) return o; seen = 1;
  }
  return b.length;
}
const sizes = new Array(segs.length); let next = 0;
await Promise.all(Array.from({ length: 16 }, async () => { while (next < segs.length) { const i = next++; sizes[i] = await firstFrameBytes(segs[i].uri); } }));
const peak = Math.ceil(Math.max(...sizes.map((s, i) => (s * 8) / segs[i].dur)));
const out = ['#EXTM3U', '#EXT-X-VERSION:4', '#EXT-X-TARGETDURATION:4', '#EXT-X-MEDIA-SEQUENCE:0', '#EXT-X-PLAYLIST-TYPE:VOD', '#EXT-X-I-FRAMES-ONLY'];
segs.forEach((s, i) => out.push(`#EXTINF:${s.dur.toFixed(6)},`, `#EXT-X-BYTERANGE:${sizes[i]}@0`, `${base}/${s.uri}`));
fs.writeFileSync(path.join(dir, 'iframes.m3u8'), `${out.join('\n')}\n#EXT-X-ENDLIST\n`);
const m = path.join(dir, 'master.m3u8');
fs.writeFileSync(m, `${fs.readFileSync(m, 'utf8').replace('#EXT-X-VERSION:3', '#EXT-X-VERSION:4')}#EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=${peak},CODECS="avc1.640015",RESOLUTION=426x240,URI="iframes.m3u8"\n`);
console.log({ segments: segs.length, averageFrameBytes: Math.round(sizes.reduce((a, b) => a + b) / sizes.length), playlistBytes: fs.statSync(path.join(dir, 'iframes.m3u8')).size, peak });
