// Makes the intro's music from the station's own music video: four stretches of the song, joined on the
// beat and between two lines, then the song's real last drum fill and final hit. Also writes theme.json:
// the beats, and the sung words.
//   node appletv/scripts/make-theme.mjs        (needs ffmpeg)
// theme-beats.json holds the beats measured in the video's sound. theme-lyrics.txt holds the words.
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');
const out = path.join(root, 'appletv/app/Channel62TV/Resources');
// Jeffrey's original recording when it's here, otherwise the sound of the video. The recording starts
// 36.3 ms earlier than the same sound in the video, where every time below was measured.
const master = path.join(root, 'appletv/source/we-like-you.wav'), video = path.join(root, 'docs/media/channel62-we-like-you.mp4');
const source = fs.existsSync(master) ? master : video, early = source === master ? 0.0363 : 0;

const measured = JSON.parse(fs.readFileSync(path.join(here, 'theme-beats.json'), 'utf8'));
const ENDING = 218.5, FINAL_HIT = 220.1, STOP = 222.7;       // where the last fill starts, and the last hit
// The beats that play, first and last. Each join keeps the beat of the bar. The first verse stays in its place.
//   0 Turn the static ... one more show!  34 Sixty-Two! ... the music alone  106 hear the whole street chanting ... for a dream!  178 Stay tuned! ... on Channel Sixty-Two!
const PARTS = [[0, 18], [34, 66], [106, 146], [178, 196]];
const EARLY = 0.04, fadeOut = 0.02;       // cut just before the beat, so a word or a drum that starts on it stays whole
const from = ([a]) => measured.beats[a] - (a ? EARLY : 0), to = ([, b]) => measured.beats[b] - (b === 196 ? 0 : EARLY);
const round = (n) => Math.round(n * 1000) / 1000;

// Sample-exact pieces, joined with a very short overlap.
const pieces = [...PARTS.map((p) => [from(p), to(p) + fadeOut]), [ENDING, STOP]];
const cut = pieces.map(([a, b], i) => `[0:a]atrim=${a - early}:${b - early},asetpts=PTS-STARTPTS[p${i}]`);
const join = pieces.slice(1).map((_, i) => `[${i ? `j${i}` : 'p0'}][p${i + 1}]acrossfade=d=${fadeOut}:c1=tri:c2=tri[j${i + 1}]`);
execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', source, '-filter_complex', [...cut, ...join].join(';'),
  '-map', `[j${pieces.length - 1}]`, '-ar', '44100', '-ac', '2', '-map_metadata', '-1', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', path.join(out, 'theme.m4a')]);

const beats = [], starts = [];
let body = 0;
for (const part of PARTS) {
  starts.push(body);
  for (let i = part[0]; i < part[1]; i++) beats.push(round(body + measured.beats[i] - from(part)));
  body += to(part) - from(part);
}
beats.push(round(body));
const step = (FINAL_HIT - ENDING) / 4;
for (let i = 1; i <= 10; i++) beats.push(round(body + i * step));
/** Where a moment of the song is in the intro, or null if it was left out. */
const moved = (t) => { const i = PARTS.findIndex((p) => t >= from(p) && t < to(p)); return i < 0 ? null : starts[i] + t - from(PARTS[i]); };

const lines = [];
for (const row of fs.readFileSync(path.join(here, 'theme-lyrics.txt'), 'utf8').split(/\r?\n/)) {
  if (!row.trim() || row.startsWith('#')) continue;
  const parts = row.trim().split(/\s+/), words = [];
  const at = parts.filter((_, i) => i % 2 === 0).map((t) => moved(Number(t)));
  if (at.every((t) => t === null)) continue;                  // this line isn't in the intro
  if (at.includes(null)) throw new Error(`A cut goes through this line: ${row}`);
  for (let i = 0; i < parts.length; i += 2) words.push({ at: round(at[i / 2]), text: parts[i + 1] });
  if (words.some((w, i) => !(w.at >= 0) || !w.text || (i && w.at <= words[i - 1].at))) throw new Error(`Check this row: ${row}`);
  lines.push(words);
}
// The chant in the captions demo changes language together with the film's captions.
const chant = {
  'WE LIKE YOU!': { hi: 'हम आपको पसंद करते हैं!', ru: 'ВЫ НАМ НРАВИТЕСЬ!', th: 'เราชอบคุณ!', zu: 'SIYAKUTHANDA!' },
  'YES, EVEN YOU!': { hi: 'हाँ, आपको भी!', ru: 'ДА, ДАЖЕ ВЫ!', th: 'ใช่ คุณด้วย!', zu: 'YEBO, NAWE!' },
  'CHANNEL SIXTY-TWO!': { hi: 'चैनल 62!', ru: 'КАНАЛ 62!', th: 'ช่อง 62!', zu: 'ISITESHI 62!' },
};
fs.writeFileSync(path.join(out, 'theme.json'), JSON.stringify({ beats, lines, chant }));
const size = fs.statSync(path.join(out, 'theme.m4a')).size;
console.log(`from ${path.basename(source)}: theme.m4a ${(size / 1e6).toFixed(1)} MB, ${beats.length} beats, ${lines.length} lines, final hit at ${round(body + FINAL_HIT - ENDING)} s`);
