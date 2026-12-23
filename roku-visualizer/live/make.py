"""Makes the pictures and data for the live show from the song, the music video and the show's own code.

  python roku-visualizer/live/make.py            everything
  python roku-visualizer/live/make.py --code     only what depends on LiveShow.brs

The show itself is src/source/LiveShow.brs, part of the channel. The Roku draws it while it plays.
"""
import json, math, random, re, subprocess, sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
IMAGES, DATA, FILM = ROOT / 'src/images/live', ROOT / 'src/data/live', ROOT / 'docs/live'      # the film pictures are too big for the package
SHOW = ROOT / 'src/source/LiveShow.brs'
RES = ROOT / 'appletv/app/Channel62TV/Resources'
VIDEO = ROOT / 'docs/media/channel62-we-like-you.mp4'
PLAY = ROOT / 'src/images/play'
MONO = 'C:/Windows/Fonts/CascadiaMono.ttf'
CHARS = [chr(c) for c in range(32, 127)] + ['½']
FPS = 10
CW, CH, PAD = 128, 72, 1                     # one small picture, with its edge repeated so neighbours can't bleed in
# Song seconds, and where the music video is then: start, stop, video second, speed
CUTS = [(26.6, 36.3, 52.3, 0.98), (36.3, 44.5, 62.3, 1.05), (51.4, 58.1, 72.2, 1.3), (58.1, 66.3, 84.2, 1.15),
        (66.3, 74.2, 94.4, 1.25), (74.2, 78.1, 98.5, 1.3), (78.1, 82.4, 218.5, 1.0)]
WORDS = r'\b(sub|end|function|if|then|else|while|for|each|in|to|step|return|as|and|or|not|exit|mod|invalid|true|false)\b'


def mono(size, weight=700):
    f = ImageFont.truetype(MONO, size)
    f.set_variation_by_axes([weight])
    return f


def font_sheet(name, cw, ch, size, inverse=False):
    """All letters, 16 in a row. Inverse means dark cells with letter-shaped holes."""
    im = Image.new('L', (cw * 16, ch * 6), 0); d = ImageDraw.Draw(im); f = mono(size)
    for i, c in enumerate(CHARS):
        d.text(((i % 16) * cw + cw / 2, (i // 16) * ch + ch * 0.76), c, font=f, fill=255, anchor='ms')
    a = np.array(im)
    out = np.zeros(a.shape + (4,), np.uint8)
    if inverse: out[..., :3] = 18; out[..., 3] = 188 - (a.astype(int) * 188 // 255)
    else: out[..., :3] = 235; out[..., 3] = a
    Image.fromarray(out).save(IMAGES / name, optimize=True)


def digits():
    cw, ch = 34, 60; im = Image.new('RGBA', (cw * 13, ch), (235, 235, 235, 0)); d = ImageDraw.Draw(im); f = mono(54)
    for i, c in enumerate('0123456789.-½'): d.text((i * cw + cw / 2, ch * 0.8), c, font=f, fill=(235, 235, 235, 255), anchor='ms')
    im.save(IMAGES / 'digits.png', optimize=True)


def flowers():
    """The marigold, turned eight ways, in three sizes."""
    src = Image.open(PLAY / 'marigold.png').convert('RGBA'); src = src.crop(src.getbbox()); sizes = (24, 40, 72)
    r, g, b, a = src.split(); src = Image.merge('RGBA', (r, g.point(lambda v: min(235, int(v * 1.3 + 14))), b, a))     # golden: strong orange counts as red light
    out = Image.new('RGBA', (8 * 72, sum(sizes)), (0, 0, 0, 0)); y = 0
    for s in sizes:
        for i in range(8): out.alpha_composite(src.rotate(i * 11.25, Image.BICUBIC).resize((s, s), Image.LANCZOS), (i * s, y))
        y += s
    out.save(IMAGES / 'flowers.png', optimize=True)


def logo():
    im = Image.open(PLAY / 'logo.png').convert('RGBA'); im = im.crop(im.getbbox()); h = 46
    im.resize((round(im.width * h / im.height), h), Image.LANCZOS).save(IMAGES / 'logo.png', optimize=True)
    im.resize((round(im.width * 150 / im.height), 150), Image.LANCZOS).quantize(256, Image.Quantize.FASTOCTREE).save(IMAGES / 'logo_big.png', optimize=True)


def small_picture(img):
    """Tiny, but with strong shapes and colours: letters will cover most of it."""
    s = cv2.resize(img, (CW, CH), interpolation=cv2.INTER_AREA).astype(np.float32)
    s += 0.7 * (s - cv2.GaussianBlur(s, (0, 0), 1.6))
    x = np.clip(s / 255, 0, 1) ** 0.5; x = np.clip(x * (0.55 + 0.45 * x * (3 - 2 * x)) * 1.18, 0, 1)
    g = x.mean(axis=2, keepdims=True); x = np.clip(g + (x - g) * 1.5, 0, 1)
    return cv2.copyMakeBorder((x * 219 + 16).astype(np.uint8), PAD, PAD, PAD, PAD, cv2.BORDER_REPLICATE)


def film():
    cap = cv2.VideoCapture(str(VIDEO)); shots, cuts = [], []
    for a, b, v, speed in CUTS:
        n = math.ceil((b - a) * FPS) + 2; cuts.append({'at': a, 'to': b, 'first': len(shots), 'n': n}); want = [round((v + i / FPS * speed) * 25) for i in range(n)]
        cap.set(cv2.CAP_PROP_POS_FRAMES, want[0]); at = want[0]; ok, img = cap.read()
        for w in want:
            while at < w:
                ok, new = cap.read(); at += 1
                if ok: img = new
            shots.append(small_picture(img))
    cw, ch = CW + 2 * PAD, CH + 2 * PAD; per = 15 * 13; size = 0
    for old in FILM.glob('film-1-*.jpg'): old.unlink()
    for k in range(0, len(shots), per):
        sheet = np.zeros((13 * ch, 15 * cw, 3), np.uint8)
        for i, s in enumerate(shots[k:k + per]): y, x = (i // 15) * ch, (i % 15) * cw; sheet[y:y + ch, x:x + cw] = s
        p = FILM / f'film-1-{k // per}.jpg'; Image.fromarray(sheet[..., ::-1]).save(p, quality=60, optimize=True); size += p.stat().st_size
    print(f'film: {len(shots)} small pictures, {size // 1024} KB'); return cuts, len(shots)


def code():
    """The parts of LiveShow.brs that the show puts on the screen, and which line each marker is on."""
    parts, marks, on = {}, {}, None
    for line in SHOW.read_text(encoding='utf-8').splitlines():
        if line.startswith("'@show "): on = line[7:].strip(); parts[on] = {'lines': [], 'kinds': []}; continue
        if line.startswith("'@end"): on = None
        if on is None: continue
        lines = parts[on]['lines']; m = re.search(r'( : )?LiveRan\(g, (\d+)\)\s*$', line)
        if m:
            assert m[2] not in marks, f'marker {m[2]} is used twice'
            marks[m[2]] = [on, len(lines)]; line = line[:m.start()]
        lines.append(line.replace('    ', ' ').rstrip()[:42])
    for part in parts.values():
        for line in part['lines']:
            k = ['0'] * len(line)
            for m in re.finditer(WORDS, line): k[m.start():m.end()] = '1' * len(m[0])
            for m in re.finditer(r'\b\d[\d.]*\b|&h\w+', line): k[m.start():m.end()] = '2' * len(m[0])
            for m in re.finditer(r'"[^"]*"', line): k[m.start():m.end()] = '3' * len(m[0])
            c = line.find("'")
            if c >= 0 and '"' not in line[:c]: k[c:] = '4' * (len(line) - c)
            part['kinds'].append(''.join(k))
    json.dump({'parts': parts, 'marks': marks}, open(DATA / 'code.json', 'w', encoding='utf-8'), ensure_ascii=False)
    print('code:', {n: len(p['lines']) for n, p in parts.items()}, len(marks), 'markers')


def song(cuts, shots):
    t = json.loads((RES / 'theme.json').read_text(encoding='utf-8')); beats = t['beats']; r = random.Random(62)
    lines = [{'at': l[0]['at'], 'words': [[round(w['at'], 3), w['text']] for w in l]} for l in t['lines']]
    json.dump({'beats': [round(b, 3) for b in beats], 'lines': lines, 'cuts': cuts, 'shots': shots, 'fps': FPS, 'length': 82.35,
               'spots': [r.randrange(150, 450) for _ in range(64)]}, open(DATA / 'song.json', 'w', encoding='utf-8'), ensure_ascii=False)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(RES / 'theme.m4a'), '-c:a', 'aac', '-b:a', '112k', '-movflags', '+faststart', str(ROOT / 'src/media/live.m4a')], check=True, stdin=subprocess.DEVNULL)


if __name__ == '__main__':
    for d in (IMAGES, DATA, FILM): d.mkdir(parents=True, exist_ok=True)
    code()
    if '--code' not in sys.argv:
        font_sheet('small.png', 9, 18, 15); font_sheet('letters.png', 12, 24, 20); font_sheet('holes.png', 10, 16, 17, inverse=True)
        digits(); flowers(); logo(); song(*film())
        print({p.name: p.stat().st_size // 1024 for d in (IMAGES, DATA, FILM) for p in sorted(d.iterdir())})
