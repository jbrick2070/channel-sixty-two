"""Draws the Roku visualizer: the channel's own Roku code falls, and the "We Like You!" music video
appears, made of that code. Every frame depends only on its time, so frames can be drawn in any order.

  python roku-visualizer/render/show.py --work <folder> --still 3.2 14 30      pictures to look at
  python roku-visualizer/render/show.py --work <folder> --fps 60 --out show.mp4
"""
import argparse, json, math, os, re, subprocess, sys
from functools import lru_cache
from pathlib import Path

os.environ.setdefault('OPENCV_LOG_LEVEL', 'ERROR')
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / 'appletv/app/Channel62TV/Resources'
VIDEO = ROOT / 'docs/media/channel62-we-like-you.mp4'
W, H, CW, CH = 1920, 1080, 12, 20
COLS, ROWS = W // CW, H // CH
PRE, SONG, TAIL = 2.0, 82.36, 1.7          # typing before the song, the song, and "end sub"
WORK = Path('.')
TESTCARD = [(235, 235, 235), (30, 224, 235), (230, 212, 36), (48, 217, 26), (224, 38, 224), (48, 48, 219), (230, 51, 38)]  # BGR
GOLD, GREEN, PINK = (60, 190, 255), (110, 255, 120), (190, 110, 255)

# ---------------------------------------------------------------- the code
FILES = ['source/main.bs', 'components/MainScene.bs', 'components/FeedTask.bs', 'source/feedParser.bs', 'components/HubTabItem.bs', 'components/RailItem.bs']
TARGET = 'm.videoPlayer.control = "play"'
WORDS = r"\b(sub|end|function|if|then|else|while|for|each|in|to|step|return|as|and|or|not|exit|print|class|namespace|invalid|true|false)\b"


def code_stream():
    """The channel's Roku code as one long line, and a colour group for each letter."""
    text, kind = [], []
    for name in FILES:
        for line in (ROOT / 'src' / name).read_text(encoding='utf-8').splitlines():
            line = line.strip()
            if not line or any(ord(c) > 126 for c in line):
                continue
            k = np.zeros(len(line), int)
            for m in re.finditer(WORDS, line, re.I): k[m.start():m.end()] = 1
            for m in re.finditer(r'\b\d+(\.\d+)?\b', line): k[m.start():m.end()] = 3
            for m in re.finditer(r'"[^"]*"', line): k[m.start():m.end()] = 2
            if line.startswith("'"): k[:] = 4
            text.append(line + '  '); kind.append(np.r_[k, 0, 0])
    return ''.join(text), np.concatenate(kind)


KINDS = np.array([(200, 255, 190), (230, 140, 255), (90, 215, 255), (255, 200, 110), (150, 170, 150)], np.uint8)
FONT = 'C:/Windows/Fonts/CascadiaMono.ttf'


@lru_cache(None)
def font(size, path=FONT, style='Bold'):
    f = ImageFont.truetype(path, size)
    if style:
        try: f.set_variation_by_name(style)
        except OSError: pass
    return f


@lru_cache(None)
def letters():
    """The page: which letter stands in each cell. The line that starts the video is near the middle."""
    text, kind = code_stream()
    row, col = 25, 65
    begin = text.index(TARGET) - (row * COLS + col)
    if begin < 0: text, kind, begin = text * 2, np.r_[kind, kind], begin + len(text)
    pick = np.arange(begin, begin + ROWS * COLS) % len(text)
    codes = np.frombuffer(text.encode('ascii'), np.uint8)[pick].reshape(ROWS, COLS)
    return codes, kind[pick].reshape(ROWS, COLS), (row, col)


@lru_cache(None)
def atlas(scale):
    w, h = CW * scale, CH * scale
    f = font(round(w / 0.5859))
    out = np.zeros((128, h, w), np.uint8)
    for c in range(33, 127):
        im = Image.new('L', (w, h)); ImageDraw.Draw(im).text((0, h * 0.77), chr(c), font=f, fill=255, anchor='ls')
        out[c] = np.asarray(im)
    return out


def lay(codes, scale):
    a = atlas(scale)[codes]
    r, c, h, w = a.shape
    return a.transpose(0, 2, 1, 3).reshape(r * h, c * w)


@lru_cache(None)
def page(scale): return lay(letters()[0], scale)


@lru_cache(None)
def kinds(): return cv2.resize(KINDS[letters()[1]], (W, H), interpolation=cv2.INTER_NEAREST)


# ---------------------------------------------------------------- time, music, pictures
@lru_cache(None)
def theme(): return json.loads((APP / 'theme.json').read_text(encoding='utf-8'))


@lru_cache(None)
def beats(): return np.array(theme()['beats'])


def beat(t):
    """How far we are into the beat (0 to 1), and the beat's number."""
    b = beats(); i = int(np.clip(np.searchsorted(b, t, 'right') - 1, 0, len(b) - 2))
    return (t - b[i]) / (b[i + 1] - b[i]) if 0 <= t < b[-1] else 1.0, i


def pulse(t, k=5.0): return math.exp(-k * max(0.0, beat(t)[0])) if 0 <= t < beats()[-1] else 0.0
def hit(t, at, k=6.0): return math.exp(-k * (t - at)) if t >= at else 0.0
def ease(x): x = min(1.0, max(0.0, x)); return x * x * (3 - 2 * x)
def ramp(t, a, b): return min(1.0, max(0.0, (t - a) / (b - a)))


@lru_cache(None)
def spectrum():
    """How loud 32 bands of the song are, 100 times a second."""
    import wave
    with wave.open(str(WORK / 'theme.wav')) as f: a = np.frombuffer(f.readframes(f.getnframes()), np.int16) / 32768
    n, hop = 4096, 480
    a = np.pad(a, (n // 2, n)); w = np.hanning(n)
    edge = np.geomspace(45, 12000, 33) / (48000 / n)
    rows = []
    for i in range(0, len(a) - n, hop):
        s = np.abs(np.fft.rfft(a[i:i + n] * w))
        rows.append([s[int(edge[b]):max(int(edge[b]) + 1, int(edge[b + 1]))].mean() for b in range(32)])
    s = np.log1p(np.array(rows) * 6); s /= np.percentile(s, 98, axis=0)
    for i in range(1, len(s)): s[i] = np.clip(s[i], s[i - 1] * 0.991, s[i - 1] + 0.03)      # calm: bars may not flash
    return np.clip(s, 0, 1.1)


def bands(t): s = spectrum(); return s[min(len(s) - 1, max(0, int(t * 100)))]


BRIGHT = np.clip(255 * (lambda x: x * (0.55 + 0.45 * x * (3 - 2 * x)) * 1.12)((np.arange(256) / 255.0) ** 0.62), 0, 255).astype(np.uint8)


def vivid(img):
    """Brighter and more colourful, because letters cover less than half of the picture."""
    soft = cv2.resize(cv2.GaussianBlur(cv2.resize(img, (W // 8, H // 8), interpolation=cv2.INTER_AREA), (0, 0), 9), (W, H)); img = cv2.addWeighted(img, 1.75, soft, -0.75, 0)
    img = cv2.LUT(img, BRIGHT); g = cv2.cvtColor(cv2.cvtColor(img, cv2.COLOR_BGR2GRAY), cv2.COLOR_GRAY2BGR)
    return cv2.addWeighted(img, 1.55, g, -0.55, 0)


def load(path): return cv2.imdecode(np.fromfile(path, np.uint8), cv2.IMREAD_COLOR)      # cv2.imread can't open a path with an é in it on Windows


@lru_cache(6)
def still(n, plain=False):
    img = cv2.resize(load(WORK / 'src' / f'{n:05d}.jpg'), (W, H), interpolation=cv2.INTER_LINEAR)
    return img if plain else vivid(img)


def film(v, plain=False):
    """The music video at second v. In-between moments mix two frames."""
    x = max(0.0, min(5567.0, v * 25)); n = int(x); part = x - n
    return still(n + 1, plain) if part < 0.08 else cv2.addWeighted(still(n + 1, plain), 1 - part, still(n + 2, plain), part, 0)


@lru_cache(None)
def art(name): return cv2.resize(load(APP / name), (W, H), interpolation=cv2.INTER_AREA)


# ---------------------------------------------------------------- drawing
def ink(color, mask, floor=0.17, gain=1.75):
    """Colour seen through the letters. A little of it also shows between them."""
    lut = np.clip((floor + (gain - floor) * (np.arange(256) / 255.0)) * 127, 0, 255).astype(np.uint8)
    return cv2.multiply(color, cv2.cvtColor(cv2.LUT(mask, lut), cv2.COLOR_GRAY2BGR), scale=1 / 127)


def light(img, amount):
    """Brighter or darker, by one number or by a map with one value per pixel."""
    if np.isscalar(amount): return cv2.convertScaleAbs(img, alpha=float(amount))
    m = np.clip(amount * 127, 0, 255).astype(np.uint8)
    if m.shape != (H, W): m = cv2.resize(m, (W, H), interpolation=cv2.INTER_NEAREST)
    return cv2.multiply(img, cv2.cvtColor(m, cv2.COLOR_GRAY2BGR), scale=1 / 127)


def tint(img, color, power=1.0):
    g = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    lut = np.arange(256)[:, None] / 255.0
    hi = np.clip((lut - 0.62) / 0.38, 0, 1)
    c = lut * power * np.array(color) * (1 - hi * 0.5) + hi * 127
    return cv2.LUT(cv2.cvtColor(g, cv2.COLOR_GRAY2BGR), np.clip(c, 0, 255).astype(np.uint8)[:, None, :])


def mix(a, b, x): return a if x <= 0 else b if x >= 1 else cv2.addWeighted(a, 1 - x, b, x, 0)


def blend(a, b, m):
    """b over a, where m (0 to 1 per pixel) says so."""
    m3 = cv2.cvtColor(np.clip(m * 255, 0, 255).astype(np.uint8), cv2.COLOR_GRAY2BGR)
    return cv2.add(cv2.multiply(a, 255 - m3, scale=1 / 255), cv2.multiply(b, m3, scale=1 / 255))


def noise(*n): x = np.sin(np.dot(np.array(n, float).T, np.array([12.9898, 78.233, 37.719])[:len(n)])) * 43758.5453; return x - np.floor(x)


def rain(t, strength=1.0, speed=1.0, drops=2):
    """Falling light, one value per cell. The code stands still; the light passes over it."""
    c = np.arange(COLS); y = np.arange(ROWS)[:, None]; out = np.zeros((ROWS, COLS))
    for d in range(drops):
        n = noise(c, c * 0 + d * 17.0); tail = 12 + n * 22; loop = ROWS + tail + 6
        head = (t * speed * (14 + 26 * noise(c, c * 0 + d + 3.0)) + n * 997) % loop
        k = 1 - (head - y) / tail
        k = np.where((y <= head) & (k > 0), np.abs(k) ** 2.2, 0) + np.where(np.abs(y - head) < 0.9, 0.9, 0)
        out = np.maximum(out, k)
    return out * strength


def view(cx, cy, z, picture=None):
    """The page seen by a camera at (cx, cy), z times closer. Returns the letters, and the picture that is painted on them."""
    level = 1 if z <= 1.05 else 2 if z <= 2.2 else 4
    m = np.array([[z / level, 0, W / 2 - cx * z], [0, z / level, H / 2 - cy * z]])
    mask = page(1) if z == 1 and cx == W / 2 and cy == H / 2 else cv2.warpAffine(page(level), m, (W, H), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)
    if picture is None: return mask, None
    m = np.array([[z, 0, W / 2 - cx * z], [0, z, H / 2 - cy * z]])
    return mask, (picture if z == 1 and cx == W / 2 else cv2.warpAffine(picture, m, (W, H), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT))


@lru_cache(None)
def grid(): return np.meshgrid(np.arange(W, dtype=np.float32), np.arange(H, dtype=np.float32))


def coded(picture, t, z=1.0, cx=W / 2, cy=H / 2, floor=0.46, gain=1.5, glow=0.26):
    """The basic look: a picture made of code, with falling light."""
    mask, painted = view(cx, cy, z, picture)
    return light(ink(painted, mask, floor, gain), 0.88 + 0.08 * pulse(t) + rain(t, glow))


def pose(ax, ay, az, scale, dz=0.0, x=W / 2, y=H / 2, w=1.0, h=1.0, far=1500.0):
    """Where a flat w by h picture lands when it's turned in space."""
    ca, sa, cb, sb, cc, sc = math.cos(ax), math.sin(ax), math.cos(ay), math.sin(ay), math.cos(az), math.sin(az)
    r = np.array([[1, 0, 0], [0, ca, -sa], [0, sa, ca]]) @ np.array([[cb, 0, sb], [0, 1, 0], [-sb, 0, cb]]) @ np.array([[cc, -sc, 0], [sc, cc, 0], [0, 0, 1]])
    place = np.array([[scale, 0, -w * scale / 2], [0, scale, -h * scale / 2], [0, 0, 1]])
    k = np.array([[far, 0, x], [0, far, y], [0, 0, 1.0]])
    m = np.column_stack([r[:, 0], r[:, 1], r[:, 2] * dz + np.array([0, 0, far])])
    return k @ m @ place


@lru_cache(None)
def logo():
    im = np.asarray(Image.open(APP / 'logo.png').convert('RGBA')); return im[..., [2, 1, 0]].copy(), im[..., 3].copy()


def logo3d(img, ax, ay, az, scale, y=H * 0.44, x=W / 2, coding=True, depth=70):
    """The 62½, thick and turning, with code running over its face."""
    face, alpha = logo(); h, w = alpha.shape; ends = []
    for dz in (-depth / 2, depth / 2): ends.append(cv2.perspectiveTransform(np.array([[[0, 0], [w, 0], [w, h], [0, h]]], np.float32), pose(ax, ay, az, scale, dz=dz, x=x, y=y, w=w, h=h))[0])
    ends = np.vstack(ends); x0, y0 = np.maximum(0, np.floor(ends.min(0)) - 2).astype(int); x1, y1 = np.minimum((W, H), np.ceil(ends.max(0)) + 2).astype(int)
    if x1 - x0 < 4 or y1 - y0 < 4: return img
    img = img.copy(); whole, img = img, img[y0:y1, x0:x1]; size = (int(x1 - x0), int(y1 - y0)); move = np.array([[1, 0, -x0], [0, 1, -y0], [0, 0, 1.0]])
    for i in range(15, -1, -1):
        m = move @ pose(ax, ay, az, scale, dz=i / 15 * depth - depth / 2, x=x, y=y, w=w, h=h)
        a = cv2.warpPerspective(alpha, m, size, flags=cv2.INTER_LINEAR)
        if i:
            c = np.array((150, 40, 60)) * (0.45 + 0.55 * (1 - i / 15)); layer = np.full((size[1], size[0], 3), c, np.uint8)
        else:
            layer = cv2.warpPerspective(face, m, size, flags=cv2.INTER_LINEAR)
            if coding: layer = ink(layer, cv2.warpPerspective(page(1)[300:300 + h, 200:200 + w], m, size, flags=cv2.INTER_LINEAR), 0.8, 1.12)
        img = blend(img, layer, a / 255.0)
    whole[y0:y1, x0:x1] = img
    return whole


@lru_cache(64)
def words_mask(text, size, path='C:/Windows/Fonts/ariblk.ttf'):
    f = font(size, path, None); box = f.getbbox(text)
    im = Image.new('L', (box[2] - box[0] + 24, box[3] - box[1] + 24)); ImageDraw.Draw(im).text((12 - box[0], 12 - box[1]), text, font=f, fill=255)
    return np.asarray(im)


def big_words(img, text, t, at, color, y=H * 0.43, wide=1480, tilt=0.0):
    """Huge words that slam in, cut out of the code."""
    m = words_mask(text, 260); s = wide / m.shape[1] * (1 + 0.5 * hit(t, at, 8))
    p = pose(0.0, tilt * hit(t, at, 3), tilt * 0.25, s, y=y, w=m.shape[1], h=m.shape[0])
    a = cv2.warpPerspective(m, p, (W, H), flags=cv2.INTER_LINEAR) / 255.0
    edge = cv2.dilate((a * 255).astype(np.uint8), np.ones((13, 13), np.uint8)) / 255.0
    face = ink(np.full((H, W, 3), color, np.uint8), page(1), 0.66, 1.2)
    return blend(blend(img, np.zeros_like(img), edge * 0.86), face, a)


# ---------------------------------------------------------------- the show, in order
def typing(t):
    """One line of code, typed. It's the line that really starts this video on the Roku."""
    row, col = letters()[2]; z = 5.0
    if t > 0: z = math.exp(math.log(5.0) * (1 - ease(t / 2.0)))
    cx, cy = (col + len(TARGET) / 2) * CW, (row + 0.5) * CH
    k = ease(max(0, t) / 2.0); cx, cy = cx + (W / 2 - cx) * k, cy + (H / 2 - cy) * k
    mask, color = view(cx, cy, z, kinds())
    typed = len(TARGET) * ramp(t, -1.7, -0.55)
    show = np.zeros((ROWS, COLS), np.float32); show[row, col:col + int(typed)] = 1.25
    if t >= 0:                                      # the static: every letter flickers on its own
        n = noise(*[a.ravel() for a in np.meshgrid(np.arange(COLS), np.arange(ROWS))], np.full(ROWS * COLS, int(t * 30))).reshape(ROWS, COLS)
        color = mix(color, np.full_like(color, 205), ramp(t, 0, 0.3))
        show = np.maximum(show * (1 - ramp(t, 0.2, 1.2)), (0.30 + 0.38 * n ** 1.6 + 0.3 * n ** 1.6 * ramp(t, 1.0, 1.6)) * ramp(t, 0, 0.35))
    lit = cv2.warpAffine(show.astype(np.float32), np.array([[CW * z, 0, W / 2 - cx * z + CW * z / 2 - 0.5], [0, CH * z, H / 2 - cy * z + CH * z / 2 - 0.5]]), (W, H), flags=cv2.INTER_NEAREST, borderMode=cv2.BORDER_WRAP if t >= 0 else cv2.BORDER_CONSTANT)
    img = light(ink(color, mask, 0.0 if t < 0 else 0.05, 1.5), lit)
    if t < 0.1 and (typed < len(TARGET) and typed > 0 or int((t + 9) * 2.6) % 2):
        x = int(((col + int(typed)) * CW - cx) * z + W / 2); y = int((row * CH - cy) * z + H / 2)
        cv2.rectangle(img, (x + 6, y + 10), (x + int(CW * z) - 8, y + int(CH * z) - 8), (110, 235, 120), -1)
    return img


def sunshine(t):
    pic = film(24.0 + (t - 2.0)); img = coded(pic, t, 1.02 + 0.03 * (t - 2))
    x, y = grid(); d = np.hypot(x - W / 2, y - H * 0.45)
    if t < 3.2:
        r = 1500 * ramp(t, 2.0, 2.75) ** 1.4; ring = np.exp(-((d - r) / 90) ** 2)
        img = blend(typing(min(t, 2.0) if t < 2 else t), img, np.clip((r - d) / 60 + 0.5, 0, 1))
        img = cv2.add(img, ink(cv2.merge([(ring * c).astype(np.uint8) for c in (70, 190, 255)]), page(1), 0.6, 1.5))
    if t > 2.5:                                     # the dial: rings with marks, turning like a tuning knob
        a = np.arctan2(y - H * 0.45, x - W / 2) + (t - 2.5) * 0.22; k = ramp(t, 2.54, 3.0) * (1 - ramp(t, 3.75, 4.0))
        marks = np.exp(-((d - 400) / 16) ** 2) * 0.8 + np.exp(-((d - 440) / 26) ** 2) * (np.cos(a * 36) > 0.72)
        img = cv2.add(img, ink(cv2.merge([(marks * k * c).astype(np.uint8) for c in (90, 215, 255)]), page(1), 0.55, 1.4))
    return img


@lru_cache(None)
def world():
    tiles = [15, 26, 41, 50, 57, 66, 76, 90, 98, 110, 117, 125, 135, 150, 155, 219]
    rows = [np.hstack([cv2.resize(still(int(tiles[(r * 5 + c) % 16] * 25)), (480, 270)) for c in range(8)]) for r in range(5)]
    return cv2.resize(np.vstack(rows), (3840, 1920))


def globe(t):
    """The world, made of the channel's pictures, and the pictures made of code."""
    x, y = grid(); cx, cy, r = W / 2, H * 0.44, 395 + 14 * pulse(t)
    nx, ny = (x - cx) / r, (y - cy) / r; q = nx * nx + ny * ny; inside = q < 1
    nz = np.sqrt(np.clip(1 - q, 0, 1)); ti = 0.35; yy = ny * math.cos(ti) - nz * math.sin(ti); zz = ny * math.sin(ti) + nz * math.cos(ti)
    lon = np.arctan2(nx, zz) + (t - 4) * 0.75; lat = np.arcsin(np.clip(yy, -1, 1))
    u, v = (lon / (2 * math.pi) % 1.0 * 3839).astype(np.float32), ((lat / math.pi + 0.5) * 1919).astype(np.float32)
    tex = cv2.remap(world(), u, v, cv2.INTER_LINEAR); m = cv2.remap(page(1), u % W, v % H, cv2.INTER_LINEAR)
    awake = ramp(t, 5.7, 6.9)
    lit = ink(mix(tint(tex, (150, 140, 130), 0.7), tex, awake), m, 0.42, 1.6)
    shade = (0.25 + 0.95 * np.clip(nx * -0.45 + ny * -0.5 + nz * 0.8, 0, 1)) * (0.5 + 0.62 * awake) * inside
    img = light(lit, shade)
    halo = np.exp(-np.clip(np.sqrt(q) - 1, 0, 9) * 5) * ~inside * (0.25 + 0.6 * awake)
    back = light(ink(kinds(), page(1), 0, 0.9), 0.05 + rain(t, 0.45)); back[inside] = 0
    return cv2.add(cv2.add(img, back), cv2.merge([(halo * c).astype(np.uint8) for c in (200, 120, 50)]))


def tear(img, t, hits, power=1.0):
    """The picture loses hold and slides sideways, line by line, until the tuning catches it."""
    k = max(hit(t, a, 5.5) for a in hits) * power
    if k < 0.01: return img
    r = np.arange(ROWS); s = (noise(r // 3, r * 0 + 7.0) - 0.5) * 300 * k ** 1.2 + np.sin(r * 0.35 + t * 2) * 30 * k      # each line slides home once, without flicker
    x, y = grid(); mx = (x + np.repeat(s, CH)[:, None].astype(np.float32)) % W; my = (y + 90 * k * k) % H
    return cv2.remap(img, mx.astype(np.float32), my.astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)


def heart(t):
    x, y = grid(); s = 400 * (1 + 0.13 * pulse(t, 4)) * (0.25 + 0.75 * ease((t - 8.6) / 0.35))
    a = np.linspace(0, 2 * math.pi, 200); k = s / 15.5
    line = np.stack([W / 2 + k * 16 * np.sin(a) ** 3, H * 0.41 - k * (13 * np.cos(a) - 5 * np.cos(2 * a) - 2 * np.cos(3 * a) - np.cos(4 * a))], -1).astype(np.int32)
    inside = np.zeros((H, W), np.float32); cv2.fillPoly(inside, [line], 1.0, cv2.LINE_AA)
    rim = np.zeros((H, W), np.float32); cv2.polylines(rim, [line], True, 1.0, 22, cv2.LINE_AA); rim = cv2.GaussianBlur(rim, (0, 0), 7)
    pic = film(37.4 + (t - 8.68) * 1.3)
    img = light(ink(tint(pic, (190, 90, 255), 0.7), page(1), 0.05, 0.9), 0.35 + rain(t, 0.6))
    img = blend(img, coded(pic, t, 1.0, glow=0.2), inside)
    return cv2.add(img, ink(cv2.merge([(rim * c).astype(np.uint8) for c in (200, 90, 255)]), page(1), 0.55, 1.5))


def speakers(t):
    """The song's 32 bands, as columns of code in the colours of the test card."""
    b = bands(t); tall = np.repeat(b, 5) * 40; r = np.arange(ROWS)[:, None]; base = 46
    up = (r <= base) & (r > base - tall); cap = np.abs(r - (base - tall)) < 0.8; low = (r > base) & (r < base + tall * 0.2)
    amount = np.where(up, 0.62 + 0.4 * (base - r) / 42, 0.30 * (r <= base)) + cap * 0.25 + low * 0.2      # unlit parts still glow, as on an old stereo
    c = np.array(TESTCARD, np.uint8)[(np.arange(COLS) * 7 // COLS)]
    color = cv2.resize(np.repeat(c[None], ROWS, 0), (W, H), interpolation=cv2.INTER_NEAREST)
    img = light(ink(color, page(1), 0.3, 1.5), amount)
    return cv2.add(img, light(coded(film(86 + (t - 10.4)), t), 0.28))


def crowd(t, v, dim=1.0): return light(coded(film(v), t, 1.0 + 0.02 * pulse(t)), dim)


def turning(t, start, img, y=H * 0.44):
    s = t - start; k = 1 + 0.9 * math.exp(-7 * max(0, s))
    return logo3d(img, 0.12 * math.sin(s * 2.1), 0.62 * math.sin(s * 1.55) + 1.15 * math.exp(-4 * max(0, s)), 0.05 * math.sin(s * 3), 1.12 * k * (1 + 0.05 * pulse(t)), y=y)


def tunnel(t, start=18.4, stop=26.63):
    """Flying through a pipe of code towards the next picture."""
    x, y = grid(); s = t - start; k = ramp(t, start, stop)
    cx, cy = W / 2 + 150 * math.sin(s * 0.9) * (1 - k), H * 0.45 + 80 * math.sin(s * 1.3) * (1 - k)
    dx, dy = x - cx, y - cy; d = np.hypot(dx, dy) + 1; a = np.arctan2(dy, dx) + 0.5 * math.sin(s * 0.7) + 90 / d
    along = 152000 / d + s * 330 + 50 * (beat(t)[1] + ease(beat(t)[0] * 1.6))
    u, v = (a / (2 * math.pi) % 1.0 * W * 4 % W).astype(np.float32), (along * 3.2 % H).astype(np.float32)
    m = cv2.remap(page(1), u, v, cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)
    ring = along / 620; one = ring.astype(int); part = np.clip((ring - one - 0.8) * 5, 0, 1)[..., None]      # wide rings: colours may not flash
    c = np.array(TESTCARD, np.float32); c[0], c[5] = (185, 185, 185), (60, 170, 250); color = (c[one % 7] * (1 - part) + c[(one + 1) % 7] * part).astype(np.uint8)
    near = np.clip((d - 40) / 520, 0, 1) ** 0.8
    img = light(ink(color, m, 0.52, 1.12), near * (0.66 + 0.06 * pulse(t)))
    r = 46 * math.exp(math.log(1250 / 46) * max(0.0, k) ** 2.6); inside = np.clip((r - d) / 6 + 0.5, 0, 1)
    z = max(0.12, min(1.0, 2.15 * r / H)); pic = tint(film(52.3), (120, 255, 130), 0.95)
    small = cv2.warpAffine(coded(pic, t, 1.0), np.array([[z, 0, cx - W / 2 * z], [0, z, cy - H * 0.45 * z]]), (W, H), flags=cv2.INTER_AREA)
    return cv2.add(blend(img, small, inside), cv2.merge([(np.exp(-((d - r) / 14) ** 2) * c).astype(np.uint8) for c in (190, 235, 255)]))


def conan(t):
    s = t - 26.63; pic = film(52.3 + s * 0.98); z = 1 + 0.018 * s; shake = 0.0
    for a in (34.91, 36.04): shake = max(shake, hit(t, a, 5))
    img = coded(mix(tint(pic, (120, 255, 130), 0.95), pic, ramp(t, 27.45, 28.1)), t, z + 0.09 * shake, W / 2, H * 0.47)
    hush = ramp(t, 32.7, 32.95) * (1 - ramp(t, 34.8, 34.92))
    if hush > 0:                                    # "Shhh!": the lights go down
        x, y = grid(); spot = np.exp(-(((x - 1150) / 300) ** 2 + ((y - 330) / 300) ** 2) ** 1.5)
        img = light(img, 1 - hush + hush * (0.07 + spot))
    return img


def pancake(t):
    """The whole screen is the pancake."""
    pic = film(62.3 + (t - 36.3) * 1.05); neon = ramp(t, 39.05, 39.4) * (1 - ramp(t, 41.9, 42.3))
    if neon > 0:
        a = 0.5 + 0.5 * math.sin(t * 5); duo = tint(pic, tuple(np.array((255, 70, 170)) * a + np.array((190, 60, 255)) * (1 - a)), 1.1)
        blue = ramp(t, 40.7, 41.1); pic = mix(pic, mix(duo, tint(pic, (255, 170, 60), 1.1), blue), neon * 0.75)
    zoom = 1 + 0.5 * ease(ramp(t, 42.1, 44.43)) ** 2
    img = coded(pic, t, zoom, W / 2, H * (0.5 - 0.03 * (zoom - 1)))
    for start, long, turns in ((36.85, 1.9, 1), (40.76, 1.6, -1)):
        k = ramp(t, start, start + long)
        if 0 < k < 1:
            a = 2 * math.pi * turns * ease(k); up = math.sin(math.pi * k)
            p = pose(a, 0.25 * up, 0.12 * up * turns, 1 - 0.42 * up, y=H / 2 - 120 * up, w=W, h=H, far=1700)
            side = img if math.cos(a) > 0 else cv2.flip(ink(np.full((H, W, 3), (60, 135, 200), np.uint8), page(1), 0.7, 1.1), 0)
            back = light(ink(kinds(), page(1), 0, 0.9), 0.04 + rain(t, 0.22))
            img = cv2.add(cv2.warpPerspective(side, p, (W, H)), blend(back, np.zeros_like(back), cv2.warpPerspective(np.ones((H, W), np.float32), p, (W, H))))
    return img


CHANT = [(44.43, 'WE LIKE YOU!'), (45.38, '¡NOS GUSTAS!'), (46.30, 'TU NOUS PLAIS !'), (47.01, 'YES, EVEN YOU!'), (47.83, 'WIR MÖGEN DICH!'), (48.58, 'CI PIACI!'), (49.46, 'WE LIKE YOU!')]


def chant(t):
    img = crowd(t, 106.3 + (t - 44.43) * 1.05, 0.7)
    if t >= 50.2: return turning(t, 50.2, img)
    i = max(i for i, (a, _) in enumerate(CHANT) if t >= a - 0.02 or i == 0); at, text = CHANT[i]
    return big_words(img, text, t, at, TESTCARD[(i * 3 + 1) % 7], tilt=0.35 if i % 2 else -0.35)


def street(t):
    pic = film(72.3 + (t - 51.5) * 1.3); silver = 1 - ramp(t, 56.9, 57.7); wet = ramp(t, 54.9, 55.3) * (1 - ramp(t, 57.2, 57.8))
    pic = mix(pic, tint(pic, (225, 215, 200), 1.0), silver); img = coded(pic, t, 1.03, glow=0.3)
    if wet > 0:
        x, y = grid(); bend = (np.sin(y * 0.05 + t * 9) * 5 * wet * np.clip(y / H, 0, 1)).astype(np.float32)
        img = cv2.remap(img, x + bend, y, cv2.INTER_LINEAR)
        img = cv2.add(light(img, 1 - 0.35 * wet), light(ink(np.full_like(img, (255, 225, 190)), page(1), 0.03, 1.2), rain(t, 1.25 * wet, 2.1, 4)))
    return light(img, 1 + 0.35 * hit(t, 57.5, 2.5)) if t > 57.5 else img


def mountains(t):
    """Every letter stands as high as its picture is bright, and jumps with the drums."""
    pic = film(84.2 + (t - 58.1) * 1.15); rows = 46; img = np.zeros((H, W, 3), np.uint8)
    rise = ease(ramp(t, 58.0, 59.0)) * (1 - ease(ramp(t, 65.9, 66.4))); power = rise * (0.9 + 0.1 * pulse(t, 3))
    small = cv2.resize(pic, (COLS, rows), interpolation=cv2.INTER_AREA); tall = cv2.GaussianBlur(small.max(2).astype(np.float32) / 255, (0, 0), 1.0)
    tall += np.repeat(bands(t), 5)[None] * 0.12; wide = cv2.resize(pic, (W, rows * CH), interpolation=cv2.INTER_LINEAR)
    body = ink(wide, lay(letters()[0][:rows], 1), 0.42, 1.55); xs = np.arange(W)
    for r in range(rows):
        k = r / (rows - 1); s = 1 + rise * (-0.42 + 0.62 * k); strip = body[r * CH:r * CH + CH]
        h = np.repeat(tall[r], CW)
        if abs(s - 1) > 0.004:
            m = np.array([[s, 0, W / 2 * (1 - s)], [0, 1, 0]]); strip = cv2.warpAffine(strip, m, (W, CH)); h = cv2.warpAffine(h[None], m, (W, 1), borderMode=cv2.BORDER_REPLICATE)[0]
        y = r * H / rows * (1 - rise) + (250 + 740 * k ** 1.25) * rise; n = int(CH + 70 * rise)
        full = np.zeros((n, W, 3), np.uint8); full[:CH] = strip
        if n > CH: full[CH:] = (strip[CH - 3].astype(np.float32) * 0.22).astype(np.uint8)
        ys = (y - h * 190 * power)[None].astype(int) + np.arange(n)[:, None]; ok = (ys >= 0) & (ys < H)
        X = np.broadcast_to(xs, ys.shape); img[ys[ok], X[ok]] = full[ok]
    return light(img, 0.95 + 0.12 * pulse(t))


@lru_cache(None)
def flower():
    n = 160; y, x = np.mgrid[:n, :n] / (n / 2) - 1; d, a = np.hypot(x, y), np.arctan2(y, x); out = np.zeros((n, n, 4))
    for i in range(6):
        r = 0.95 - i * 0.15; on = d < r * (0.86 + 0.14 * np.cos(a * (13 - i) + i * 0.7)); s = 0.62 + 0.38 * d / r - 0.05 * (i % 2)
        for c, v in enumerate((20 + i * 8, 110 + i * 16, 255)): out[..., c][on] = (v * s)[on] if np.ndim(v * s) else v
        out[..., 3][on] = 1
    return out


def petals(img, t, start, count=26, stop=99.0):
    s = t - start; x, y = grid()
    for i in range(count):
        n = noise([i], [3.0])[0]; size = int(46 + 74 * noise([i], [8.0])[0]); py = -100 + (s * (230 + 200 * n) - 330 * noise([i], [5.0])[0])
        if py < -size or py > H + size or s < 0: continue
        px = W * noise([i], [1.0])[0] + 60 * math.sin(t * 2 + i); m = cv2.getRotationMatrix2D((80, 80), t * 90 * (n - 0.4) + i * 40, size / 160); m[:, 2] += (size - 160) / 2
        f = cv2.warpAffine(flower(), m, (size, size)); a, b = int(px), int(py); x0, y0, x1, y1 = max(0, a), max(0, b), min(W, a + size), min(H, b + size)
        if x1 <= x0 or y1 <= y0: continue
        f = f[y0 - b:y1 - b, x0 - a:x1 - a]; code = 0.6 + 0.75 * page(1)[y0:y1, x0:x1, None] / 255.0; q = f[..., 3:] * (1 - ramp(t, stop, stop + 0.5))
        img[y0:y1, x0:x1] = np.clip(img[y0:y1, x0:x1] * (1 - q) + f[..., :3] * code * q, 0, 255).astype(np.uint8)
    return img


def bubbles(t):
    """Soap bubbles drift by. Inside each one you see the film itself."""
    pic = film(94.4 + (t - 66.3) * 1.25); img = coded(pic, t, 1.0); src = film(94.4 + (t - 66.3) * 1.25, True)
    for i in range(11):
        n, q = noise([i], [2.0])[0], noise([i], [6.0])[0]; r = int((70 + 120 * q) * ease(ramp(t, 66.2 + i * 0.07, 66.7 + i * 0.07)) * (1 - ramp(t, 70.5, 70.9)))
        if r < 6: continue
        cx = int(W * (0.06 + 0.088 * i) + 50 * math.sin(t * 1.3 + i * 2)); cy = int(H * 1.08 - ((t - 66.2) * (120 + 110 * n) + 850 * noise([i], [9.0])[0]) % (H * 1.25))
        x0, x1, y0, y1 = max(0, cx - r), min(W, cx + r), max(0, cy - r), min(H, cy + r)
        if x1 <= x0 or y1 <= y0: continue
        gx, gy = np.meshgrid(np.arange(x0, x1, dtype=np.float32), np.arange(y0, y1, dtype=np.float32)); dx, dy = gx - cx, gy - cy; d = np.hypot(dx, dy) / r
        k = 0.42 + 0.5 * d ** 3; look = cv2.remap(src, cx + dx * k, cy + dy * k, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT).astype(np.float32)
        ang = np.arctan2(dy, dx); rim = np.clip((d - 0.8) / 0.2, 0, 1) ** 2; film_c = np.stack([128 + 127 * np.sin(ang * 2 + d * 9 + t * 2 + p) for p in (0, 2.1, 4.2)], -1)
        shine = np.exp(-(((dx / r + 0.4) / 0.16) ** 2 + ((dy / r + 0.48) / 0.1) ** 2)) * 200
        look = look * 1.35 * (1 - rim[..., None] * 0.55) + film_c * rim[..., None] * 0.8 + shine[..., None]; a = np.clip((1 - d) * r / 2, 0, 1)[..., None]
        img[y0:y1, x0:x1] = np.clip(img[y0:y1, x0:x1] * (1 - a) + look * a, 0, 255).astype(np.uint8)
    return petals(img, t, 67.76)


def retune(t):
    img = coded(art('testcard.jpg'), t)
    if t >= 72.46:
        second = t >= 73.2; img = crowd(t, 109.5 + (t - 72.4), 0.6)
        return petals(big_words(img, 'WE LIKE YOU!', t, 73.2 if second else 72.48, TESTCARD[1 if second else 4], tilt=0.35 if second else -0.35), t, 67.76)
    return tear(img, t, (70.96, 71.7))


def disco(t):
    """A mirror ball. Each mirror shows a piece of the dance."""
    pic = film(98.5 + (t - 74.2) * 1.3); x, y = grid(); cx, cy, r = W / 2, 350, 235
    a = np.arctan2(y - cy, x - cx); d = np.hypot(x - cx, y - cy); beams = np.clip(np.cos(a * 9 + t * 1.6) * 0.5 + np.cos(a * 5 - t * 1.1) * 0.5, 0, 1) ** 2 * np.clip(1.15 - d / 1500, 0, 1)
    hue = (a / (2 * math.pi) * 180 + t * 40) % 180; tone = cv2.cvtColor(np.dstack([hue.astype(np.uint8), np.full((H, W), 150, np.uint8), (beams * 120).astype(np.uint8)]), cv2.COLOR_HSV2BGR)
    img = cv2.add(coded(pic, t), ink(tone, page(1), 0.28, 1.1))      # soft beams, no zoom on the beat: together they flashed
    nx, ny = (x - cx) / r, (y - cy) / r; q = nx * nx + ny * ny; inside = q < 1; nz = np.sqrt(np.clip(1 - q, 0, 1))
    lat = np.arcsin(np.clip(ny, -1, 1)); lon = np.arctan2(nx, nz) + t * 0.28; i, j = np.floor(lat * 7.2), np.floor(lon * 7.2); n = noise(i.ravel(), j.ravel()).reshape(H, W)
    edge = np.minimum(np.minimum(lat * 7.2 % 1, 1 - lat * 7.2 % 1), np.minimum(lon * 7.2 % 1, 1 - lon * 7.2 % 1)) > 0.06
    mirror = cv2.remap(pic, ((n * W + nx * 260) % W).astype(np.float32), ((n * 7919 % 1 * H + ny * 200) % H).astype(np.float32), cv2.INTER_LINEAR)
    flash = np.clip(np.sin(n * 40 + t * 2.2), 0, 1) ** 8; ball = light(mirror, (0.7 + 0.9 * nz) * edge); ball = cv2.add(ball, cv2.merge([(flash * edge * 210).astype(np.uint8)] * 3))
    img[inside] = ball[inside]; cv2.line(img, (cx.__int__(), 0), (int(cx), cy - r), (170, 170, 170), 5)
    return turning(t, 76.3, img, y=H * 0.5) if t >= 76.3 else img


FILL = [78.15, 78.55, 78.95, 79.35, 79.75]


def last(t):
    """Four drum hits, and the letters get finer each time. On the last one the code turns into the picture."""
    pic = film(218.5 + (t - 78.15)); step = sum(t >= a - 0.01 for a in FILL) - 1
    if step < 4:
        scale = (8, 4, 2, 1)[max(0, step)]; codes = letters()[0][20:20 + -(-ROWS // scale), 66:66 + -(-COLS // scale)] if scale > 1 else letters()[0]
        mask = lay(codes, scale)[:H, :W]; flat = cv2.resize(cv2.resize(pic, (W // (CW * scale), H // (CH * scale)), interpolation=cv2.INTER_AREA), (W, H), interpolation=cv2.INTER_NEAREST)
        img = ink(flat if scale > 1 else pic, mask, 0.42, 1.5); return light(img, 0.92 + 0.35 * hit(t, FILL[max(0, step)], 9))
    img = mix(coded(pic, t), film(218.5 + (t - 78.15), True), ease(ramp(t, 79.75, 80.05))); img = light(img, 1 + 0.45 * hit(t, 79.75, 3.2))
    off = ramp(t, 81.75, 82.2)
    if off > 0:                                     # an old television switching off
        tall = max(0.004, (1 - ease(min(1, off * 1.7))) ** 2); wide = 1.0 if off < 0.6 else max(0.003, 1 - ease((off - 0.6) / 0.4))
        img = cv2.warpAffine(light(img, 1 + 1.5 * off), np.array([[wide, 0, W / 2 * (1 - wide)], [0, tall, H / 2 * (1 - tall)]]), (W, H), flags=cv2.INTER_AREA)
        if off >= 1: img[:] = 0
    return img


def goodbye(t):
    img = np.zeros((H, W, 3), np.uint8); n = int(7 * ramp(t, 82.55, 82.95)); im = Image.fromarray(img); d = ImageDraw.Draw(im); f = font(84)
    d.text((820, 540), 'end sub'[:n], font=f, fill=(230, 140, 255)[::1], anchor='lm')
    if int(t * 2.6) % 2: d.rectangle((826 + n * 49, 498, 868 + n * 49, 582), fill=(110, 235, 120))
    return light(np.asarray(im), 1 - ramp(t, 83.6, 84.0))


def scene(t):
    if t < 2.0: return typing(t)
    if t < 4.0: return sunshine(t)
    if t < 7.15: return mix(sunshine(3.99), globe(t), ramp(t, 4.0, 4.25)) if t < 4.25 else globe(t)
    if t < 8.62: return tear(coded(art('testcard.jpg'), t), t, (7.2, 7.92))
    if t < 10.36: return heart(t)
    if t < 12.4: return speakers(t)
    if t < 13.88: return turning(t, 12.4, speakers(t))
    if t < 18.4: return turning(t, 12.4, tear(crowd(t, 106.3 + (t - 13.88), 0.6 + 0.3 * max(hit(t, 15.0, 2), hit(t, 16.7, 2))), t, (17.52,), 0.7))
    if t < 26.63: return tunnel(t)
    if t < 36.28: return conan(t)
    if t < 44.41: return pancake(t)
    if t < 51.5: return chant(t)
    if t < 58.0: return street(t)
    if t < 66.3: return mountains(t)
    if t < 70.94: return bubbles(t)
    if t < 74.2: return retune(t)
    if t < 78.13: return disco(t)
    if t < 82.36: return last(t)
    return goodbye(t)


# ---------------------------------------------------------------- words on top
TALK = [  # second, who, words, how long
    (2.7, 62, 'every letter here is our own roku code.', 3.2), (4.3, 5, 'EVEN THE DOG IS CODE!!', 2.4),
    (13.0, 5, "THAT'S US! WE'RE HUGE!", 2.4), (18.7, 62, 'small box. big tunnel.', 2.6), (20.2, 5, 'WHEEEEEEE!', 2.0),
    (22.6, 62, 'keep your letters inside the tunnel.', 3.0), (24.2, 5, "I DROPPED A COMMA!", 2.2),
    (27.0, 62, 'librarian.sword = true', 3.0), (33.1, 5, 'shhh.', 1.6), (36.9, 5, 'PANCAKE OVERFLOW!!', 2.2), (38.0, 62, 'returning pancake.', 2.4),
    (55.1, 62, 'raining code.', 2.2), (55.9, 5, "I'M ALL WET!!", 1.8), (58.9, 62, 'mountains. made of text.', 2.6), (60.4, 5, 'I CAN SEE MY HOUSE!', 2.2),
    (66.8, 5, 'BUBBLE SORT!!', 2.0), (68.0, 62, 'already sorted.', 2.0), (74.5, 62, 'disco = true', 1.7), (79.95, 62, 'end of code. start of dog.', 1.9), (80.7, 5, 'GOOD DOG!!', 1.2)]


@lru_cache(64)
def pixel_words(text):
    f = font(19, FONT); n = int(f.getlength(text)) + 4; im = Image.new('L', (n, 26)); ImageDraw.Draw(im).text((2, 20), text, font=f, fill=255, anchor='ls')
    return cv2.resize(((np.asarray(im) > 110) * 255).astype(np.uint8), None, fx=3, fy=3, interpolation=cv2.INTER_NEAREST)


def stamp(img, mask, color, x, y, a=1.0, border=9):
    h, w = mask.shape; x, y = int(x), int(y); pad = border + 3; m = cv2.copyMakeBorder(mask, pad, pad, pad, pad, cv2.BORDER_CONSTANT); x -= pad; y -= pad
    x0, y0, x1, y1 = max(0, x), max(0, y), min(W, x + m.shape[1]), min(H, y + m.shape[0])
    if x1 <= x0 or y1 <= y0: return img
    edge = cv2.GaussianBlur(cv2.dilate(m, np.ones((border, border), np.uint8)), (0, 0), 1.5)[y0 - y:y1 - y, x0 - x:x1 - x, None] / 255.0 * a * 0.9; m = m[y0 - y:y1 - y, x0 - x:x1 - x, None] / 255.0 * a
    c = color[y0 - y:y1 - y, None] if isinstance(color, np.ndarray) and color.ndim == 2 else np.array(color, float); part = img[y0:y1, x0:x1] * (1 - edge)
    if isinstance(c, np.ndarray) and c.ndim == 3 and c.shape[0] != part.shape[0]: c = c[:part.shape[0]]
    img[y0:y1, x0:x1] = np.clip(part * (1 - m) + c * m, 0, 255).astype(np.uint8); return img


def talk(img, t):
    for at, who, text, long in TALK:
        if not at <= t < at + long: continue
        a = ramp(t, at, at + 0.08) * (1 - ramp(t, at + long - 0.2, at + long))
        if who == 62:
            shown = text[:int((t - at) * 45) + 1]; f = font(52); im = Image.new('L', (int(f.getlength(text)) + 8, 66)); ImageDraw.Draw(im).text((4, 50), shown, font=f, fill=255, anchor='ls')
            img = stamp(img, np.asarray(im), (150, 255, 160), 84, 60, a)
        else:
            m = pixel_words(text); y = np.arange(m.shape[0] + 40); k = (y / 26 + t * 3)[:, None] + np.array([0, 2.1, 4.0]); copper = 175 + 80 * np.sin(k); copper[:, 2] = np.maximum(copper[:, 2], 200)
            img = stamp(img, m, copper, W - 84 - m.shape[1], 172 + 5 * math.sin(t * 9), a)
    return img


@lru_cache(None)
def lines():
    out = []
    for words in theme()['lines']:
        f = font(66, 'C:/Windows/Fonts/ariblk.ttf', None); gap = 20; widths = [f.getlength(w['text']) for w in words]; total = sum(widths) + gap * (len(words) - 1); s = min(1.0, 1700 / total)
        x, spots = (W - total * s) / 2, []
        for w, n in zip(words, widths): spots.append((w['at'], w['text'], x, n * s)); x += (n + gap) * s
        out.append((spots, max(24, int(66 * s))))
    return out


def sing(img, t):
    """The words, and a marigold that hops from one to the next."""
    now = [i for i, (s, _) in enumerate(lines()) if t >= s[0][0] - 0.28]
    if not now: return img
    spots, size = lines()[now[-1]]; until = lines()[now[-1] + 1][0][0][0] - 0.28 if now[-1] + 1 < len(lines()) else 78.1
    until = min(until, spots[-1][0] + 1.5)
    if t >= until: return img
    fade = np.linspace(0, 1, 230)[:, None, None] ** 1.3; img[H - 230:] = (img[H - 230:] * (1 - 0.72 * fade)).astype(np.uint8)
    base = H - 118; a = 1 - ramp(t, until - 0.12, until)
    for at, text, x, n in spots:
        k = hit(t, at, 7); m = words_mask(text, size); c = np.array((235, 235, 235)) * (1 - k) + np.array((40, 225, 255)) * k if t >= at else np.array((196, 196, 196)); up = 16 * math.sin(math.pi * ramp(t, at, at + 0.22))
        img = stamp(img, m, tuple(c), x - 12, base - m.shape[0] / 2 - up, a * (1 if t >= at else 0.88), 13)
    i = max([j for j, s in enumerate(spots) if t >= s[0]], default=-1); p = spots[max(i, 0)]; q = spots[min(i + 1, len(spots) - 1)]
    start = p[0] if i >= 0 else spots[0][0] - 0.28; k = ramp(t, start, q[0]) if q[0] > start else 1.0; x0, x1 = (p[2] + p[3] / 2 if i >= 0 else spots[0][2] - 60), q[2] + q[3] / 2
    if i == len(spots) - 1: x0 = x1
    fx, fy = x0 + (x1 - x0) * k, base - 74 - 46 * math.sin(math.pi * k) * (i < len(spots) - 1); f = flower(); size = 52; m = cv2.getRotationMatrix2D((80, 80), t * 160, size / 160); m[:, 2] += (size - 160) / 2
    f = cv2.warpAffine(f, m, (size, size)); X, Y = int(fx - size / 2), int(fy - size / 2)
    if 0 <= X < W - size and 0 <= Y < H - size: z = f[..., 3:] * a; img[Y:Y + size, X:X + size] = np.clip(img[Y:Y + size, X:X + size] * (1 - z) + f[..., :3] * z, 0, 255).astype(np.uint8)
    return img


@lru_cache(None)
def corner():
    c, a = logo(); n = (165, 75); a = cv2.resize(a, n, interpolation=cv2.INTER_AREA); wide = cv2.copyMakeBorder(a, 14, 14, 14, 14, cv2.BORDER_CONSTANT)
    return cv2.resize(c, n, interpolation=cv2.INTER_AREA), a[..., None] / 255.0, cv2.GaussianBlur(cv2.dilate(wide, np.ones((13, 13), np.uint8)), (0, 0), 3)[..., None] / 255.0


def frame(t):
    img = np.ascontiguousarray(scene(t)).copy()
    small = cv2.subtract(cv2.resize(img, (W // 6, H // 6), interpolation=cv2.INTER_AREA), (105, 105, 105, 0)); img = cv2.addWeighted(img, 1, cv2.resize(cv2.GaussianBlur(small, (0, 0), 7), (W, H), interpolation=cv2.INTER_LINEAR), 0.75, 0)
    img = sing(talk(img, t), t)
    a = ramp(t, 0.0, 0.5) * (1 - ramp(t, 83.4, 83.9)); c, m, dark = corner(); y, x = 58, W - 84 - 165
    img[y - 14:y + 89, x - 14:x + 179] = (img[y - 14:y + 89, x - 14:x + 179] * (1 - dark * a * 0.8)).astype(np.uint8); img[y:y + 75, x:x + 165] = (img[y:y + 75, x:x + 165] * (1 - m * a) + c * m * a).astype(np.uint8)
    return img


# ---------------------------------------------------------------- making the file
def prepare():
    (WORK / 'src').mkdir(parents=True, exist_ok=True)
    if len(list((WORK / 'src').glob('*.jpg'))) < 5560: subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(VIDEO), '-q:v', '2', str(WORK / 'src/%05d.jpg')], check=True, stdin=subprocess.DEVNULL)
    if not (WORK / 'theme.wav').exists(): subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(APP / 'theme.m4a'), '-ac', '1', '-ar', '48000', str(WORK / 'theme.wav')], check=True, stdin=subprocess.DEVNULL)


def part(job):
    """One worker draws one stretch and packs it without loss."""
    global WORK
    n, first, stop, fps, work = job; WORK = Path(work); cv2.setNumThreads(1); out = WORK / f'part{n:03d}.mkv'
    p = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'bgr24', '-s', f'{W}x{H}', '-r', str(fps), '-i', '-', '-c:v', 'libx264', '-preset', 'ultrafast', '-qp', '8', '-threads', '1', '-pix_fmt', 'yuv420p', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-vf', 'scale=out_color_matrix=bt709', str(out)], stdin=subprocess.PIPE)
    for i in range(first, stop): p.stdin.write(frame(i / fps - PRE).tobytes())
    p.stdin.close(); return p.wait(), str(out)


def main():
    global WORK
    a = argparse.ArgumentParser(); a.add_argument('--work', required=True); a.add_argument('--still', nargs='*', type=float); a.add_argument('--fps', type=int, default=60); a.add_argument('--out'); a.add_argument('--jobs', type=int, default=18); o = a.parse_args()
    if o.still == [] or not (o.still or o.out): a.error('say what to make: --out <film>, or --still with one or more seconds')
    WORK = Path(o.work).resolve(); prepare()
    if o.still:
        import time
        for t in o.still:
            s = time.time(); img = frame(t); cv2.imencode('.jpg', img, [cv2.IMWRITE_JPEG_QUALITY, 92])[1].tofile(WORK / f'still_{t:06.2f}.jpg'); print(f'{t:.2f} {1000 * (time.time() - s):.0f} ms')
        return
    from multiprocessing import Pool
    total = round((PRE + SONG + TAIL) * o.fps); size = 60; jobs = [(n, i, min(total, i + size), o.fps, str(WORK)) for n, i in enumerate(range(0, total, size))]
    with Pool(o.jobs) as pool:
        done = pool.map(part, jobs, chunksize=1)
    if any(code for code, _ in done): sys.exit('A part failed')
    (WORK / 'parts.txt').write_text(''.join("file '" + Path(p).as_posix().replace("'", "'\\''") + "'\n" for _, p in done), encoding='utf-8')
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'concat', '-safe', '0', '-i', str(WORK / 'parts.txt'), '-c', 'copy', o.out], check=True, stdin=subprocess.DEVNULL); print(total, 'frames')


if __name__ == '__main__': main()
