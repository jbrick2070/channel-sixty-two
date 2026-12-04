"""Generate Channel 62 1/2 Roku artwork, test-card UI background, and station-ID video."""

from __future__ import annotations

import math
from pathlib import Path
import subprocess
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SOURCE_BASE = ROOT / "assets" / "source" / "channel62-half-base.jpg"
SOURCE_TESTCARD = ROOT / "assets" / "source" / "channel62-testcard.jpg"
IMAGES_DIR = ROOT / "src" / "images"
MEDIA_DIR = ROOT / "src" / "media"

# Broadcast-safe test-card palette (#161616 min dark, #EBEBEB max light per Roku cert 6.4)
DARK_BASE = (22, 22, 30)
VIOLET_TOP = (76, 22, 132)
MAGENTA_MID = (122, 22, 84)
CRIMSON_BOT = (138, 22, 48)
TEST_YELLOW = (235, 224, 30)
TEST_CYAN = (24, 168, 228)
TEXT_LIGHT = (235, 235, 235)
TEXT_SOFT = (212, 204, 228)
LIVE_RED = (218, 48, 48)
ART_VIOLET = (168, 46, 214)

SMPTE_BARS = [
    (232, 232, 232),
    (232, 222, 32),
    (36, 220, 228),
    (44, 214, 52),
    (216, 46, 218),
    (218, 42, 42),
    (38, 64, 220),
]

GRAY_RAMP = [
    (24, 24, 24),
    (48, 48, 48),
    (74, 74, 74),
    (102, 102, 102),
    (132, 132, 132),
    (162, 162, 162),
    (194, 194, 194),
    (228, 228, 228),
]

# Supersampled vector icon constants (100x100 optical grid -> 1024x1024 canvas)
ICON_SCALE = 10.24
ICON_CANVAS = 1024
ICON_WHITE = (235, 235, 235, 255)
ICON_STROKE = 6.4


def load_font(size: int, bold: bool = False) -> ImageFont.ImageFont:
    candidates = (
        ["C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arialbd.ttf"]
        if bold
        else ["C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"]
    )
    for path in candidates:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


# ---------------------------------------------------------------------------
# Supersampled Apple SF Symbols-style minimalist vector icon primitives
# ---------------------------------------------------------------------------

def _pt(x: float, y: float) -> tuple[float, float]:
    return (x * ICON_SCALE, y * ICON_SCALE)


def _draw_disk(draw: ImageDraw.ImageDraw, x: float, y: float, r: float, fill=ICON_WHITE) -> None:
    cx, cy, rr = x * ICON_SCALE, y * ICON_SCALE, r * ICON_SCALE
    draw.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=fill)


def _draw_stroke_segment(
    draw: ImageDraw.ImageDraw,
    p0: tuple[float, float],
    p1: tuple[float, float],
    width: float,
    fill=ICON_WHITE,
) -> None:
    x0, y0 = p0[0] * ICON_SCALE, p0[1] * ICON_SCALE
    x1, y1 = p1[0] * ICON_SCALE, p1[1] * ICON_SCALE
    r = (width * ICON_SCALE) / 2.0
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy)
    if length < 1e-3:
        draw.ellipse([x0 - r, y0 - r, x0 + r, y0 + r], fill=fill)
        return
    nx, ny = -dy / length * r, dx / length * r
    poly = [
        (x0 + nx, y0 + ny),
        (x1 + nx, y1 + ny),
        (x1 - nx, y1 - ny),
        (x0 - nx, y0 - ny),
    ]
    draw.polygon(poly, fill=fill)
    draw.ellipse([x0 - r, y0 - r, x0 + r, y0 + r], fill=fill)
    draw.ellipse([x1 - r, y1 - r, x1 + r, y1 + r], fill=fill)


def _draw_polyline(
    draw: ImageDraw.ImageDraw,
    pts: list[tuple[float, float]],
    width: float,
    closed: bool = False,
    fill=ICON_WHITE,
) -> None:
    if len(pts) < 2:
        return
    for i in range(len(pts) - 1):
        _draw_stroke_segment(draw, pts[i], pts[i + 1], width, fill=fill)
    if closed:
        _draw_stroke_segment(draw, pts[-1], pts[0], width, fill=fill)


def _sample_cubic(
    p0: tuple[float, float],
    p1: tuple[float, float],
    p2: tuple[float, float],
    p3: tuple[float, float],
    steps: int = 48,
) -> list[tuple[float, float]]:
    out = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
        y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
        out.append((x, y))
    return out


def _sample_arc(
    cx: float,
    cy: float,
    r: float,
    start_deg: float,
    end_deg: float,
    steps: int = 72,
) -> list[tuple[float, float]]:
    out = []
    for i in range(steps + 1):
        deg = start_deg + (end_deg - start_deg) * (i / steps)
        rad = math.radians(deg)
        out.append((cx + r * math.cos(rad), cy + r * math.sin(rad)))
    return out


def _draw_circle_stroke(
    draw: ImageDraw.ImageDraw, cx: float, cy: float, r: float, width: float, fill=ICON_WHITE
) -> None:
    _draw_polyline(draw, _sample_arc(cx, cy, r, 0, 360, steps=96), width, closed=True, fill=fill)


def _draw_rounded_rect_stroke(
    draw: ImageDraw.ImageDraw,
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    r: float,
    width: float,
    fill=ICON_WHITE,
) -> None:
    pts: list[tuple[float, float]] = []
    pts.extend(_sample_arc(x1 - r, y0 + r, r, -90, 0, 16))
    pts.extend(_sample_arc(x1 - r, y1 - r, r, 0, 90, 16))
    pts.extend(_sample_arc(x0 + r, y1 - r, r, 90, 180, 16))
    pts.extend(_sample_arc(x0 + r, y0 + r, r, 180, 270, 16))
    _draw_polyline(draw, pts, width, closed=True, fill=fill)


def _draw_tilted_ellipse_fill(
    img: Image.Image, cx: float, cy: float, rx: float, ry: float, angle_deg: float, fill=ICON_WHITE
) -> None:
    pts = []
    rad_a = math.radians(angle_deg)
    ca, sa = math.cos(rad_a), math.sin(rad_a)
    for i in range(64):
        th = 2.0 * math.pi * i / 64.0
        lx = rx * math.cos(th)
        ly = ry * math.sin(th)
        gx = (cx + lx * ca - ly * sa) * ICON_SCALE
        gy = (cy + lx * sa + ly * ca) * ICON_SCALE
        pts.append((gx, gy))
    ImageDraw.Draw(img).polygon(pts, fill=fill)


def icon_radio() -> Image.Image:
    im = Image.new("RGBA", (ICON_CANVAS, ICON_CANVAS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    _draw_rounded_rect_stroke(d, 13, 38, 87, 82, 10, ICON_STROKE)
    _draw_stroke_segment(d, (25, 38), (73, 17), ICON_STROKE * 0.92)
    _draw_disk(d, 74, 16.6, 3.8)
    for yy in (51, 60, 69):
        _draw_stroke_segment(d, (25, yy), (43, yy), ICON_STROKE * 0.80)
    _draw_circle_stroke(d, 67, 60, 11.2, ICON_STROKE * 0.88)
    _draw_disk(d, 67, 60, 3.2)
    return im


def icon_movie() -> Image.Image:
    im = Image.new("RGBA", (ICON_CANVAS, ICON_CANVAS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    _draw_rounded_rect_stroke(d, 15, 22, 85, 82, 10, ICON_STROKE)
    _draw_stroke_segment(d, (15, 42), (85, 42), ICON_STROKE)
    _draw_stroke_segment(d, (28, 42), (36, 22), ICON_STROKE * 0.88)
    _draw_stroke_segment(d, (46, 42), (54, 22), ICON_STROKE * 0.88)
    _draw_stroke_segment(d, (64, 42), (72, 22), ICON_STROKE * 0.88)
    tri = [(44.5, 53.5), (44.5, 70.5), (59.5, 62.0)]
    d.polygon([_pt(*p) for p in tri], fill=ICON_WHITE)
    _draw_polyline(d, tri, 3.2, closed=True)
    return im


def icon_art() -> Image.Image:
    im = Image.new("RGBA", (ICON_CANVAS, ICON_CANVAS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pts: list[tuple[float, float]] = []
    pts.extend(_sample_arc(50, 50, 34, 82, 366, steps=110))
    p_start = pts[-1]
    p_mid = (63.5, 62.5)
    p_end = pts[0]
    pts.extend(_sample_cubic(p_start, (83.0, 62.0), (70.0, 56.0), p_mid, steps=28))
    pts.extend(_sample_cubic(p_mid, (56.5, 69.5), (67.5, 81.5), p_end, steps=28))
    _draw_polyline(d, pts, ICON_STROKE, closed=True)
    for cx, cy in [(31, 56), (34, 37), (51, 29), (68, 37)]:
        _draw_disk(d, cx, cy, 4.9)
    return im


def icon_documentary() -> Image.Image:
    im = Image.new("RGBA", (ICON_CANVAS, ICON_CANVAS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    _draw_circle_stroke(d, 28.5, 29.5, 10.0, ICON_STROKE * 0.86)
    _draw_circle_stroke(d, 53.5, 29.5, 10.0, ICON_STROKE * 0.86)
    _draw_disk(d, 28.5, 29.5, 2.4)
    _draw_disk(d, 53.5, 29.5, 2.4)
    _draw_rounded_rect_stroke(d, 15, 42, 66, 81, 9, ICON_STROKE)
    _draw_polyline(d, [(66, 54), (86, 45), (86, 78), (66, 69)], ICON_STROKE, closed=False)
    return im


def icon_music() -> Image.Image:
    im = Image.new("RGBA", (ICON_CANVAS, ICON_CANVAS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    _draw_tilted_ellipse_fill(im, 28, 74, 11.5, 8.6, -18)
    _draw_tilted_ellipse_fill(im, 67, 66, 11.5, 8.6, -18)
    _draw_stroke_segment(d, (37.2, 71.5), (37.2, 26.5), ICON_STROKE)
    _draw_stroke_segment(d, (76.2, 63.5), (76.2, 19.0), ICON_STROKE)
    beam_quad = [(37.2, 26.5), (76.2, 19.0), (76.2, 25.5), (37.2, 33.0)]
    d.polygon([_pt(*p) for p in beam_quad], fill=ICON_WHITE)
    _draw_polyline(d, beam_quad, ICON_STROKE, closed=True)
    return im


def icon_experiments() -> Image.Image:
    im = Image.new("RGBA", (ICON_CANVAS, ICON_CANVAS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    liquid_poly = [
        _pt(29.5, 59.5),
        _pt(70.5, 59.5),
        _pt(81.5, 76.5),
        _pt(77.0, 82.0),
        _pt(23.0, 82.0),
        _pt(18.5, 76.5),
    ]
    d.polygon(liquid_poly, fill=(235, 235, 235, 68))

    pts: list[tuple[float, float]] = [(41, 18), (41, 39), (19.5, 73.5)]
    pts.extend(_sample_cubic((19.5, 73.5), (16.5, 78.5), (19.5, 83.0), (25.5, 83.0), steps=16))
    pts.append((74.5, 83.0))
    pts.extend(_sample_cubic((74.5, 83.0), (80.5, 83.0), (83.5, 78.5), (80.5, 73.5), steps=16))
    pts.extend([(59, 39), (59, 18)])
    _draw_polyline(d, pts, ICON_STROKE, closed=False)
    _draw_stroke_segment(d, (34.5, 18), (65.5, 18), ICON_STROKE)
    _draw_stroke_segment(d, (29.5, 59.5), (70.5, 59.5), ICON_STROKE * 0.82)
    _draw_disk(d, 44.5, 71.0, 3.6)
    _draw_disk(d, 58.0, 68.0, 2.7)
    return im


def icon_coding() -> Image.Image:
    im = Image.new("RGBA", (ICON_CANVAS, ICON_CANVAS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    w = ICON_STROKE * 1.05
    _draw_polyline(d, [(33, 31), (14, 51), (33, 71)], w, closed=False)
    _draw_stroke_segment(d, (57.5, 22), (42.5, 80), w)
    _draw_polyline(d, [(67, 31), (86, 51), (67, 71)], w, closed=False)
    return im


def build_binge_mascot_icons(idle_path: Path, focus_path: Path) -> None:
    """Render a funny wide-eyed rabbit-ear CRT mascot (63x57 -> 42x38 at 720p) in idle yellow & focused dark."""
    # Supersampled 16x canvas of 63x57 = 1008x912
    ss = 16
    w_px, h_px = 63 * ss, 57 * ss

    def render_variant(fg_rgba: tuple[int, int, int, int]) -> Image.Image:
        im = Image.new("RGBA", (w_px, h_px), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)

        def s(x: float, y: float) -> tuple[float, float]:
            return (x * ss, y * ss)

        def thick_seg(p0: tuple[float, float], p1: tuple[float, float], width_u: float) -> None:
            x0, y0 = s(*p0)
            x1, y1 = s(*p1)
            r = (width_u * ss) / 2.0
            dx, dy = x1 - x0, y1 - y0
            ln = math.hypot(dx, dy)
            if ln < 1e-3:
                d.ellipse([x0 - r, y0 - r, x0 + r, y0 + r], fill=fg_rgba)
                return
            nx, ny = -dy / ln * r, dx / ln * r
            d.polygon([(x0 + nx, y0 + ny), (x1 + nx, y1 + ny), (x1 - nx, y1 - ny), (x0 - nx, y0 - ny)], fill=fg_rgba)
            d.ellipse([x0 - r, y0 - r, x0 + r, y0 + r], fill=fg_rgba)
            d.ellipse([x1 - r, y1 - r, x1 + r, y1 + r], fill=fg_rgba)

        # Left rabbit ear (jaunty tilt) + tip ball
        thick_seg((25.0, 16.5), (15.0, 4.8), 3.6)
        d.ellipse([11.2 * ss, 1.2 * ss, 18.8 * ss, 8.8 * ss], fill=fg_rgba)

        # Right rabbit ear (kinked/bent zig-zag!) + tip ball
        thick_seg((37.0, 16.5), (44.5, 9.2), 3.6)
        thick_seg((44.5, 9.2), (39.5, 5.6), 3.4)
        thick_seg((39.5, 5.6), (49.5, 3.6), 3.4)
        d.ellipse([46.0 * ss, 0.2 * ss, 53.2 * ss, 7.4 * ss], fill=fg_rgba)

        # Little stubby TV feet
        thick_seg((17.0, 50.0), (13.5, 54.5), 4.2)
        thick_seg((46.0, 50.0), (49.5, 54.5), 4.2)

        # Chunky CRT outer cabinet (solid silhouette)
        d.rounded_rectangle([5.5 * ss, 15.0 * ss, 57.5 * ss, 51.0 * ss], radius=9.5 * ss, fill=fg_rgba)

        # Cut out inner CRT screen bezel (transparent so underlying tab pill shows through!)
        d.rounded_rectangle([10.5 * ss, 19.5 * ss, 52.5 * ss, 46.5 * ss], radius=5.5 * ss, fill=(0, 0, 0, 0))

        # Two goofy wide-open eyes (left normal-big, right extra-huge caffeinated binge eye!)
        # Left eye ring
        d.ellipse([14.0 * ss, 22.8 * ss, 27.0 * ss, 35.8 * ss], fill=fg_rgba)
        d.ellipse([17.2 * ss, 26.0 * ss, 23.8 * ss, 32.6 * ss], fill=(0, 0, 0, 0))
        d.ellipse([19.6 * ss, 27.8 * ss, 22.8 * ss, 31.0 * ss], fill=fg_rgba)

        # Right eye ring (oversized!)
        d.ellipse([33.0 * ss, 21.2 * ss, 48.6 * ss, 36.8 * ss], fill=fg_rgba)
        d.ellipse([36.4 * ss, 24.6 * ss, 45.2 * ss, 33.4 * ss], fill=(0, 0, 0, 0))
        d.ellipse([38.6 * ss, 27.2 * ss, 42.4 * ss, 31.0 * ss], fill=fg_rgba)

        # Sideways play-button grin centered near bottom of CRT screen
        grin = [s(26.5, 36.8), s(26.5, 44.4), s(38.0, 40.6)]
        d.polygon(grin, fill=fg_rgba)

        return im.resize((63, 57), Image.Resampling.LANCZOS)

    render_variant((*TEST_YELLOW, 255)).save(idle_path, format="PNG")
    render_variant((*DARK_BASE, 255)).save(focus_path, format="PNG")


CHANNEL_ICONS = [
    icon_radio,
    icon_movie,
    icon_art,
    icon_documentary,
    icon_music,
    icon_experiments,
    icon_coding,
]


def draw_tracked_text_centered(
    canvas: Image.Image,
    text: str,
    cx: int,
    cy: int,
    font: ImageFont.ImageFont,
    tracking: int = 30,
    fill=(235, 235, 235, 248),
    shadow_alpha: int = 205,
) -> Image.Image:
    """Draw wide-tracked broadcast sans-serif title with soft ambient drop shadow."""
    width, height = canvas.size
    tmp = ImageDraw.Draw(Image.new("RGBA", (10, 10)))
    metrics = []
    max_h = 0
    for ch in text:
        bb = tmp.textbbox((0, 0), ch, font=font)
        cw = bb[2] - bb[0]
        ch_h = bb[3] - bb[1]
        metrics.append((cw, bb[0], bb[1], ch_h))
        max_h = max(max_h, ch_h)

    total_w = sum(m[0] for m in metrics) + tracking * (len(text) - 1)
    start_x = cx - total_w / 2.0

    sh_layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    tx_layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    sh_d = ImageDraw.Draw(sh_layer)
    tx_d = ImageDraw.Draw(tx_layer)

    x = start_x
    for ch, (cw, bx, by, _) in zip(text, metrics):
        y = cy - max_h / 2.0 - by
        sh_d.text((x - bx, y + 4), ch, font=font, fill=(14, 6, 26, shadow_alpha))
        tx_d.text((x - bx, y), ch, font=font, fill=fill)
        x += cw + tracking

    sh_layer = sh_layer.filter(ImageFilter.GaussianBlur(radius=9))
    out = Image.alpha_composite(canvas, sh_layer)
    return Image.alpha_composite(out, tx_layer)


def build_master_testcard(base_path: Path, out_path: Path) -> Image.Image:
    """Compose the 1920x1080 Channel 62 1/2 front card (3C: CHANNEL header + reticle-arc floating icons)."""
    canvas = cover_crop(Image.open(base_path).convert("RGBA"), 1920, 1080)
    width, height = canvas.size

    # Tracked "CHANNEL" broadcast header in upper reticle dome
    canvas = draw_tracked_text_centered(
        canvas,
        "CHANNEL",
        cx=960,
        cy=212,
        font=load_font(58, bold=True),
        tracking=30,
        fill=(235, 235, 235, 248),
    )

    # Seven minimalist icons gently hugging the lower circular broadcast reticle (inside 4:3 safe width)
    arc_angles = [-21.0, -14.0, -7.0, 0.0, 7.0, 14.0, 21.0]
    arc_r = 1320
    arc_cy = 834 - arc_r
    icon_px = 104

    shadow_layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    icon_layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))

    for deg, icon_fn in zip(arc_angles, CHANNEL_ICONS):
        rad = math.radians(deg)
        cx = round(960 + arc_r * math.sin(rad))
        cy = round(arc_cy + arc_r * math.cos(rad))
        ic = icon_fn().resize((icon_px, icon_px), Image.Resampling.LANCZOS)
        alpha = ic.split()[3]
        sh = Image.new("RGBA", (icon_px, icon_px), (14, 6, 26, 230))
        sh.putalpha(alpha)
        x0 = cx - icon_px // 2
        y0 = cy - icon_px // 2
        shadow_layer.alpha_composite(sh, (x0, y0 + 5))
        icon_layer.alpha_composite(ic, (x0, y0))

    shadow_layer = shadow_layer.filter(ImageFilter.GaussianBlur(radius=10))
    canvas = Image.alpha_composite(canvas, shadow_layer)
    canvas = Image.alpha_composite(canvas, icon_layer)

    master = canvas.convert("RGB")
    master.save(out_path, format="JPEG", quality=95)
    return master


# ---------------------------------------------------------------------------
# UI background, fallback posters, Roku icons, splash screens, & station ID
# ---------------------------------------------------------------------------

def make_gradient(
    width: int,
    height: int,
    top_rgb: tuple[int, int, int],
    mid_rgb: tuple[int, int, int],
    bot_rgb: tuple[int, int, int],
) -> Image.Image:
    grad = Image.new("RGB", (1, height))
    px = grad.load()
    mid_y = int(height * 0.55)
    for y in range(height):
        if y <= mid_y:
            t = y / max(1, mid_y)
            c = tuple(round(top_rgb[i] + (mid_rgb[i] - top_rgb[i]) * t) for i in range(3))
        else:
            t = (y - mid_y) / max(1, height - 1 - mid_y)
            c = tuple(round(mid_rgb[i] + (bot_rgb[i] - mid_rgb[i]) * t) for i in range(3))
        px[0, y] = c
    return grad.resize((width, height), Image.Resampling.BILINEAR)


def draw_smpte_strip(draw: ImageDraw.ImageDraw, width: int, y: int, height: int) -> None:
    bar_w = width / len(SMPTE_BARS)
    for idx, color in enumerate(SMPTE_BARS):
        x0 = round(idx * bar_w)
        x1 = round((idx + 1) * bar_w)
        draw.rectangle([x0, y, x1, y + height], fill=color, outline=DARK_BASE, width=1)


def draw_gray_strip(draw: ImageDraw.ImageDraw, width: int, y: int, height: int) -> None:
    cells = GRAY_RAMP + list(reversed(GRAY_RAMP))
    cell_w = width / len(cells)
    for idx, color in enumerate(cells):
        x0 = round(idx * cell_w)
        x1 = round((idx + 1) * cell_w)
        draw.rectangle([x0, y, x1, y + height], fill=color, outline=DARK_BASE, width=1)


def draw_target(draw: ImageDraw.ImageDraw, cx: int, cy: int, r: int) -> None:
    draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=TEXT_LIGHT, outline=DARK_BASE, width=2)
    draw.pieslice([cx - r, cy - r, cx + r, cy + r], 0, 90, fill=DARK_BASE)
    draw.pieslice([cx - r, cy - r, cx + r, cy + r], 180, 270, fill=DARK_BASE)


def draw_brackets(
    draw: ImageDraw.ImageDraw,
    x0: int,
    y0: int,
    x1: int,
    y1: int,
    arm: int,
    color: tuple[int, int, int],
    width: int,
) -> None:
    draw.line([(x0, y0 + arm), (x0, y0), (x0 + arm, y0)], fill=color, width=width)
    draw.line([(x1 - arm, y0), (x1, y0), (x1, y0 + arm)], fill=color, width=width)
    draw.line([(x0, y1 - arm), (x0, y1), (x0 + arm, y1)], fill=color, width=width)
    draw.line([(x1 - arm, y1), (x1, y1), (x1, y1 - arm)], fill=color, width=width)


def draw_centered_text(
    draw: ImageDraw.ImageDraw,
    text: str,
    cx: int,
    cy: int,
    font: ImageFont.ImageFont,
    fill: tuple[int, int, int],
) -> None:
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    draw.text((cx - tw / 2 - bbox[0], cy - th / 2 - bbox[1]), text, font=font, fill=fill)


def cover_crop(img: Image.Image, target_w: int, target_h: int) -> Image.Image:
    src_w, src_h = img.size
    scale = max(target_w / src_w, target_h / src_h)
    resized = img.resize((round(src_w * scale), round(src_h * scale)), Image.Resampling.LANCZOS)
    rw, rh = resized.size
    left = (rw - target_w) // 2
    top = (rh - target_h) // 2
    return resized.crop((left, top, left + target_w, top + target_h))


def build_channel_icon(testcard: Image.Image, width: int, height: int, out_path: Path) -> None:
    framed = cover_crop(testcard, width, height)
    framed.save(out_path, format="PNG")


def build_splash(testcard: Image.Image, width: int, height: int, out_path: Path) -> None:
    splash = testcard.resize((width, height), Image.Resampling.LANCZOS).convert("RGB")
    splash.save(out_path, format="JPEG", quality=92)


def build_ui_background(out_path: Path) -> None:
    width, height = 1920, 1080
    base = make_gradient(width, height, (58, 22, 108), (78, 22, 72), (38, 20, 44)).convert("RGBA")
    overlay = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    odraw = ImageDraw.Draw(overlay)

    for y in range(420, height):
        alpha = round(84 * ((y - 420) / (height - 420)))
        odraw.line([(0, y), (width, y)], fill=(22, 22, 34, alpha))

    grid_step = 72
    for x in range(0, width, grid_step):
        odraw.line([(x, 0), (x, height)], fill=(235, 235, 235, 26), width=1)
    for y in range(0, height, grid_step):
        odraw.line([(0, y), (width, y)], fill=(235, 235, 235, 26), width=1)

    cx, cy = width // 2, height // 2
    r = 414
    odraw.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(235, 235, 235, 48), width=2)
    odraw.line([(cx - 48, cy), (cx + 48, cy)], fill=(235, 235, 235, 56), width=2)
    odraw.line([(cx, cy - 48), (cx, cy + 48)], fill=(235, 235, 235, 56), width=2)

    for y in range(60, height - 60, 18):
        tick_len = 20 if y % 90 == 0 else 10
        odraw.line([(18, y), (18 + tick_len, y)], fill=(235, 235, 235, 110), width=2)
        odraw.line([(width - 18 - tick_len, y), (width - 18, y)], fill=(235, 235, 235, 110), width=2)

    draw_brackets(odraw, 60, 30, width - 60, height - 39, 48, (235, 235, 235, 140), 3)

    merged = Image.alpha_composite(base, overlay).convert("RGB")
    draw = ImageDraw.Draw(merged)

    draw_smpte_strip(draw, width, 0, 15)
    draw_smpte_strip(draw, width, height - 27, 12)
    draw_gray_strip(draw, width, height - 15, 15)

    draw_target(draw, 42, 66, 15)
    draw_target(draw, width - 42, 66, 15)
    draw_target(draw, 42, height - 66, 15)
    draw_target(draw, width - 42, height - 66, 15)

    merged.save(out_path, format="JPEG", quality=92)


def build_poster(
    badge: str,
    title: str,
    subtitle: str,
    accent: tuple[int, int, int],
    top_c: tuple[int, int, int],
    mid_c: tuple[int, int, int],
    bot_c: tuple[int, int, int],
    out_path: Path,
) -> None:
    width, height = 640, 360
    base = make_gradient(width, height, top_c, mid_c, bot_c).convert("RGBA")
    overlay = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    odraw = ImageDraw.Draw(overlay)

    odraw.rectangle([0, 0, width, height], fill=(22, 22, 30, 48))

    for x in range(0, width, 40):
        odraw.line([(x, 0), (x, height)], fill=(235, 235, 235, 34), width=1)
    for y in range(0, height, 40):
        odraw.line([(0, y), (width, y)], fill=(235, 235, 235, 34), width=1)

    odraw.ellipse([180, 40, 460, 320], outline=(235, 235, 235, 86), width=2)
    draw_brackets(odraw, 24, 24, width - 24, height - 28, 22, (235, 235, 235, 170), 2)

    img = Image.alpha_composite(base, overlay).convert("RGB")
    draw = ImageDraw.Draw(img)

    draw_smpte_strip(draw, width, 0, 10)
    draw_gray_strip(draw, width, height - 12, 12)
    draw_target(draw, width - 48, 56, 16)
    draw_target(draw, width - 48, height - 56, 16)

    draw.rectangle([38, 36, 236, 76], fill=accent, outline=DARK_BASE, width=2)
    draw_centered_text(draw, badge, 137, 56, load_font(19, bold=True), DARK_BASE)

    title_font = load_font(46, bold=True)
    draw.text((40, 122), title, font=title_font, fill=TEST_CYAN)
    draw.text((36, 118), title, font=title_font, fill=TEST_YELLOW)

    draw.text((38, 190), subtitle, font=load_font(23, bold=True), fill=TEXT_LIGHT)
    draw.text((38, 286), "CHANNEL 62 1/2  •  BROADCAST TEST CARD", font=load_font(17, bold=True), fill=TEXT_SOFT)

    img.save(out_path, format="JPEG", quality=92)


def build_station_id_video(out_path: Path) -> None:
    cmd = [
        "ffmpeg",
        "-y",
        "-loop",
        "1",
        "-t",
        "8",
        "-i",
        str(SOURCE_TESTCARD),
        "-f",
        "lavfi",
        "-i",
        "sine=frequency=440:sample_rate=48000:duration=8",
        "-vf",
        "scale=1280:720,format=yuv420p,fade=t=in:st=0:d=0.4,fade=t=out:st=7.2:d=0.8",
        "-af",
        "volume=0.06,afade=t=in:st=0:d=0.4,afade=t=out:st=7.2:d=0.8",
        "-c:v",
        "libx264",
        "-profile:v",
        "high",
        "-level",
        "4.0",
        "-r",
        "30",
        "-c:a",
        "aac",
        "-b:a",
        "128k",
        "-shortest",
        "-movflags",
        "+faststart",
        str(out_path),
    ]
    subprocess.run(cmd, check=True)


def main() -> None:
    if not SOURCE_BASE.exists():
        raise FileNotFoundError(f"Missing source base artwork: {SOURCE_BASE}")

    IMAGES_DIR.mkdir(parents=True, exist_ok=True)
    MEDIA_DIR.mkdir(parents=True, exist_ok=True)

    testcard = build_master_testcard(SOURCE_BASE, SOURCE_TESTCARD)

    build_channel_icon(testcard, 540, 405, IMAGES_DIR / "icon_focus_fhd.png")
    build_channel_icon(testcard, 290, 218, IMAGES_DIR / "icon_focus_hd.png")
    build_splash(testcard, 1920, 1080, IMAGES_DIR / "splash_fhd.jpg")
    build_splash(testcard, 1280, 720, IMAGES_DIR / "splash_hd.jpg")
    build_ui_background(IMAGES_DIR / "ui_bg_fhd.jpg")

    testcard.resize((640, 360), Image.Resampling.LANCZOS).save(
        IMAGES_DIR / "poster_id.jpg", format="JPEG", quality=92
    )
    build_poster(
        "ON AIR / LIVE",
        "Studio Stream",
        "Live HLS Broadcast Slot",
        LIVE_RED,
        (98, 22, 118),
        (146, 22, 58),
        (158, 22, 34),
        IMAGES_DIR / "poster_live.jpg",
    )
    build_poster(
        "OLD-TIME RADIO",
        "Midnight Theater",
        "Public-Domain Radio Classics",
        TEST_YELLOW,
        VIOLET_TOP,
        MAGENTA_MID,
        CRIMSON_BOT,
        IMAGES_DIR / "poster_otr.jpg",
    )
    build_poster(
        "VIDEO ART",
        "Signal Drift #01",
        "Generative CRT & Glitch Loops",
        TEST_CYAN,
        (42, 26, 146),
        (106, 22, 126),
        (124, 22, 68),
        IMAGES_DIR / "poster_art.jpg",
    )
    build_poster(
        "APP DEMOS",
        "Builder Showcase",
        "Walkthroughs & Live Tools",
        ART_VIOLET,
        (26, 48, 138),
        (78, 24, 124),
        (122, 22, 74),
        IMAGES_DIR / "poster_demos.jpg",
    )
    build_poster(
        "WATCH EVERYTHING",
        "Non-Stop TV",
        "Full Channel 62 1/2 Marathon",
        TEST_YELLOW,
        VIOLET_TOP,
        MAGENTA_MID,
        CRIMSON_BOT,
        IMAGES_DIR / "poster_marathon.jpg",
    )
    build_binge_mascot_icons(
        IMAGES_DIR / "icon_binge_idle.png",
        IMAGES_DIR / "icon_binge_focus.png",
    )

    build_station_id_video(MEDIA_DIR / "channel62_id.mp4")
    print("Generated rebranded Channel 62 1/2 test-card master, UI background, posters, icons, and clip.")


if __name__ == "__main__":
    main()
