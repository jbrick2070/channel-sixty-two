// Makes the intro's music from the station's own music video: one uncut stretch of the song, then
// the song's real last drum fill and final hit. Also writes theme.json: the beats, and the sung words.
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
const start = measured.beats[0], leave = measured.beats[196];
const ENDING = 218.5, FINAL_HIT = 220.1, STOP = 222.7;       // where the last fill starts, and the last hit
const fadeOut = 0.02, body = leave - start;

// Sample-exact pieces, joined on a beat with a very short overlap.
execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', source, '-filter_complex',
  `[0:a]atrim=${start - early}:${leave + fadeOut - early},asetpts=PTS-STARTPTS[a];[0:a]atrim=${ENDING - early}:${STOP - early},asetpts=PTS-STARTPTS[b];[a][b]acrossfade=d=${fadeOut}:c1=tri:c2=tri[m]`,
  '-map', '[m]', '-ar', '44100', '-ac', '2', '-map_metadata', '-1', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', path.join(out, 'theme.m4a')]);

const round = (n) => Math.round(n * 1000) / 1000;
const beats = measured.beats.slice(0, 197).map((b) => round(b - start));
const step = (FINAL_HIT - ENDING) / 4;
for (let i = 1; i <= 10; i++) beats.push(round(body + i * step));

const lines = [];
for (const row of fs.readFileSync(path.join(here, 'theme-lyrics.txt'), 'utf8').split(/\r?\n/)) {
  if (!row.trim() || row.startsWith('#')) continue;
  const parts = row.trim().split(/\s+/), words = [];
  for (let i = 0; i < parts.length; i += 2) words.push({ at: round(Number(parts[i]) - start), text: parts[i + 1] });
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
