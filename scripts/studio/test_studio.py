"""Headless unit and GUI smoke tests for Channel 62 1/2 Studio.

They run on a temporary copy of the feed, so docs/ is never touched and nothing is uploaded or pushed.
"""

from __future__ import annotations

import atexit
import copy
import json
import os
import shutil
import sys
import tempfile
import tkinter as tk
from pathlib import Path

STUDIO_DIR = Path(__file__).resolve().parent
REAL_DOCS = STUDIO_DIR.parent.parent / "docs"
TEST_DIR = Path(tempfile.mkdtemp(prefix="ch62-studio-"))
atexit.register(shutil.rmtree, TEST_DIR, ignore_errors=True)
TEST_DOCS = TEST_DIR / "docs"
(TEST_DOCS / "media").mkdir(parents=True)
(TEST_DOCS / "media" / "clip.mp4").write_bytes(b"x" * 2048)
for name in ("feed-v2.json", "feed.json"):
    shutil.copyfile(REAL_DOCS / name, TEST_DOCS / name)
os.environ["CH62_DOCS_DIR"] = str(TEST_DOCS)  # must be set before media_ops loads

if str(STUDIO_DIR) not in sys.path:
    sys.path.insert(0, str(STUDIO_DIR))

import app as studio  # noqa: E402
import media_ops as ops  # noqa: E402
from app import Channel62StudioApp  # noqa: E402

SRT = "1\n00:00:01,000 --> 00:00:02,000\nHello\n"


def feed_bytes(name: str) -> bytes:
    return (TEST_DOCS / name).read_bytes().replace(b"\r\n", b"\n")


def reset_feeds() -> None:
    for name in ("feed-v2.json", "feed.json"):
        shutil.copyfile(REAL_DOCS / name, TEST_DOCS / name)


def write_srt(name: str) -> Path:
    path = TEST_DIR / name
    path.write_text(SRT, encoding="utf-8")
    return path


def test_media_ops_helpers() -> None:
    assert ops.slugify("Channel Sixty-Two (We Like You!)") == "channel-sixty-two-we-like-you"
    assert ops.format_duration(222.8) == "3:43"
    assert ops.format_duration(3665) == "1:01:05"

    feed = copy.deepcopy(ops.load_feed())
    feed = ops.normalize_feed_structure(feed)
    assert len(ops.list_sections(feed)) >= 1

    # Ensure nested section + row creation and upsert work cleanly
    ops.upsert_feed_item(
        feed,
        "shakespeare",
        "shakespeare-fr",
        {
            "id": "test-tempest-fr",
            "title": "The Tempest (FR)",
            "category": "SHAKESPEARE",
            "language": "Français",
            "description": "Test",
            "mediaType": "episode",
            "streamFormat": "hls",
            "streamUrl": "https://vz-7a3163dd-09e.b-cdn.net/test-guid/playlist.m3u8",
            "posterUrl": "pkg:/images/poster_otr.jpg",
            "durationLabel": "2:25",
            "isLive": False,
        },
        row_title="Shakespeare — Français",
    )
    fr_row = ops.get_row(feed, "shakespeare", "shakespeare-fr")
    assert fr_row is not None
    assert fr_row["items"][0]["id"] == "test-tempest-fr"

    # Toggle live ON, verify live item moves to index 0 of featured/live
    ops.update_live_channel_config(
        feed,
        True,
        "https://example.com/live.m3u8",
        "Studio Test Stream",
        "Testing live mode",
    )
    assert feed["channel"]["liveActive"] is True
    live_row = ops.get_row(feed, "featured", "live")
    assert live_row is not None
    assert live_row["items"][0]["id"] == "ch62-live-slot"
    assert live_row["items"][0]["streamFormat"] == "hls"
    assert live_row["items"][0]["isLive"] is True

    # Toggle live OFF, verify standby and preserved URL
    ops.update_live_channel_config(
        feed,
        False,
        "https://example.com/live.m3u8",
        "Studio Test Stream",
        "Standby",
    )
    assert feed["channel"]["liveActive"] is False
    slot = next(it for it in live_row["items"] if it["id"] == "ch62-live-slot")
    assert slot["isLive"] is False
    assert slot["savedLiveUrl"] == "https://example.com/live.m3u8"

    ids = [it["id"] for it in live_row["items"]]
    assert ids[-1] == "ch62-live-slot", "standby goes back to the end"
    assert ids[0] != "ch62-live-slot"

    count, mb = ops.get_docs_media_stats()
    assert count >= 1 and mb > 0


def test_saving() -> None:
    assert ops.DOCS_FEED_PATH == TEST_DOCS / "feed-v2.json"
    before = feed_bytes("feed-v2.json"), feed_bytes("feed.json")
    ops.save_feed(ops.load_feed())
    assert (feed_bytes("feed-v2.json"), feed_bytes("feed.json")) == before, "saving without a change changes nothing"
    assert b"\r\n" not in (TEST_DOCS / "feed-v2.json").read_bytes()

    # The live switch must reach new and old Roku versions.
    feed = ops.load_feed()
    ops.update_live_channel_config(feed, True, "https://example.com/live.m3u8", "Show", "Test")
    ops.save_feed(feed)
    for name in ("feed-v2.json", "feed.json"):
        saved = json.loads(feed_bytes(name))
        assert saved["channel"]["liveActive"] is True
        assert saved["sections"][0]["rows"][0]["items"][0]["streamUrl"] == "https://example.com/live.m3u8"
    reset_feeds()


def test_captions() -> None:
    assert ops.guess_caption_language(Path("en.srt")) == "en"
    assert ops.guess_caption_language(Path("My Film.es-mx.srt")) == "es-mx"
    assert ops.guess_caption_language(Path("film_ZHT.srt")) == "zht"
    assert ops.guess_caption_language(Path("film.srt")) == ""
    assert ops.slugify("Теория") != "channel62-item"

    feed = ops.load_feed()
    film = next(it for it in ops.get_row(feed, "featured", "live")["items"] if it.get("subtitleTracks"))
    tracks = film["subtitleTracks"]
    ops.upsert_feed_item(feed, "featured", "live", {"id": film["id"], "title": "Again", "streamUrl": film["streamUrl"]})
    again = next(it for it in ops.get_row(feed, "featured", "live")["items"] if it["id"] == film["id"])
    assert again["title"] == "Again" and again["subtitleTracks"] == tracks, "adding again keeps captions"
    assert "appleTV" not in again, "nothing is added that wasn't there"

    for switch in (False, True):
        again["appleTV"] = switch
        ops.upsert_feed_item(feed, "featured", "live", {"id": film["id"], "title": "Third", "streamUrl": film["streamUrl"]})
        again = next(it for it in ops.get_row(feed, "featured", "live")["items"] if it["id"] == film["id"])
        assert again["title"] == "Third" and again["appleTV"] is switch, "adding again keeps a film hidden or shown on Apple TV"


def test_app_edits(app: Channel62StudioApp, root: tk.Tk) -> None:
    shown: list[str] = []
    studio.messagebox.showinfo = lambda _title, text, **_kw: shown.append(text)
    studio.messagebox.showerror = lambda _title, text, **_kw: shown.append(text)

    # A finished upload lands in both feeds with its captions.
    item = {
        "id": "test-film", "title": "Тест", "category": "FILM & ART", "language": "English", "description": "x",
        "mediaType": "short-form", "streamFormat": "hls",
        "streamUrl": "https://vz-7a3163dd-09e.b-cdn.net/11111111-2222-3333-4444-555555555555/playlist.m3u8",
        "posterUrl": "pkg:/images/poster_id.jpg", "durationLabel": "1:00", "isLive": False,
    }
    captions = {"en": write_srt("a.srt"), "es-mx": write_srt("b.srt")}
    app.ui_queue.put(("media_ready", "art", "visual-shorts", 1.0, True, item, captions))
    app._poll_queues()
    assert shown == [], shown
    for name in ("feed-v2.json", "feed.json"):
        row = ops.get_row(json.loads(feed_bytes(name)), "art", "visual-shorts")
        assert row["items"][0]["id"] == "test-film" and row["items"][0]["title"] == "Тест"
        assert [c["label"] for c in row["items"][0]["subtitleTracks"]] == ["English", "Spanish (MX)"]
    assert "Тест".encode() in feed_bytes("feed-v2.json"), "letters are saved as they are"
    assert app.item_listbox.get(0).endswith("Тест")

    # Bad captions don't lose the video, and the message says so.
    bad = TEST_DIR / "bad.srt"
    bad.write_text("no times", encoding="utf-8")
    app.ui_queue.put(("media_ready", "art", "visual-shorts", 1.0, True, {**item, "id": "test-2", "title": "Two"}, {"en": bad}))
    app._poll_queues()
    assert len(shown) == 1 and "video was added" in shown[0] and "no caption times" in shown[0]
    assert ops.get_row(app.feed, "art", "visual-shorts")["items"][0]["id"] == "test-2"

    # A change made outside Studio is loaded, not overwritten.
    outside = json.loads(feed_bytes("feed-v2.json"))
    outside["sections"][0]["rows"][0]["items"][0]["title"] = "Changed outside"
    ops.DOCS_FEED_PATH.write_text(json.dumps(outside, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    changed = feed_bytes("feed-v2.json")
    app._move_selected(1)
    assert "changed outside Studio" in shown[1]
    assert feed_bytes("feed-v2.json") == changed
    app._move_selected(1)
    assert feed_bytes("feed-v2.json") != changed and b"Changed outside" in feed_bytes("feed-v2.json")

    # An error inside a button press is shown, because Studio has no console.
    root.report_callback_exception(ValueError, ValueError("boom"), None)
    assert shown[-1] == "boom"


def test_publish() -> None:
    commands: list[list[str]] = []
    ops.run_logged_command = lambda cmd, _cwd, _log: commands.append(cmd) or 1
    (TEST_DOCS / "feed.json").write_text("{}", encoding="utf-8")
    try:
        ops.publish_docs_to_github("test", lambda _msg: None)
        raise AssertionError("the fake git should have failed")
    except RuntimeError:
        pass
    assert commands == [["git", "add", "docs"]]
    assert len(feed_bytes("feed.json")) > 1000, "the older feed is brought up to date before publishing"


def test_gui_smoke() -> None:
    root = tk.Tk()
    root.withdraw()
    app = Channel62StudioApp(root)
    root.update()
    assert app.item_listbox.size() >= 1
    assert app.notebook.index("end") == 4
    test_app_edits(app, root)
    root.destroy()


if __name__ == "__main__":
    test_media_ops_helpers()
    test_saving()
    test_captions()
    test_gui_smoke()
    test_publish()
    print("Channel 62 1/2 Studio tests passed.")
