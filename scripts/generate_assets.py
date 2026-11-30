"""Generate Channel 62 Roku artwork, test-card UI background, and station-ID video."""

from pathlib import Path
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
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


def make_gradient(width: int, height: int, top_rgb: tuple[int, int, int], mid_rgb: tuple[int, int, int], bot_rgb: tuple[int, int, int]) -> Image.Image:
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


def draw_brackets(draw: ImageDraw.ImageDraw, x0: int, y0: int, x1: int, y1: int, arm: int, color: tuple[int, int, int], width: int) -> None:
    # Top-left
    draw.line([(x0, y0 + arm), (x0, y0), (x0 + arm, y0)], fill=color, width=width)
    # Top-right
    draw.line([(x1 - arm, y0), (x1, y0), (x1, y0 + arm)], fill=color, width=width)
    # Bottom-left
    draw.line([(x0, y1 - arm), (x0, y1), (x0 + arm, y1)], fill=color, width=width)
    # Bottom-right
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

    # Smooth darkening veil toward bottom rails so text & cards pop without a hard seam
    for y in range(420, height):
        alpha = round(84 * ((y - 420) / (height - 420)))
        odraw.line([(0, y), (width, y)], fill=(22, 22, 34, alpha))

    # Broadcast alignment grid across entire screen
    grid_step = 72
    for x in range(0, width, grid_step):
        odraw.line([(x, 0), (x, height)], fill=(235, 235, 235, 26), width=1)
    for y in range(0, height, grid_step):
        odraw.line([(0, y), (width, y)], fill=(235, 235, 235, 26), width=1)

    # Full center test-card reticle + crosshairs
    cx, cy = width // 2, height // 2
    r = 414
    odraw.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(235, 235, 235, 48), width=2)
    odraw.line([(cx - 48, cy), (cx + 48, cy)], fill=(235, 235, 235, 56), width=2)
    odraw.line([(cx, cy - 48), (cx, cy + 48)], fill=(235, 235, 235, 56), width=2)

    # Side scale ticks
    for y in range(60, height - 60, 18):
        tick_len = 20 if y % 90 == 0 else 10
        odraw.line([(18, y), (18 + tick_len, y)], fill=(235, 235, 235, 110), width=2)
        odraw.line([(width - 18 - tick_len, y), (width - 18, y)], fill=(235, 235, 235, 110), width=2)

    # Corner framing brackets inside safe zone
    draw_brackets(odraw, 60, 30, width - 60, height - 39, 48, (235, 235, 235, 140), 3)

    merged = Image.alpha_composite(base, overlay).convert("RGB")
    draw = ImageDraw.Draw(merged)

    # Top and bottom broadcast calibration bars
    draw_smpte_strip(draw, width, 0, 15)
    draw_smpte_strip(draw, width, height - 27, 12)
    draw_gray_strip(draw, width, height - 15, 15)

    # Corner calibration targets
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

    # Category pill
    draw.rectangle([38, 36, 236, 76], fill=accent, outline=DARK_BASE, width=2)
    draw_centered_text(draw, badge, 137, 56, load_font(19, bold=True), DARK_BASE)

    # Title with cyan/dark bevel shadow matching the 62 logo style
    title_font = load_font(46, bold=True)
    draw.text((40, 122), title, font=title_font, fill=TEST_CYAN)
    draw.text((36, 118), title, font=title_font, fill=TEST_YELLOW)

    draw.text((38, 190), subtitle, font=load_font(23, bold=True), fill=TEXT_LIGHT)
    draw.text((38, 286), "CHANNEL 62  •  BROADCAST TEST CARD", font=load_font(17, bold=True), fill=TEXT_SOFT)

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
    if not SOURCE_TESTCARD.exists():
        raise FileNotFoundError(f"Missing source artwork: {SOURCE_TESTCARD}")

    IMAGES_DIR.mkdir(parents=True, exist_ok=True)
    MEDIA_DIR.mkdir(parents=True, exist_ok=True)

    testcard = Image.open(SOURCE_TESTCARD).convert("RGB")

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

    build_station_id_video(MEDIA_DIR / "channel62_id.mp4")
    print("Generated rebranded Channel 62 test-card UI background, posters, icons, and clip.")


if __name__ == "__main__":
    main()
