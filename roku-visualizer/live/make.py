"""Makes the pictures and data for the live show from the song, the music video and the show's own code.

  python roku-visualizer/live/make.py            everything
  python roku-visualizer/live/make.py --code     only what depends on LiveShow.brs and LiveOpening.brs
  python roku-visualizer/live/make.py --opening  only the song of the opening

The show itself is src/source/LiveShow.brs, part of the channel. The Roku draws it while it plays.
LiveOpening.brs is the seven seconds when the channel starts.
"""
import json, math, random, re, subprocess, sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
IMAGES, DATA, FILM = ROOT / 'src/images/live', ROOT / 'src/data/live', ROOT / 'docs/live'      # the film pictures are too big for the package
SHOWS = [ROOT / 'src/source/LiveShow.brs', ROOT / 'src/source/LiveOpening.brs']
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


def toys():
    """What bounces with the marigolds: a TV that shows 62, a spatula, a book, a news camera and a fish. Each one sways, eight pictures."""
    k = 8; n = 56; out = Image.new('RGBA', (8 * n, 5 * n), (0, 0, 0, 0)); bold = lambda size: ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf', size * k)
    YELLOW, TEAL, DEEP, NIGHT, WHITE = (235, 230, 30, 255), (36, 200, 218, 255), (20, 120, 140, 255), (42, 24, 74, 255), (230, 230, 230, 255)
    GREY, DARK, PINK, PLUM = (170, 176, 184, 255), (70, 74, 84, 255), (224, 64, 224, 255), (120, 30, 130, 255)
    box = lambda *v: tuple(x * k for x in v); pts = lambda *v: [(v[i] * k, v[i + 1] * k) for i in range(0, len(v), 2)]

    def tv(d):
        for x in (17, 39): d.line(pts(28, 17, x, 5), fill=GREY, width=2 * k); d.ellipse(box(x - 2, 3, x + 2, 7), fill=YELLOW)
        for x in (15, 41): d.line(pts(x, 46, x + (x - 28) / 6, 52), fill=DEEP, width=3 * k)
        d.rounded_rectangle(box(6, 15, 50, 48), 6 * k, fill=DEEP); d.rounded_rectangle(box(7, 16, 49, 46), 5 * k, fill=TEAL); d.rounded_rectangle(box(10, 19, 41, 43), 5 * k, fill=NIGHT)
        for y in (24, 31): d.ellipse(box(43, y, 47, y + 4), fill=YELLOW)
        d.line(pts(43, 40, 47, 40), fill=DEEP, width=k); d.text((25.5 * k, 31.5 * k), '62', font=bold(21), fill=YELLOW, anchor='mm')

    def spatula(d):
        d.rounded_rectangle(box(25, 32, 31, 54), 3 * k, fill=(200, 40, 60, 255)); d.rectangle(box(26.5, 24, 29.5, 34), fill=GREY)
        d.rounded_rectangle(box(15, 2, 41, 27), 4 * k, fill=DARK); d.rounded_rectangle(box(16, 3, 40, 26), 3 * k, fill=GREY)
        for x in (21, 26.5, 32): d.rounded_rectangle(box(x, 7, x + 3, 21), k, fill=DARK)

    def book(d):
        d.polygon(pts(3, 14, 28, 18, 53, 14, 53, 46, 28, 50, 3, 46), fill=PLUM)
        d.polygon(pts(6, 11, 28, 16, 28, 46, 6, 42), fill=WHITE); d.polygon(pts(50, 11, 28, 16, 28, 46, 50, 42), fill=(205, 205, 205, 255)); d.line(pts(28, 16, 28, 46), fill=GREY, width=k)
        for y in (18, 24, 30, 36): d.line(pts(10, y, 24, y + 3), fill=GREY, width=2 * k); d.line(pts(46, y, 32, y + 3), fill=(140, 146, 154, 255), width=2 * k)

    def camera(d):
        d.line(pts(26, 40, 14, 54), fill=GREY, width=2 * k); d.line(pts(26, 40, 38, 54), fill=GREY, width=2 * k); d.line(pts(26, 40, 26, 54), fill=GREY, width=2 * k)
        for x, r in ((15, 8), (30, 8)): d.ellipse(box(x - r, 12 - r, x + r, 12 + r), fill=GREY); d.ellipse(box(x - 5, 7, x + 5, 17), fill=DARK); d.ellipse(box(x - 2, 10, x + 2, 14), fill=GREY)
        d.rounded_rectangle(box(6, 18, 40, 42), 4 * k, fill=DEEP); d.rounded_rectangle(box(7, 19, 39, 40), 3 * k, fill=TEAL); d.polygon(pts(39, 28, 52, 20, 52, 40, 39, 33), fill=DARK)
        d.ellipse(box(10, 22, 15, 27), fill=(220, 50, 50, 255)); d.text((25 * k, 31 * k), 'NEWS', font=bold(9), fill=NIGHT, anchor='mm')

    def fish(d):
        d.polygon(pts(16, 29, 2, 16, 5, 29, 2, 42), fill=PINK); d.polygon(pts(24, 18, 32, 7, 40, 18), fill=PINK); d.polygon(pts(26, 40, 33, 49, 38, 39), fill=PINK)
        d.ellipse(box(11, 14, 53, 44), fill=PLUM); d.ellipse(box(12, 15, 52, 43), fill=(90, 130, 235, 255))
        for x in (24, 31): d.arc(box(x - 6, 20, x + 6, 38), 290, 70, fill=TEAL, width=2 * k)
        d.ellipse(box(39, 21, 47, 29), fill=WHITE); d.ellipse(box(42, 23, 46, 27), fill=NIGHT); d.arc(box(40, 28, 52, 38), 60, 170, fill=NIGHT, width=2 * k)

    for row, draw in enumerate((tv, spatula, book, camera, fish)):
        im = Image.new('RGBA', (n * k, n * k), (0, 0, 0, 0)); draw(ImageDraw.Draw(im))
        for i in range(8): out.alpha_composite(im.rotate(11 * math.sin(i * math.pi / 4), Image.BICUBIC).resize((n, n), Image.LANCZOS), (i * n, row * n))
    out.quantize(256, Image.Quantize.FASTOCTREE).save(IMAGES / 'toys.png', optimize=True)


def formation():
    """Where everybody stands at the end: together they are the 62 and a half."""
    a = Image.open(PLAY / 'logo.png').convert('RGBA').split()[3]; a = np.array(a.crop(a.getbbox()).resize((960, 436), Image.LANCZOS)) > 128
    # the middle of the strokes, so that nobody stands on an edge
    deep = cv2.distanceTransform(a.astype(np.uint8), cv2.DIST_L2, 5); left = deep >= 11; places = []
    ys, xs = np.nonzero(left); order = np.lexsort((xs, ys // 6, -np.minimum(deep[ys, xs], 26) // 4)); gap = 33
    for i in order:
        x, y = int(xs[i]), int(ys[i])
        if all((x - u) ** 2 + (y - v) ** 2 >= gap * gap for u, v in places): places.append((x, y))
    random.Random(62).shuffle(places); json.dump([[x + 160, y + 92] for x, y in places], open(DATA / 'form.json', 'w', encoding='utf-8')); print('formation:', len(places), 'places')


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
    """The parts of the code that the show puts on the screen, and which line each marker is on."""
    parts, marks, on = {}, {}, None
    for line in (l for f in SHOWS for l in f.read_text(encoding='utf-8').splitlines()):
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


def opening():
    """'Stay tuned! ... on Channel Sixty-Two!': seven seconds of the song, from one beat to another."""
    t = json.loads((RES / 'theme.json').read_text(encoding='utf-8')); a = min(t['beats'], key=lambda b: abs(b - 7.175)); length = 6.9
    lines = [[w for w in l if a <= w['at'] < 13.2] for l in t['lines']]
    lines = [{'at': round(l[0]['at'] - a, 3), 'words': [[round(w['at'] - a, 3), w['text']] for w in l]} for l in lines if l]
    json.dump({'beats': [round(b - a, 3) for b in t['beats'] if a <= b <= a + length + 1], 'lines': lines, 'landing': round(lines[-1]['words'][-1][0], 3), 'length': length},
              open(DATA / 'opening.json', 'w', encoding='utf-8'), ensure_ascii=False)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-ss', f'{a:.3f}', '-t', f'{length:.3f}', '-i', str(RES / 'theme.m4a'), '-af', f'afade=t=in:d=0.02,afade=t=out:st={length - 0.7:.3f}:d=0.7', '-c:a', 'aac', '-b:a', '96k',
                    '-movflags', '+faststart', str(ROOT / 'src/media/opening.m4a')], check=True, stdin=subprocess.DEVNULL)


if __name__ == '__main__':
    for d in (IMAGES, DATA, FILM): d.mkdir(parents=True, exist_ok=True)
    code()
    if '--toys' in sys.argv: toys(); formation(); sys.exit()
    if '--opening' in sys.argv or '--code' not in sys.argv: opening()
    if not {'--code', '--opening'} & set(sys.argv):
        font_sheet('small.png', 9, 18, 15); font_sheet('letters.png', 12, 24, 20); font_sheet('holes.png', 10, 16, 17, inverse=True)
        digits(); flowers(); toys(); formation(); logo(); song(*film())
        print({p.name: p.stat().st_size // 1024 for d in (IMAGES, DATA, FILM) for p in sorted(d.iterdir())})
