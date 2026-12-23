"""Makes the pictures the Roku app needs, and the beats. The lines of code it shows are cut from its own source.
  python roku-visualizer/render/parts.py --work <folder> --url <address of the film> [--test]"""
import argparse, json, re
from pathlib import Path
import cv2, numpy as np
from PIL import Image, ImageDraw
import show as s

APP = s.ROOT / 'roku-visualizer/app'; IMG = APP / 'images'
a = argparse.ArgumentParser(); a.add_argument('--work', required=True); a.add_argument('--url', required=True); a.add_argument('--test', action='store_true'); o = a.parse_args()
s.WORK = Path(o.work); s.prepare(); IMG.mkdir(exist_ok=True); (APP / 'data').mkdir(exist_ok=True)

# Light made of code: bright at the front edge, gone at the back.
def beam(w, h, name, sideways):
    mask = s.page(1)[:h, :w].astype(float) / 255; k = np.sin(np.linspace(0, np.pi, w if sideways else h)) ** 1.5
    k = np.tile(k, (h, 1)) if sideways else np.tile(k[:, None], (1, w)); out = np.zeros((h, w, 4), np.uint8)
    out[..., 0], out[..., 1], out[..., 2] = 255, 236, 150; out[..., 3] = np.clip(k * (0.30 + 0.70 * mask) * 235, 0, 255); Image.fromarray(out).resize((w * 2 // 3, h * 2 // 3), Image.LANCZOS).save(IMG / name, optimize=True)
beam(360, 1080, 'beam_tall.png', True); beam(1920, 300, 'beam_wide.png', False)

f = s.flower().copy(); f[..., :3] = f[..., 2::-1]; f[..., 3] *= 255; Image.fromarray(np.clip(f, 0, 255).astype(np.uint8)).save(IMG / 'marigold.png', optimize=True)
p = Image.new('RGBA', (1152, 162), (0, 0, 0, 0)); ImageDraw.Draw(p).rounded_rectangle((0, 0, 1151, 161), 24, fill=(8, 10, 14, 214)); p.save(IMG / 'panel.png', optimize=True)
c, m = s.logo(); Image.fromarray(np.dstack([c[..., ::-1], m])).resize((528, 240), Image.LANCZOS).save(IMG / 'logo.png', optimize=True)

lines = {}
source = (APP / 'components/Show.brs').read_text(encoding='utf-8')
for call, key in re.findall(r'^    (if key = "(\w+)" then \w+\(.*\))$', source, re.M):
    font = s.font(34); im = Image.new('RGBA', (1080, 42), (0, 0, 0, 0)); d = ImageDraw.Draw(im); x = 0
    for piece in re.findall(r'"[^"]*"|\w+|\s+|.', call):
        color = (255, 215, 90) if piece[0] == '"' else (255, 140, 230) if piece in ('if', 'then') else (110, 200, 255) if piece.isdigit() else (235, 235, 235)
        d.text((x, 32), piece, font=font, fill=color, anchor='ls'); x += font.getlength(piece)
    name = f'line_{key.lower()}.png'; im.save(IMG / name, optimize=True); lines[key.lower()] = f'pkg:/images/{name}'
(APP / 'data/lines.json').write_text(json.dumps(lines, indent=1))
(APP / 'data/show.json').write_text(json.dumps({'url': o.url, 'pre': s.PRE, 'beats': s.theme()['beats'], 'test': o.test}))

# Icon and splash: a real picture from the show.
base = s.scene(3.3); big = cv2.cvtColor(s.logo3d(cv2.convertScaleAbs(base, alpha=0.75), 0.08, -0.35, 0.03, 1.25, y=700, coding=False), cv2.COLOR_BGR2RGB)
for name, w, h in (('icon_fhd.png', 540, 405), ('icon_hd.png', 290, 218)):
    cut = big[:, 240:1680]; Image.fromarray(cut).resize((w, h), Image.LANCZOS).save(IMG / name, optimize=True)
black = np.zeros((1080, 1920, 3), np.uint8)
for name, w, h in (('splash_fhd.jpg', 1920, 1080), ('splash_hd.jpg', 1280, 720)): Image.fromarray(black).resize((w, h)).save(IMG / name, quality=90)
print(len(lines), 'lines of code;', sum(x.stat().st_size for x in IMG.iterdir()) // 1024, 'KB of pictures')
