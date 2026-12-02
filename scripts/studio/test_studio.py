"""Headless unit and GUI smoke tests for Channel 62 1/2 Studio."""

from __future__ import annotations

import copy
import sys
import tkinter as tk
from pathlib import Path

STUDIO_DIR = Path(__file__).resolve().parent
if str(STUDIO_DIR) not in sys.path:
    sys.path.insert(0, str(STUDIO_DIR))

import media_ops as ops  # noqa: E402
from app import Channel62StudioApp  # noqa: E402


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

    count, mb = ops.get_docs_media_stats()
    assert count >= 1 and mb > 0


def test_gui_smoke() -> None:
    root = tk.Tk()
    root.withdraw()
    app = Channel62StudioApp(root)
    root.update()
    assert app.item_listbox.size() >= 1
    assert app.notebook.index("end") == 4
    root.destroy()


if __name__ == "__main__":
    test_media_ops_helpers()
    test_gui_smoke()
    print("Channel 62 1/2 Studio tests passed.")
