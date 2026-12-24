"""Backend media, nested feed, Bunny Stream, GitHub Pages, and Roku operations for Channel 62 1/2 Studio."""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Callable

ROOT_DIR = Path(__file__).resolve().parent.parent.parent
# Tests set CH62_DOCS_DIR so they never touch the real docs/ folder.
DOCS_DIR = Path(os.environ.get("CH62_DOCS_DIR") or ROOT_DIR / "docs")
# The one feed to edit. scripts/sync-feed.mjs writes feed.json (for Roku 1.3.2 and older) from it.
DOCS_FEED_PATH = DOCS_DIR / "feed-v2.json"
DOCS_MEDIA_DIR = DOCS_DIR / "media"
DEFAULT_TESTCARD = ROOT_DIR / "assets" / "source" / "channel62-testcard.jpg"
ENV_PATH = ROOT_DIR / ".env"
PAGES_BASE = "https://jbrick2070.github.io/channel-sixty-two"
BUNNY_CLI = Path(r"C:\Users\jeffr\.gemini\config\plugins\bunny-stream\skills\bunny-stream\bunny.js")
BUNNY_LIBRARY_ID = 825880
BUNNY_CDN_HOST = "vz-7a3163dd-09e.b-cdn.net"
CAPTION_LANGUAGES: dict[str, dict] = json.loads(
    (ROOT_DIR / "scripts" / "lib" / "caption-languages.json").read_text(encoding="utf-8")
)
GITHUB_SOFT_FILE_MB = 48.0
GITHUB_HARD_FILE_MB = 95.0

LogFn = Callable[[str], None]
_feed_text_seen = ""


def slugify(value: str) -> str:
    cleaned = re.sub(r"[^a-z0-9]+", "-", value.lower()).strip("-")
    # A title with no Latin letters still needs an ID of its own, or it would replace another film.
    return cleaned[:48] or f"item-{int(time.time() * 1000)}"


def format_duration(seconds: float) -> str:
    total = max(0, round(seconds))
    hours, rem = divmod(total, 3600)
    mins, secs = divmod(rem, 60)
    if hours > 0:
        return f"{hours}:{mins:02d}:{secs:02d}"
    return f"{mins}:{secs:02d}"


def normalize_feed_structure(feed: dict) -> dict:
    """Ensure `feed` uses the nested `sections -> rows -> items` structure."""
    if "sections" in feed and isinstance(feed["sections"], list) and feed["sections"]:
        return feed
    legacy_rows = feed.pop("rows", [])
    feed["sections"] = [
        {"id": "featured", "title": "Featured & Live", "rows": legacy_rows},
    ]
    return feed


def load_feed() -> dict:
    global _feed_text_seen
    _feed_text_seen = DOCS_FEED_PATH.read_text(encoding="utf-8")
    return normalize_feed_structure(json.loads(_feed_text_seen))


def feed_changed_on_disk() -> bool:
    """True if add-video, git or an editor changed the feed since Studio last read or saved it."""
    return DOCS_FEED_PATH.read_text(encoding="utf-8") != _feed_text_seen


def save_feed(feed: dict) -> None:
    global _feed_text_seen
    text = f"{json.dumps(feed, indent=2, ensure_ascii=False)}\n"
    tmp = DOCS_FEED_PATH.with_name(f"{DOCS_FEED_PATH.name}.tmp")
    with open(tmp, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    os.replace(tmp, DOCS_FEED_PATH)
    _feed_text_seen = text
    sync_legacy_feed()


def _run_node(args: list[str]) -> str:
    result = subprocess.run(
        [shutil.which("node") or "node", *args],
        cwd=str(ROOT_DIR),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        creationflags=_no_window_flag(),
    )
    if result.returncode != 0:
        raise RuntimeError((result.stderr or result.stdout).strip())
    return result.stdout.strip()


def sync_legacy_feed() -> None:
    _run_node(["scripts/sync-feed.mjs"])


def guess_caption_language(srt_path: Path) -> str:
    """Read the language from names like en.srt, film.es.srt or film_es-mx.srt."""
    tail = re.split(r"[._ ]", srt_path.stem.lower())[-1]
    return tail if tail in CAPTION_LANGUAGES else ""


def add_captions(item_id: str, captions: dict[str, Path]) -> str:
    """Add .srt files to a video already in the feed. add-video holds the one set of caption rules."""
    args = ["scripts/add-video.mjs", "--id", item_id]
    for code, srt_path in captions.items():
        args += ["--captions", f"{code}={srt_path}"]
    return _run_node(args)


def list_sections(feed: dict) -> list[dict]:
    return feed.get("sections", [])


def get_section(feed: dict, section_id: str) -> dict | None:
    return next((s for s in list_sections(feed) if s.get("id") == section_id), None)


def get_row(feed: dict, section_id: str, row_id: str) -> dict | None:
    sec = get_section(feed, section_id)
    if not sec:
        return None
    return next((r for r in sec.get("rows", []) if r.get("id") == row_id), None)


def ensure_row(feed: dict, section_id: str, row_id: str, row_title: str) -> dict:
    sec = get_section(feed, section_id)
    if sec is None:
        sec = {"id": section_id, "title": section_id.title(), "rows": []}
        feed.setdefault("sections", []).append(sec)
    row = next((r for r in sec.setdefault("rows", []) if r.get("id") == row_id), None)
    if row is None:
        row = {"id": row_id, "title": row_title, "items": []}
        sec["rows"].append(row)
    return row


def get_docs_media_stats() -> tuple[int, float]:
    if not DOCS_MEDIA_DIR.exists():
        return 0, 0.0
    files = [p for p in DOCS_MEDIA_DIR.iterdir() if p.is_file()]
    total_bytes = sum(p.stat().st_size for p in files)
    return len(files), total_bytes / (1024 * 1024)


def load_roku_host() -> str:
    if ENV_PATH.exists():
        for raw_line in ENV_PATH.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if line.startswith("ROKU_HOST="):
                return line.split("=", 1)[1].strip().strip('"').strip("'")
    return os.environ.get("ROKU_HOST", "192.168.26.140").strip()


def _no_window_flag() -> int:
    return getattr(subprocess, "CREATE_NO_WINDOW", 0)


def probe_duration_seconds(media_path: Path) -> float:
    out = subprocess.check_output(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "format=duration",
            "-of",
            "default=noprint_wrappers=1:nokey=1",
            str(media_path),
        ],
        text=True,
        creationflags=_no_window_flag(),
    ).strip()
    return float(out or 0.0)


def run_logged_command(cmd: list[str], cwd: Path, log: LogFn) -> int:
    proc = subprocess.Popen(
        cmd,
        cwd=str(cwd),
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
        creationflags=_no_window_flag(),
    )
    assert proc.stdout is not None
    for line in proc.stdout:
        stripped = line.rstrip()
        if stripped:
            log(stripped)
    return proc.wait()


def extract_thumbnail(video_path: Path, out_jpg: Path, at_seconds: float = 8.0) -> None:
    dur = probe_duration_seconds(video_path)
    seek = min(at_seconds, max(0.5, dur * 0.2)) if dur > 1.0 else 0.0
    cmd = [
        "ffmpeg",
        "-y",
        "-ss",
        f"{seek:.2f}",
        "-i",
        str(video_path),
        "-frames:v",
        "1",
        "-update",
        "1",
        "-vf",
        "scale=640:360:force_original_aspect_ratio=decrease,pad=640:360:(ow-iw)/2:(oh-ih)/2:color=#16161E",
        str(out_jpg),
    ]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, creationflags=_no_window_flag())


def _save_resized_poster(src_image: Path, out_jpg: Path) -> None:
    from PIL import Image, ImageOps

    img = Image.open(src_image).convert("RGB")
    fitted = ImageOps.fit(img, (640, 360), method=Image.Resampling.LANCZOS)
    fitted.save(out_jpg, format="JPEG", quality=90)


def encode_video_to_docs(
    src_video: Path,
    slug: str,
    log: LogFn,
    custom_poster: Path | None = None,
) -> tuple[str, str, str, float]:
    DOCS_MEDIA_DIR.mkdir(parents=True, exist_ok=True)
    out_mp4 = DOCS_MEDIA_DIR / f"{slug}.mp4"
    out_jpg = DOCS_MEDIA_DIR / f"{slug}.jpg"

    log(f"Encoding video -> docs/media/{slug}.mp4 ...")
    rc = run_logged_command(
        [
            "ffmpeg",
            "-y",
            "-i",
            str(src_video),
            "-c:v",
            "libx264",
            "-profile:v",
            "high",
            "-level",
            "4.0",
            "-pix_fmt",
            "yuv420p",
            "-crf",
            "23",
            "-maxrate",
            "1350k",
            "-bufsize",
            "2700k",
            "-c:a",
            "aac",
            "-b:a",
            "128k",
            "-movflags",
            "+faststart",
            str(out_mp4),
        ],
        ROOT_DIR,
        log,
    )
    if rc != 0:
        raise RuntimeError(f"FFmpeg exited with code {rc}")

    if custom_poster and custom_poster.exists():
        _save_resized_poster(custom_poster, out_jpg)
    else:
        extract_thumbnail(out_mp4, out_jpg)

    dur_label = format_duration(probe_duration_seconds(out_mp4))
    size_mb = out_mp4.stat().st_size / (1024 * 1024)
    return (
        f"{PAGES_BASE}/media/{slug}.mp4",
        f"{PAGES_BASE}/media/{slug}.jpg",
        dur_label,
        size_mb,
    )


def build_audio_plus_art_mp4(
    src_audio: Path,
    slug: str,
    log: LogFn,
    cover_image: Path | None = None,
    out_dir: Path | None = None,
) -> tuple[Path, str, str, str, float]:
    target_dir = out_dir or DOCS_MEDIA_DIR
    target_dir.mkdir(parents=True, exist_ok=True)
    art = cover_image if (cover_image and cover_image.exists()) else DEFAULT_TESTCARD
    if not art.exists():
        raise FileNotFoundError(f"Cover art not found: {art}")

    out_mp4 = target_dir / f"{slug}.mp4"
    out_jpg = DOCS_MEDIA_DIR / f"{slug}.jpg"

    log(f"Building Old-Time Radio MP4 from {src_audio.name} + {art.name} ...")
    rc = run_logged_command(
        [
            "ffmpeg",
            "-y",
            "-loop",
            "1",
            "-framerate",
            "12",
            "-i",
            str(art),
            "-i",
            str(src_audio),
            "-vf",
            "scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:(ow-iw)/2:(oh-ih)/2:color=#16161E,format=yuv420p",
            "-c:v",
            "libx264",
            "-tune",
            "stillimage",
            "-profile:v",
            "high",
            "-level",
            "4.0",
            "-g",
            "48",
            "-crf",
            "26",
            "-c:a",
            "aac",
            "-b:a",
            "96k",
            "-shortest",
            "-movflags",
            "+faststart",
            str(out_mp4),
        ],
        ROOT_DIR,
        log,
    )
    if rc != 0:
        raise RuntimeError(f"FFmpeg audio+art build exited with code {rc}")

    DOCS_MEDIA_DIR.mkdir(parents=True, exist_ok=True)
    _save_resized_poster(art, out_jpg)
    dur_label = format_duration(probe_duration_seconds(out_mp4))
    size_mb = out_mp4.stat().st_size / (1024 * 1024)
    return (
        out_mp4,
        f"{PAGES_BASE}/media/{slug}.mp4",
        f"{PAGES_BASE}/media/{slug}.jpg",
        dur_label,
        size_mb,
    )


def _run_bunny_cli(args: list[str]) -> dict:
    if not BUNNY_CLI.exists():
        raise FileNotFoundError(f"Bunny CLI not found at {BUNNY_CLI}")
    node_bin = shutil.which("node") or "node"
    out = subprocess.check_output(
        [node_bin, str(BUNNY_CLI), *args],
        cwd=str(ROOT_DIR),
        text=True,
        encoding="utf-8",
        creationflags=_no_window_flag(),
    )
    return json.loads(out)


def ensure_bunny_collection(collection_name: str, library_id: int = BUNNY_LIBRARY_ID) -> str:
    data = _run_bunny_cli(["entity", "list", "Collection", "--library", str(library_id)])
    for col in data.get("items", []):
        if col.get("name", "").lower() == collection_name.lower():
            return col["guid"]
    created = _run_bunny_cli(["create-collection", "--library", str(library_id), "--name", collection_name])
    return created["guid"]


def upload_video_to_bunny(
    src_video: Path,
    title: str,
    collection_name: str,
    log: LogFn,
    library_id: int = BUNNY_LIBRARY_ID,
) -> dict:
    log(f"Uploading {src_video.name} to Bunny Stream collection '{collection_name}'...")
    col_id = ensure_bunny_collection(collection_name, library_id)
    res = _run_bunny_cli(
        [
            "upload",
            "--library",
            str(library_id),
            "--file",
            str(src_video),
            "--title",
            title,
            "--collection",
            col_id,
        ]
    )
    guid = res["guid"]
    hls_url = res.get("hlsPlaylistUrl") or f"https://{BUNNY_CDN_HOST}/{guid}/playlist.m3u8"
    thumb_url = res.get("resolvedThumbnailUrl") or f"https://{BUNNY_CDN_HOST}/{guid}/thumbnail.jpg"
    dur_label = "VOD"
    try:
        dur_label = format_duration(probe_duration_seconds(src_video))
    except Exception:
        pass
    log(f"Uploaded to Bunny Stream ({guid}). Adaptive HLS encoding queued.")
    return {
        "guid": guid,
        "hlsPlaylistUrl": hls_url,
        "thumbnailUrl": thumb_url,
        "durationLabel": dur_label,
        "sizeMb": src_video.stat().st_size / (1024 * 1024),
    }


def download_youtube_video(url: str, out_dir: Path, log: LogFn) -> tuple[Path, str, str]:
    yt_dlp = shutil.which("yt-dlp")
    if not yt_dlp:
        raise RuntimeError("yt-dlp executable not found in PATH.")
    out_dir.mkdir(parents=True, exist_ok=True)
    log(f"Downloading YouTube video via yt-dlp: {url}")
    info_raw = subprocess.check_output(
        [yt_dlp, "--dump-single-json", "--no-warnings", url],
        text=True,
        encoding="utf-8",
        creationflags=_no_window_flag(),
    )
    info = json.loads(info_raw)
    vid_id = info.get("id", f"yt-{int(time.time())}")
    title = info.get("title", vid_id)
    out_tmpl = str(out_dir / f"{vid_id}.%(ext)s")
    rc = run_logged_command(
        [
            yt_dlp,
            "-f",
            "bv*[height<=2160][ext=mp4]+ba[ext=m4a]/bv*[height<=2160]+ba/b",
            "--merge-output-format",
            "mp4",
            "-o",
            out_tmpl,
            url,
        ],
        ROOT_DIR,
        log,
    )
    if rc != 0:
        raise RuntimeError(f"yt-dlp exited with code {rc}")
    downloaded = out_dir / f"{vid_id}.mp4"
    if not downloaded.exists():
        matches = list(out_dir.glob(f"{vid_id}.*"))
        if not matches:
            raise FileNotFoundError(f"Downloaded file for {vid_id} not found.")
        downloaded = matches[0]
    dur_label = format_duration(float(info.get("duration") or 0))
    return downloaded, title, dur_label


def upsert_feed_item(feed: dict, section_id: str, row_id: str, item: dict, prepend: bool = True, row_title: str = "") -> dict:
    row = get_row(feed, section_id, row_id)
    if row is None:
        row = ensure_row(feed, section_id, row_id, row_title or row_id.replace("-", " ").title())
    items = row.setdefault("items", [])
    for idx, existing in enumerate(items):
        if existing.get("id") == item.get("id"):
            # Adding a video again must not wipe its captions, or show a film that's hidden on Apple TV ("appleTV": false).
            if existing.get("subtitleTracks") and not item.get("subtitleTracks"):
                item = {**item, "subtitleTracks": existing["subtitleTracks"]}
            if "appleTV" in existing and "appleTV" not in item:
                item = {**item, "appleTV": existing["appleTV"]}
            items[idx] = item
            return feed
    if prepend:
        items.insert(0, item)
    else:
        items.append(item)
    return feed


def update_live_channel_config(
    feed: dict,
    live_active: bool,
    hls_url: str,
    title: str,
    description: str,
) -> dict:
    feed.setdefault("channel", {})["liveActive"] = live_active
    live_row = get_row(feed, "featured", "live")
    if live_row is None:
        live_row = ensure_row(feed, "featured", "live", "On Now & Live")

    items = live_row.setdefault("items", [])
    live_slot = next((it for it in items if it.get("id") == "ch62-live-slot"), None)
    if live_slot is None:
        live_slot = {
            "id": "ch62-live-slot",
            "category": "ON AIR / LIVE",
            "language": "English",
            "mediaType": "live",
            "posterUrl": "pkg:/images/poster_live.jpg",
        }
        items.append(live_slot)

    live_slot["title"] = title.strip() or "Studio Livestream"
    live_slot["description"] = description.strip() or "Live Channel 62 1/2 studio broadcast."
    if live_active and hls_url.strip():
        live_slot["streamFormat"] = "hls"
        live_slot["streamUrl"] = hls_url.strip()
        live_slot["durationLabel"] = "LIVE"
        live_slot["isLive"] = True
        items.remove(live_slot)
        items.insert(0, live_slot)
    else:
        live_slot["streamFormat"] = "mp4"
        live_slot["streamUrl"] = "pkg:/media/channel62_id.mp4"
        live_slot["durationLabel"] = "STANDBY"
        live_slot["isLive"] = False
        if hls_url.strip():
            live_slot["savedLiveUrl"] = hls_url.strip()
        # Off air, the slot goes back to the end of the row. Otherwise a STANDBY card would stay first.
        items.remove(live_slot)
        station_idx = next((i for i, it in enumerate(items) if it.get("id") == "ch62-station-id"), len(items))
        items.insert(station_idx, live_slot)
    return feed


def publish_docs_to_github(commit_message: str, log: LogFn) -> None:
    sync_legacy_feed()
    log("Staging docs/ changes...")
    rc = run_logged_command(["git", "add", "docs"], ROOT_DIR, log)
    if rc != 0:
        raise RuntimeError("git add docs failed")

    status = subprocess.check_output(
        ["git", "status", "--porcelain", "docs"],
        cwd=str(ROOT_DIR),
        text=True,
        creationflags=_no_window_flag(),
    ).strip()

    if not status:
        log("No changes inside docs/ to commit.")
        return

    rc = run_logged_command(["git", "commit", "-m", commit_message], ROOT_DIR, log)
    if rc != 0:
        raise RuntimeError("git commit failed")

    rc = run_logged_command(["git", "push", "origin", "main"], ROOT_DIR, log)
    if rc != 0:
        raise RuntimeError("git push origin main failed")
    log("Pushed docs/ to GitHub. Viewers get it within about 10 minutes, the next time they open the channel.")


def deploy_to_roku(log: LogFn) -> None:
    node_bin = shutil.which("node") or "node"
    rc = run_logged_command([node_bin, "scripts/deploy.mjs"], ROOT_DIR, log)
    if rc != 0:
        raise RuntimeError(f"Roku deploy exited with code {rc}")


def query_roku_status(host: str) -> dict[str, str]:
    info: dict[str, str] = {"host": host, "reachable": "no", "activeApp": "-", "model": "-", "ecpMode": "-"}
    try:
        with urllib.request.urlopen(f"http://{host}:8060/query/device-info", timeout=3) as resp:
            xml_text = resp.read().decode("utf-8", errors="replace")
            info["reachable"] = "yes"
            info["model"] = _extract_xml_tag(xml_text, "model-name") or "Roku"
            info["osVersion"] = _extract_xml_tag(xml_text, "software-version") or "-"
            info["ecpMode"] = _extract_xml_tag(xml_text, "ecp-setting-mode") or "-"
        with urllib.request.urlopen(f"http://{host}:8060/query/active-app", timeout=3) as resp:
            app_xml = resp.read().decode("utf-8", errors="replace")
            info["activeApp"] = _extract_xml_tag(app_xml, "app") or "Home"
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        info["error"] = str(exc)
    return info


def check_pages_feed() -> tuple[int, str]:
    url = f"{PAGES_BASE}/{DOCS_FEED_PATH.name}?nocache={int(time.time())}"
    try:
        with urllib.request.urlopen(url, timeout=5) as resp:
            data = normalize_feed_structure(json.loads(resp.read().decode("utf-8")))
            count = sum(
                len(r.get("items", []))
                for s in data.get("sections", [])
                for r in s.get("rows", [])
            )
            live = bool(data.get("channel", {}).get("liveActive"))
            return resp.status, f"{count} items live ({'ON AIR' if live else 'ON DEMAND'})"
    except Exception as exc:
        return 0, str(exc)


def _extract_xml_tag(xml_text: str, tag: str) -> str:
    match = re.search(rf"<{tag}[^>]*>(.*?)</{tag}>", xml_text, re.DOTALL)
    return match.group(1).strip() if match else ""
