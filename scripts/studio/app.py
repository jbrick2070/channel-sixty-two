"""Channel 62 Studio — Standalone Windows desktop manager for feeds, media, OTR, and Roku deploy."""

from __future__ import annotations

import ctypes
import io
import os
import queue
import sys
import threading
import tkinter as tk
import urllib.request
from pathlib import Path
from tkinter import filedialog, messagebox, ttk
from PIL import Image, ImageOps, ImageTk

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import media_ops as ops  # noqa: E402

# Channel 62 Test-Card Theme
BG_DARK = "#171326"
BG_PANEL = "#22163A"
BG_CARD = "#2D1E4D"
BG_INPUT = "#1B1530"
ACCENT_YELLOW = "#EBE01E"
ACCENT_CYAN = "#18A8E4"
ACCENT_RED = "#DA3030"
ACCENT_GREEN = "#2AB66A"
TEXT_LIGHT = "#EBEBEB"
TEXT_MUTED = "#C2BAD6"

SMPTE_HEX = ["#E8E8E8", "#E8DE20", "#24DCE4", "#2CD634", "#D82EDA", "#DA2A2A", "#2640DC"]
ROW_LABELS = {
    "live": "Featured & Live",
    "otr": "Old-Time Radio",
    "art": "Video Art",
    "demos": "App Demos",
}


def enable_hidpi() -> None:
    if sys.platform == "win32":
        try:
            ctypes.windll.shcore.SetProcessDpiAwareness(1)
        except Exception:
            pass


class Channel62StudioApp:
    def __init__(self, root: tk.Tk) -> None:
        self.root = root
        self.root.title("Channel 62 Studio")
        self.root.geometry("1260x840")
        self.root.minsize(1060, 700)
        self.root.configure(bg=BG_DARK)

        self.log_queue: queue.Queue[str] = queue.Queue()
        self.ui_queue: queue.Queue[object] = queue.Queue()
        self.worker_busy = False
        self.feed: dict = ops.load_feed()
        self.selected_row_id = tk.StringVar(value="live")
        self.selected_item_index: int | None = None
        self.preview_photo: ImageTk.PhotoImage | None = None
        self.otr_art_photo: ImageTk.PhotoImage | None = None
        self.icon_photo: ImageTk.PhotoImage | None = None

        self._set_window_icon()
        self._configure_styles()
        self._build_layout()
        self._refresh_lineup()
        self._load_live_tab_from_feed()
        self._refresh_storage_gauge()
        self._refresh_statuses_async()

        self.root.after(100, self._poll_queues)

    def _set_window_icon(self) -> None:
        icon_path = ops.ROOT_DIR / "src" / "images" / "icon_focus_hd.png"
        if icon_path.exists():
            try:
                img = Image.open(icon_path).resize((64, 48), Image.Resampling.LANCZOS)
                self.icon_photo = ImageTk.PhotoImage(img)
                self.root.iconphoto(True, self.icon_photo)
            except Exception:
                pass

    def _configure_styles(self) -> None:
        style = ttk.Style(self.root)
        style.theme_use("clam")
        style.configure(".", background=BG_PANEL, foreground=TEXT_LIGHT, fieldbackground=BG_INPUT, font=("Segoe UI", 10))
        style.configure("TFrame", background=BG_DARK)
        style.configure("Panel.TFrame", background=BG_PANEL)
        style.configure("Card.TFrame", background=BG_CARD)
        style.configure("TLabel", background=BG_PANEL, foreground=TEXT_LIGHT)
        style.configure("Muted.TLabel", background=BG_PANEL, foreground=TEXT_MUTED, font=("Segoe UI", 9))
        style.configure("Title.TLabel", background=BG_PANEL, foreground=ACCENT_YELLOW, font=("Segoe UI", 11, "bold"))
        style.configure("TEntry", fieldbackground=BG_INPUT, foreground=TEXT_LIGHT, insertcolor=ACCENT_YELLOW, padding=6)
        style.configure("TCombobox", fieldbackground=BG_INPUT, background=BG_CARD, foreground=TEXT_LIGHT, arrowcolor=ACCENT_YELLOW, padding=5)
        style.map("TCombobox", fieldbackground=[("readonly", BG_INPUT)], selectbackground=[("readonly", BG_CARD)], selectforeground=[("readonly", TEXT_LIGHT)])
        style.configure("TButton", background=BG_CARD, foreground=TEXT_LIGHT, padding=(12, 7), borderwidth=1)
        style.map("TButton", background=[("active", "#3D2A66"), ("disabled", "#1D162E")], foreground=[("disabled", "#786E90")])
        style.configure("Primary.TButton", background=ACCENT_YELLOW, foreground="#16161E", font=("Segoe UI", 10, "bold"), padding=(14, 8))
        style.map("Primary.TButton", background=[("active", "#F2EA46"), ("disabled", "#5E5A28")], foreground=[("disabled", "#282828")])
        style.configure("Cyan.TButton", background=ACCENT_CYAN, foreground="#16161E", font=("Segoe UI", 10, "bold"), padding=(12, 7))
        style.map("Cyan.TButton", background=[("active", "#45BDF0")])
        style.configure("TNotebook", background=BG_DARK, borderwidth=0)
        style.configure("TNotebook.Tab", background=BG_CARD, foreground=TEXT_MUTED, padding=(14, 8), font=("Segoe UI", 10, "bold"))
        style.map("TNotebook.Tab", background=[("selected", BG_PANEL)], foreground=[("selected", ACCENT_YELLOW)])
        style.configure("TCheckbutton", background=BG_PANEL, foreground=TEXT_LIGHT, font=("Segoe UI", 10, "bold"))
        style.map("TCheckbutton", background=[("active", BG_PANEL)])
        style.configure("TSeparator", background="#483670")
        style.configure("Budget.Horizontal.TProgressbar", troughcolor=BG_INPUT, background=ACCENT_CYAN, thickness=12)

    def _build_layout(self) -> None:
        # SMPTE color bar strip at top
        strip = tk.Canvas(self.root, height=8, highlightthickness=0, bd=0, bg=BG_DARK)
        strip.pack(fill="x")
        strip.bind("<Configure>", lambda e: self._draw_smpte(strip, e.width))

        # Top header bar
        header = tk.Frame(self.root, bg=BG_PANEL, padx=16, pady=10, highlightbackground=ACCENT_CYAN, highlightthickness=1)
        header.pack(fill="x", padx=12, pady=(8, 6))

        badge = tk.Label(
            header,
            text=" CH 62 STUDIO ",
            bg=ACCENT_YELLOW,
            fg="#16161E",
            font=("Segoe UI", 13, "bold"),
            padx=8,
            pady=4,
        )
        badge.pack(side="left")

        tk.Label(
            header,
            text="  Broadcast Lineup  •  Old-Time Radio Builder  •  Live & Roku Deploy",
            bg=BG_PANEL,
            fg=TEXT_MUTED,
            font=("Segoe UI", 10),
        ).pack(side="left", padx=(8, 12))

        self.live_pill = tk.Label(
            header,
            text=" ON DEMAND ",
            bg=BG_CARD,
            fg=ACCENT_YELLOW,
            font=("Segoe UI", 9, "bold"),
            padx=8,
            pady=4,
        )
        self.live_pill.pack(side="right", padx=(6, 0))

        self.roku_pill = tk.Label(
            header,
            text=" ROKU: checking... ",
            bg=BG_CARD,
            fg=TEXT_MUTED,
            font=("Segoe UI", 9, "bold"),
            padx=8,
            pady=4,
        )
        self.roku_pill.pack(side="right", padx=(6, 0))

        self.pages_pill = tk.Label(
            header,
            text=" FEED: checking... ",
            bg=BG_CARD,
            fg=TEXT_MUTED,
            font=("Segoe UI", 9, "bold"),
            padx=8,
            pady=4,
        )
        self.pages_pill.pack(side="right", padx=(6, 0))

        # Main split area
        main_pane = tk.PanedWindow(self.root, orient="horizontal", bg=BG_DARK, sashwidth=6, sashrelief="flat")
        main_pane.pack(fill="both", expand=True, padx=12, pady=4)

        left_panel = tk.Frame(main_pane, bg=BG_PANEL, padx=12, pady=12, highlightbackground="#483670", highlightthickness=1)
        right_panel = tk.Frame(main_pane, bg=BG_DARK)
        main_pane.add(left_panel, minsize=380, width=430)
        main_pane.add(right_panel, minsize=560)

        self._build_left_lineup(left_panel)
        self._build_right_tabs(right_panel)

        # Bottom live log console
        log_frame = tk.Frame(self.root, bg=BG_PANEL, padx=12, pady=8, highlightbackground="#483670", highlightthickness=1)
        log_frame.pack(fill="x", padx=12, pady=(4, 10))

        log_hdr = tk.Frame(log_frame, bg=BG_PANEL)
        log_hdr.pack(fill="x", pady=(0, 4))
        tk.Label(log_hdr, text="ACTIVITY LOG", bg=BG_PANEL, fg=ACCENT_CYAN, font=("Segoe UI", 9, "bold")).pack(side="left")
        self.busy_label = tk.Label(log_hdr, text="Idle", bg=BG_PANEL, fg=TEXT_MUTED, font=("Segoe UI", 9))
        self.busy_label.pack(side="right")

        self.log_text = tk.Text(
            log_frame,
            height=6,
            bg=BG_INPUT,
            fg=TEXT_LIGHT,
            insertbackground=ACCENT_YELLOW,
            font=("Consolas", 9),
            relief="flat",
            state="disabled",
            wrap="word",
        )
        self.log_text.pack(fill="x")

    def _draw_smpte(self, canvas: tk.Canvas, width: int) -> None:
        canvas.delete("all")
        bar_w = width / len(SMPTE_HEX)
        for idx, color in enumerate(SMPTE_HEX):
            canvas.create_rectangle(round(idx * bar_w), 0, round((idx + 1) * bar_w), 8, fill=color, outline="")

    def _build_left_lineup(self, parent: tk.Frame) -> None:
        tk.Label(parent, text="CHANNEL LINEUP", bg=BG_PANEL, fg=ACCENT_YELLOW, font=("Segoe UI", 11, "bold")).pack(anchor="w")

        row_bar = tk.Frame(parent, bg=BG_PANEL)
        row_bar.pack(fill="x", pady=(8, 6))
        for row_id in ("live", "otr", "art", "demos"):
            short = {"live": "Live", "otr": "OTR", "art": "Art", "demos": "Demos"}[row_id]
            btn = tk.Radiobutton(
                row_bar,
                text=short,
                variable=self.selected_row_id,
                value=row_id,
                indicatoron=False,
                command=self._on_row_changed,
                bg=BG_CARD,
                fg=TEXT_LIGHT,
                selectcolor=ACCENT_CYAN,
                activebackground="#3D2A66",
                font=("Segoe UI", 9, "bold"),
                padx=10,
                pady=4,
                relief="flat",
            )
            btn.pack(side="left", expand=True, fill="x", padx=2)

        list_wrap = tk.Frame(parent, bg=BG_INPUT, highlightbackground="#483670", highlightthickness=1)
        list_wrap.pack(fill="both", expand=True, pady=(2, 6))
        self.item_listbox = tk.Listbox(
            list_wrap,
            bg=BG_INPUT,
            fg=TEXT_LIGHT,
            selectbackground=ACCENT_YELLOW,
            selectforeground="#16161E",
            font=("Segoe UI", 10),
            activestyle="none",
            relief="flat",
            height=8,
        )
        self.item_listbox.pack(fill="both", expand=True, padx=4, pady=4)
        self.item_listbox.bind("<<ListboxSelect>>", self._on_item_selected)

        btn_row = tk.Frame(parent, bg=BG_PANEL)
        btn_row.pack(fill="x", pady=(0, 8))
        ttk.Button(btn_row, text="Move Up", command=lambda: self._move_selected(-1)).pack(side="left", expand=True, fill="x", padx=(0, 3))
        ttk.Button(btn_row, text="Move Down", command=lambda: self._move_selected(1)).pack(side="left", expand=True, fill="x", padx=3)
        ttk.Button(btn_row, text="Remove", command=self._remove_selected).pack(side="left", expand=True, fill="x", padx=(3, 0))

        # Selected item preview & quick edit
        preview_card = tk.Frame(parent, bg=BG_CARD, padx=10, pady=10, highlightbackground=ACCENT_CYAN, highlightthickness=1)
        preview_card.pack(fill="x", pady=(2, 8))

        self.preview_img_label = tk.Label(preview_card, bg=BG_INPUT, width=256, height=144, text="Select an item", fg=TEXT_MUTED)
        self.preview_img_label.pack(pady=(0, 8))

        self.edit_title_var = tk.StringVar()
        self.edit_desc_var = tk.StringVar()
        self.edit_url_var = tk.StringVar()

        tk.Label(preview_card, text="Title", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 8, "bold")).pack(anchor="w")
        ttk.Entry(preview_card, textvariable=self.edit_title_var).pack(fill="x", pady=(2, 6))

        tk.Label(preview_card, text="Description", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 8, "bold")).pack(anchor="w")
        ttk.Entry(preview_card, textvariable=self.edit_desc_var).pack(fill="x", pady=(2, 6))

        tk.Label(preview_card, text="Stream URL", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 8, "bold")).pack(anchor="w")
        ttk.Entry(preview_card, textvariable=self.edit_url_var).pack(fill="x", pady=(2, 8))

        ttk.Button(preview_card, text="Save Item Changes", style="Cyan.TButton", command=self._save_selected_edits).pack(fill="x")

        # Media storage gauge
        gauge = tk.Frame(parent, bg=BG_PANEL)
        gauge.pack(fill="x")
        self.storage_label = tk.Label(gauge, text="docs/media: ...", bg=BG_PANEL, fg=TEXT_MUTED, font=("Segoe UI", 8, "bold"))
        self.storage_label.pack(anchor="w")
        self.storage_bar = ttk.Progressbar(gauge, style="Budget.Horizontal.TProgressbar", maximum=500, value=0)
        self.storage_bar.pack(fill="x", pady=(3, 0))

    def _build_right_tabs(self, parent: tk.Frame) -> None:
        self.notebook = ttk.Notebook(parent)
        self.notebook.pack(fill="both", expand=True)

        tab_add = ttk.Frame(self.notebook, style="Panel.TFrame", padding=16)
        tab_otr = ttk.Frame(self.notebook, style="Panel.TFrame", padding=16)
        tab_live = ttk.Frame(self.notebook, style="Panel.TFrame", padding=16)
        tab_publish = ttk.Frame(self.notebook, style="Panel.TFrame", padding=16)

        self.notebook.add(tab_add, text="  Add Video / URL  ")
        self.notebook.add(tab_otr, text="  Old-Time Radio Maker  ")
        self.notebook.add(tab_live, text="  ON AIR Live  ")
        self.notebook.add(tab_publish, text="  Publish & Roku  ")

        self._build_add_tab(tab_add)
        self._build_otr_tab(tab_otr)
        self._build_live_tab(tab_live)
        self._build_publish_tab(tab_publish)

    def _build_add_tab(self, tab: ttk.Frame) -> None:
        ttk.Label(tab, text="ADD VIDEO CLIP OR REMOTE STREAM", style="Title.TLabel").pack(anchor="w", pady=(0, 10))

        self.add_mode = tk.StringVar(value="file")
        mode_row = ttk.Frame(tab, style="Panel.TFrame")
        mode_row.pack(fill="x", pady=(0, 10))
        tk.Radiobutton(
            mode_row, text="Local Video File (encode to GitHub Pages)", variable=self.add_mode, value="file",
            command=self._toggle_add_mode, bg=BG_PANEL, fg=TEXT_LIGHT, selectcolor=BG_CARD, activebackground=BG_PANEL,
        ).pack(side="left", padx=(0, 16))
        tk.Radiobutton(
            mode_row, text="External HTTPS URL (Cloudflare R2 / Archive.org / HLS)", variable=self.add_mode, value="url",
            command=self._toggle_add_mode, bg=BG_PANEL, fg=TEXT_LIGHT, selectcolor=BG_CARD, activebackground=BG_PANEL,
        ).pack(side="left")

        self.add_file_var = tk.StringVar()
        self.add_url_var = tk.StringVar()
        self.add_poster_var = tk.StringVar()
        self.add_row_var = tk.StringVar(value="Video Art (art)")
        self.add_title_var = tk.StringVar()
        self.add_desc_var = tk.StringVar()
        self.add_duration_var = tk.StringVar()

        self.add_file_box = ttk.Frame(tab, style="Panel.TFrame")
        self.add_file_box.pack(fill="x", pady=(0, 8))
        ttk.Label(self.add_file_box, text="Local Video File (.mp4, .mov, .mkv, .webm)").pack(anchor="w")
        f_row = ttk.Frame(self.add_file_box, style="Panel.TFrame")
        f_row.pack(fill="x", pady=4)
        ttk.Entry(f_row, textvariable=self.add_file_var).pack(side="left", fill="x", expand=True, padx=(0, 8))
        ttk.Button(f_row, text="Browse...", command=self._browse_video_file).pack(side="right")

        self.add_url_box = ttk.Frame(tab, style="Panel.TFrame")
        ttk.Label(self.add_url_box, text="Direct HTTPS Stream URL (.mp4 or .m3u8)").pack(anchor="w")
        ttk.Entry(self.add_url_box, textvariable=self.add_url_var).pack(fill="x", pady=4)

        ttk.Label(tab, text="Custom Poster Image (optional — auto-extracted from video if left blank)").pack(anchor="w", pady=(4, 0))
        p_row = ttk.Frame(tab, style="Panel.TFrame")
        p_row.pack(fill="x", pady=(4, 8))
        ttk.Entry(p_row, textvariable=self.add_poster_var).pack(side="left", fill="x", expand=True, padx=(0, 8))
        ttk.Button(p_row, text="Pick Image...", command=lambda: self._pick_image(self.add_poster_var)).pack(side="right")

        meta_grid = ttk.Frame(tab, style="Panel.TFrame")
        meta_grid.pack(fill="x", pady=4)
        meta_grid.columnconfigure(0, weight=2)
        meta_grid.columnconfigure(1, weight=1)

        ttk.Label(meta_grid, text="Channel Row").grid(row=0, column=0, sticky="w")
        ttk.Label(meta_grid, text="Duration (auto for local)").grid(row=0, column=1, sticky="w", padx=(10, 0))
        row_combo = ttk.Combobox(
            meta_grid,
            textvariable=self.add_row_var,
            state="readonly",
            values=["Featured & Live (live)", "Old-Time Radio (otr)", "Video Art (art)", "App Demos (demos)"],
        )
        row_combo.grid(row=1, column=0, sticky="ew", pady=(3, 8))
        ttk.Entry(meta_grid, textvariable=self.add_duration_var).grid(row=1, column=1, sticky="ew", padx=(10, 0), pady=(3, 8))

        ttk.Label(tab, text="Title").pack(anchor="w")
        ttk.Entry(tab, textvariable=self.add_title_var).pack(fill="x", pady=(3, 8))

        ttk.Label(tab, text="Description").pack(anchor="w")
        ttk.Entry(tab, textvariable=self.add_desc_var).pack(fill="x", pady=(3, 14))

        self.add_submit_btn = ttk.Button(tab, text="Encode & Add to Channel 62 Feed", style="Primary.TButton", command=self._submit_add_video)
        self.add_submit_btn.pack(fill="x")

        ttk.Label(
            tab,
            text="Tip: Local videos are encoded to 720p H.264/AAC (+faststart). Keep GitHub Pages files under ~45 MB; host larger videos on Cloudflare R2 and paste the URL here.",
            style="Muted.TLabel",
            wraplength=680,
        ).pack(anchor="w", pady=(10, 0))

    def _build_otr_tab(self, tab: ttk.Frame) -> None:
        ttk.Label(tab, text="OLD-TIME RADIO: AUDIO + ART → ROKU MP4", style="Title.TLabel").pack(anchor="w", pady=(0, 8))
        ttk.Label(
            tab,
            text="Turn an MP3/WAV/M4A radio broadcast + cover image into a compact Roku-ready MP4 (uses the Channel 62 Test Card if no image is selected).",
            style="Muted.TLabel",
            wraplength=680,
        ).pack(anchor="w", pady=(0, 12))

        self.otr_audio_var = tk.StringVar()
        self.otr_art_var = tk.StringVar(value=str(ops.DEFAULT_TESTCARD))
        self.otr_title_var = tk.StringVar()
        self.otr_desc_var = tk.StringVar()
        self.otr_row_var = tk.StringVar(value="Old-Time Radio (otr)")

        ttk.Label(tab, text="Audio File (.mp3, .wav, .m4a, .aac, .flac)").pack(anchor="w")
        a_row = ttk.Frame(tab, style="Panel.TFrame")
        a_row.pack(fill="x", pady=(4, 8))
        ttk.Entry(a_row, textvariable=self.otr_audio_var).pack(side="left", fill="x", expand=True, padx=(0, 8))
        ttk.Button(a_row, text="Browse Audio...", command=self._browse_audio_file).pack(side="right")

        ttk.Label(tab, text="Cover Visual (JPG / PNG)").pack(anchor="w")
        i_row = ttk.Frame(tab, style="Panel.TFrame")
        i_row.pack(fill="x", pady=(4, 8))
        ttk.Entry(i_row, textvariable=self.otr_art_var).pack(side="left", fill="x", expand=True, padx=(0, 8))
        ttk.Button(i_row, text="Pick Image...", command=self._pick_otr_image).pack(side="right")

        art_row = ttk.Frame(tab, style="Panel.TFrame")
        art_row.pack(fill="x", pady=6)
        self.otr_preview_label = tk.Label(art_row, bg=BG_INPUT, width=224, height=126)
        self.otr_preview_label.pack(side="left", padx=(0, 14))
        self._update_otr_preview()

        fields = ttk.Frame(art_row, style="Panel.TFrame")
        fields.pack(side="left", fill="both", expand=True)
        ttk.Label(fields, text="Episode Title").pack(anchor="w")
        ttk.Entry(fields, textvariable=self.otr_title_var).pack(fill="x", pady=(3, 8))
        ttk.Label(fields, text="Description / Broadcast Notes").pack(anchor="w")
        ttk.Entry(fields, textvariable=self.otr_desc_var).pack(fill="x", pady=(3, 8))
        ttk.Label(fields, text="Target Row").pack(anchor="w")
        ttk.Combobox(
            fields,
            textvariable=self.otr_row_var,
            state="readonly",
            values=["Old-Time Radio (otr)", "Featured & Live (live)", "Video Art (art)", "App Demos (demos)"],
        ).pack(fill="x", pady=(3, 0))

        self.otr_build_btn = ttk.Button(tab, text="Build Radio Video & Add to Feed", style="Primary.TButton", command=self._submit_otr_build)
        self.otr_build_btn.pack(fill="x", pady=(14, 6))

        ttk.Label(
            tab,
            text="Public-store reminder: For public Roku Streaming Store distribution, confirm Old-Time Radio episodes are verified public-domain US broadcasts or original works.",
            style="Muted.TLabel",
            wraplength=680,
        ).pack(anchor="w")

    def _build_live_tab(self, tab: ttk.Frame) -> None:
        ttk.Label(tab, text="ON AIR LIVESTREAM SWITCH", style="Title.TLabel").pack(anchor="w", pady=(0, 8))
        ttk.Label(
            tab,
            text="Flip Channel 62 between ON DEMAND and ON AIR LIVE. When live is ON, your HLS (.m3u8) stream moves to the top of Featured & Live.",
            style="Muted.TLabel",
            wraplength=680,
        ).pack(anchor="w", pady=(0, 14))

        self.live_active_var = tk.BooleanVar(value=False)
        self.live_url_var = tk.StringVar()
        self.live_title_var = tk.StringVar()
        self.live_desc_var = tk.StringVar()

        ttk.Checkbutton(
            tab,
            text="CHANNEL 62 IS ON AIR LIVE NOW",
            variable=self.live_active_var,
        ).pack(anchor="w", pady=(0, 12))

        ttk.Label(tab, text="HLS Livestream URL (https://.../stream.m3u8)").pack(anchor="w")
        ttk.Entry(tab, textvariable=self.live_url_var).pack(fill="x", pady=(3, 10))

        ttk.Label(tab, text="Live Broadcast Title").pack(anchor="w")
        ttk.Entry(tab, textvariable=self.live_title_var).pack(fill="x", pady=(3, 10))

        ttk.Label(tab, text="Live Broadcast Description").pack(anchor="w")
        ttk.Entry(tab, textvariable=self.live_desc_var).pack(fill="x", pady=(3, 14))

        ttk.Button(tab, text="Save Live Switch to Feed", style="Primary.TButton", command=self._save_live_switch).pack(fill="x")

        ttk.Label(
            tab,
            text="Streaming tip: Push RTMP from OBS Studio to Owncast, MediaMTX, or Cloudflare Stream, paste the HTTPS .m3u8 URL above, save, and click Publish Feed in the next tab.",
            style="Muted.TLabel",
            wraplength=680,
        ).pack(anchor="w", pady=(12, 0))

    def _build_publish_tab(self, tab: ttk.Frame) -> None:
        ttk.Label(tab, text="PUBLISH FEED & DEPLOY TO ROKU", style="Title.TLabel").pack(anchor="w", pady=(0, 10))

        card1 = tk.Frame(tab, bg=BG_CARD, padx=14, pady=12, highlightbackground=ACCENT_YELLOW, highlightthickness=1)
        card1.pack(fill="x", pady=(0, 10))
        tk.Label(card1, text="1. Publish Feed Updates (GitHub Pages)", bg=BG_CARD, fg=ACCENT_YELLOW, font=("Segoe UI", 10, "bold")).pack(anchor="w")
        tk.Label(
            card1,
            text="Commits docs/feed.json + docs/media/ and pushes to GitHub main. Reopening Channel 62 on TV pulls the new lineup automatically.",
            bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9), wraplength=660, justify="left",
        ).pack(anchor="w", pady=(4, 8))
        ttk.Button(card1, text="Commit & Push Feed to GitHub Pages", style="Primary.TButton", command=self._publish_feed_async).pack(fill="x")

        card2 = tk.Frame(tab, bg=BG_CARD, padx=14, pady=12, highlightbackground=ACCENT_CYAN, highlightthickness=1)
        card2.pack(fill="x", pady=(0, 10))
        tk.Label(card2, text=f"2. Roku Hardware Deploy ({ops.load_roku_host()})", bg=BG_CARD, fg=ACCENT_CYAN, font=("Segoe UI", 10, "bold")).pack(anchor="w")
        tk.Label(
            card2,
            text="Runs BrighterScript lint + build and sideloads the channel app package to your Roku Express (only needed when app UI/code changes).",
            bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9), wraplength=660, justify="left",
        ).pack(anchor="w", pady=(4, 8))
        btn_bar = ttk.Frame(card2, style="Card.TFrame")
        btn_bar.pack(fill="x")
        ttk.Button(btn_bar, text="Deploy App to Roku", style="Cyan.TButton", command=self._deploy_roku_async).pack(side="left", expand=True, fill="x", padx=(0, 6))
        ttk.Button(btn_bar, text="Refresh Roku & Pages Status", command=self._refresh_statuses_async).pack(side="right", expand=True, fill="x", padx=(6, 0))

        card3 = tk.Frame(tab, bg=BG_CARD, padx=14, pady=12, highlightbackground="#483670", highlightthickness=1)
        card3.pack(fill="x")
        tk.Label(card3, text="Long-Term Hosting Strategy", bg=BG_CARD, fg=TEXT_LIGHT, font=("Segoe UI", 10, "bold")).pack(anchor="w")
        tk.Label(
            card3,
            text=(
                "• Now (GitHub Pages): Great for feed.json, privacy.html, and clips under ~45 MB.\n"
                "• Growing library: Move big OTR episodes / video art to Cloudflare R2 (10 GB free, $0 egress) and paste those URLs into Add Video / URL.\n"
                "• Live TV: Push OBS -> Owncast / MediaMTX / Cloudflare Stream and paste the .m3u8 URL in ON AIR Live."
            ),
            bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9), wraplength=660, justify="left",
        ).pack(anchor="w", pady=(4, 8))
        ttk.Button(card3, text="Open Full Hosting Strategy Doc", command=self._open_hosting_doc).pack(anchor="w")

    # ---- Lineup & Preview Actions ----

    def _current_row(self) -> dict | None:
        rid = self.selected_row_id.get()
        return next((r for r in self.feed.get("rows", []) if r.get("id") == rid), None)

    def _on_row_changed(self) -> None:
        self.selected_item_index = None
        self._refresh_lineup()

    def _refresh_lineup(self, select_idx: int | None = None) -> None:
        self.item_listbox.delete(0, "end")
        row = self._current_row()
        if not row:
            return
        items = row.get("items", [])
        for item in items:
            badge = "LIVE" if item.get("isLive") else (item.get("durationLabel") or "VOD")
            self.item_listbox.insert("end", f"[{badge}]  {item.get('title', 'Untitled')}")

        live_active = bool(self.feed.get("channel", {}).get("liveActive"))
        if live_active:
            self.live_pill.configure(text=" ON AIR • LIVE ", bg=ACCENT_RED, fg=TEXT_LIGHT)
        else:
            self.live_pill.configure(text=" ON DEMAND ", bg=BG_CARD, fg=ACCENT_YELLOW)

        if items:
            idx = select_idx if (select_idx is not None and 0 <= select_idx < len(items)) else 0
            self.item_listbox.selection_set(idx)
            self.selected_item_index = idx
            self._populate_selected_preview(items[idx])
        else:
            self.selected_item_index = None
            self.edit_title_var.set("")
            self.edit_desc_var.set("")
            self.edit_url_var.set("")
            self.preview_img_label.configure(image="", text="Row is empty")

    def _on_item_selected(self, _event: object) -> None:
        sel = self.item_listbox.curselection()
        if not sel:
            return
        idx = int(sel[0])
        row = self._current_row()
        if not row or idx >= len(row.get("items", [])):
            return
        self.selected_item_index = idx
        self._populate_selected_preview(row["items"][idx])

    def _populate_selected_preview(self, item: dict) -> None:
        self.edit_title_var.set(item.get("title", ""))
        self.edit_desc_var.set(item.get("description", ""))
        self.edit_url_var.set(item.get("streamUrl", ""))
        self._load_poster_preview(item.get("posterUrl", ""))

    def _load_poster_preview(self, poster_url: str) -> None:
        local_path = self._resolve_local_poster(poster_url)
        if local_path and local_path.exists():
            self._show_preview_image(Image.open(local_path))
            return

        if poster_url.startswith("https://") or poster_url.startswith("http://"):
            self.preview_img_label.configure(image="", text="Loading thumbnail...")

            def fetch_img() -> None:
                try:
                    with urllib.request.urlopen(poster_url, timeout=4) as resp:
                        raw = resp.read()
                    img = Image.open(io.BytesIO(raw))
                    self.ui_queue.put(("preview", img))
                except Exception:
                    self.ui_queue.put(("preview_text", "Preview unavailable"))

            threading.Thread(target=fetch_img, daemon=True).start()
            return

        self.preview_img_label.configure(image="", text="No thumbnail")

    def _resolve_local_poster(self, poster_url: str) -> Path | None:
        if poster_url.startswith("pkg:/"):
            return ops.ROOT_DIR / "src" / poster_url.removeprefix("pkg:/")
        if poster_url.startswith(f"{ops.PAGES_BASE}/"):
            rel = poster_url.removeprefix(f"{ops.PAGES_BASE}/")
            return ops.DOCS_DIR / rel
        return None

    def _show_preview_image(self, img: Image.Image) -> None:
        fitted = ImageOps.fit(img.convert("RGB"), (256, 144), method=Image.Resampling.LANCZOS)
        self.preview_photo = ImageTk.PhotoImage(fitted)
        self.preview_img_label.configure(image=self.preview_photo, text="")

    def _move_selected(self, delta: int) -> None:
        row = self._current_row()
        if not row or self.selected_item_index is None:
            return
        items = row.get("items", [])
        idx = self.selected_item_index
        new_idx = idx + delta
        if not (0 <= new_idx < len(items)):
            return
        items[idx], items[new_idx] = items[new_idx], items[idx]
        ops.save_feed(self.feed)
        self._refresh_lineup(select_idx=new_idx)
        self._log(f"Moved item in {row.get('title')} to position {new_idx + 1}.")

    def _remove_selected(self) -> None:
        row = self._current_row()
        if not row or self.selected_item_index is None:
            return
        items = row.get("items", [])
        idx = self.selected_item_index
        target = items[idx]
        if not messagebox.askyesno("Remove Item", f"Remove \"{target.get('title')}\" from feed.json?"):
            return
        items.pop(idx)
        ops.save_feed(self.feed)
        self._refresh_lineup(select_idx=min(idx, len(items) - 1) if items else None)
        self._log(f"Removed {target.get('id')} from {row.get('id')}.")

    def _save_selected_edits(self) -> None:
        row = self._current_row()
        if not row or self.selected_item_index is None:
            return
        item = row["items"][self.selected_item_index]
        item["title"] = self.edit_title_var.get().strip() or item["title"]
        item["description"] = self.edit_desc_var.get().strip()
        item["streamUrl"] = self.edit_url_var.get().strip() or item["streamUrl"]
        item["streamFormat"] = "hls" if ".m3u8" in item["streamUrl"] else "mp4"
        ops.save_feed(self.feed)
        self._refresh_lineup(select_idx=self.selected_item_index)
        self._log(f"Saved edits for {item.get('id')}.")

    def _refresh_storage_gauge(self) -> None:
        count, mb = ops.get_docs_media_stats()
        self.storage_label.configure(text=f"docs/media: {count} file(s), {mb:.1f} MB / 500 MB soft budget")
        self.storage_bar.configure(value=min(500, mb))

    # ---- Add Video / OTR / Live Actions ----

    def _toggle_add_mode(self) -> None:
        if self.add_mode.get() == "file":
            self.add_url_box.pack_forget()
            self.add_file_box.pack(fill="x", pady=(0, 8), before=self.add_submit_btn.master.winfo_children()[2])
            self.add_submit_btn.configure(text="Encode & Add to Channel 62 Feed")
        else:
            self.add_file_box.pack_forget()
            self.add_url_box.pack(fill="x", pady=(0, 8), before=self.add_submit_btn.master.winfo_children()[2])
            self.add_submit_btn.configure(text="Add Stream URL to Channel 62 Feed")

    def _browse_video_file(self) -> None:
        chosen = filedialog.askopenfilename(
            title="Choose Video File",
            filetypes=[("Video files", "*.mp4 *.mov *.mkv *.webm *.avi *.m4v"), ("All files", "*.*")],
        )
        if not chosen:
            return
        self.add_file_var.set(chosen)
        path_obj = Path(chosen)
        if not self.add_title_var.get().strip():
            self.add_title_var.set(path_obj.stem)
        try:
            dur = ops.probe_duration_seconds(path_obj)
            self.add_duration_var.set(ops.format_duration(dur))
        except Exception:
            pass

    def _pick_image(self, target_var: tk.StringVar) -> None:
        chosen = filedialog.askopenfilename(
            title="Choose Poster Image",
            filetypes=[("Images", "*.jpg *.jpeg *.png *.webp"), ("All files", "*.*")],
        )
        if chosen:
            target_var.set(chosen)

    def _browse_audio_file(self) -> None:
        chosen = filedialog.askopenfilename(
            title="Choose Old-Time Radio Audio",
            filetypes=[("Audio files", "*.mp3 *.wav *.m4a *.aac *.flac *.ogg"), ("All files", "*.*")],
        )
        if chosen:
            self.otr_audio_var.set(chosen)
            if not self.otr_title_var.get().strip():
                self.otr_title_var.set(Path(chosen).stem)

    def _pick_otr_image(self) -> None:
        self._pick_image(self.otr_art_var)
        self._update_otr_preview()

    def _update_otr_preview(self) -> None:
        art_path = Path(self.otr_art_var.get().strip() or str(ops.DEFAULT_TESTCARD))
        if art_path.exists():
            try:
                img = ImageOps.fit(Image.open(art_path).convert("RGB"), (224, 126), method=Image.Resampling.LANCZOS)
                self.otr_art_photo = ImageTk.PhotoImage(img)
                self.otr_preview_label.configure(image=self.otr_art_photo, text="")
                return
            except Exception:
                pass
        self.otr_preview_label.configure(image="", text="Default Test Card")

    def _extract_row_id(self, display_val: str) -> str:
        if "(" in display_val and display_val.endswith(")"):
            return display_val.rsplit("(", 1)[1][:-1]
        return "art"

    def _submit_add_video(self) -> None:
        if self.worker_busy:
            return
        mode = self.add_mode.get()
        row_id = self._extract_row_id(self.add_row_var.get())
        title = self.add_title_var.get().strip()
        desc = self.add_desc_var.get().strip()
        poster_arg = self.add_poster_var.get().strip()

        if mode == "url":
            url = self.add_url_var.get().strip()
            if not url:
                messagebox.showerror("Missing URL", "Paste a direct HTTPS .mp4 or .m3u8 URL.")
                return
            title = title or "Stream Item"
            slug = ops.slugify(title)
            is_hls = ".m3u8" in url
            poster_url = poster_arg or f"pkg:/images/poster_{row_id}.jpg"
            item = {
                "id": slug,
                "title": title,
                "category": ROW_LABELS.get(row_id, "CHANNEL 62").upper(),
                "description": desc or f"{title} on Channel 62.",
                "mediaType": "live" if is_hls else "short-form",
                "streamFormat": "hls" if is_hls else "mp4",
                "streamUrl": url,
                "posterUrl": poster_url,
                "durationLabel": self.add_duration_var.get().strip() or ("HLS" if is_hls else "VOD"),
                "isLive": False,
            }
            ops.upsert_feed_item(self.feed, row_id, item, prepend=True)
            ops.save_feed(self.feed)
            self.selected_row_id.set(row_id)
            self._refresh_lineup(select_idx=0)
            self._log(f"Added external stream {slug} to {row_id}.")
            return

        src_path = Path(self.add_file_var.get().strip())
        if not src_path.exists():
            messagebox.showerror("Missing File", "Select a valid local video file first.")
            return
        title = title or src_path.stem
        slug = ops.slugify(title)
        custom_poster = Path(poster_arg) if poster_arg else None

        def work() -> None:
            stream_url, poster_url, dur_label, size_mb = ops.encode_video_to_docs(src_path, slug, self._log, custom_poster)
            item = {
                "id": slug,
                "title": title,
                "category": ROW_LABELS.get(row_id, "CHANNEL 62").upper(),
                "description": desc or f"{title} on Channel 62.",
                "mediaType": "short-form",
                "streamFormat": "mp4",
                "streamUrl": stream_url,
                "posterUrl": poster_url,
                "durationLabel": dur_label,
                "isLive": False,
            }
            ops.upsert_feed_item(self.feed, row_id, item, prepend=True)
            ops.save_feed(self.feed)
            self.ui_queue.put(("after_media_add", row_id, size_mb))

        self._run_worker(f"Encoding {src_path.name}...", work)

    def _submit_otr_build(self) -> None:
        if self.worker_busy:
            return
        audio_path = Path(self.otr_audio_var.get().strip())
        if not audio_path.exists():
            messagebox.showerror("Missing Audio", "Choose an audio file (.mp3, .wav, .m4a, etc.).")
            return
        art_text = self.otr_art_var.get().strip()
        art_path = Path(art_text) if art_text else ops.DEFAULT_TESTCARD
        title = self.otr_title_var.get().strip() or audio_path.stem
        desc = self.otr_desc_var.get().strip() or f"{title} — Old-Time Radio broadcast on Channel 62."
        row_id = self._extract_row_id(self.otr_row_var.get())
        slug = ops.slugify(title)

        def work() -> None:
            stream_url, poster_url, dur_label, size_mb = ops.build_audio_plus_art_mp4(audio_path, slug, self._log, art_path)
            item = {
                "id": slug,
                "title": title,
                "category": "OLD-TIME RADIO" if row_id == "otr" else ROW_LABELS.get(row_id, "CHANNEL 62").upper(),
                "description": desc,
                "mediaType": "episode" if row_id == "otr" else "short-form",
                "streamFormat": "mp4",
                "streamUrl": stream_url,
                "posterUrl": poster_url,
                "durationLabel": dur_label,
                "isLive": False,
            }
            ops.upsert_feed_item(self.feed, row_id, item, prepend=True)
            ops.save_feed(self.feed)
            self.ui_queue.put(("after_media_add", row_id, size_mb))

        self._run_worker(f"Building {audio_path.name}...", work)

    def _load_live_tab_from_feed(self) -> None:
        self.live_active_var.set(bool(self.feed.get("channel", {}).get("liveActive")))
        live_row = next((r for r in self.feed.get("rows", []) if r.get("id") == "live"), None)
        if not live_row:
            return
        slot = next((it for it in live_row.get("items", []) if it.get("id") == "ch62-live-slot"), None)
        if slot:
            self.live_title_var.set(slot.get("title", "Studio Livestream Slot"))
            self.live_desc_var.set(slot.get("description", ""))
            saved = slot.get("savedLiveUrl") or (slot.get("streamUrl") if ".m3u8" in slot.get("streamUrl", "") else "")
            self.live_url_var.set(saved)

    def _save_live_switch(self) -> None:
        live_active = self.live_active_var.get()
        hls_url = self.live_url_var.get().strip()
        if live_active and not hls_url:
            messagebox.showerror("Missing Stream URL", "Paste an HTTPS HLS (.m3u8) URL before going ON AIR LIVE.")
            return
        ops.update_live_channel_config(
            self.feed,
            live_active,
            hls_url,
            self.live_title_var.get(),
            self.live_desc_var.get(),
        )
        ops.save_feed(self.feed)
        self.selected_row_id.set("live")
        self._refresh_lineup(select_idx=0)
        self._log(f"Live switch updated -> {'ON AIR LIVE' if live_active else 'ON DEMAND (Standby)'}.")

    # ---- Publish / Roku / Background Worker ----

    def _publish_feed_async(self) -> None:
        def work() -> None:
            ops.publish_docs_to_github("Update Channel 62 feed from Studio", self._log)
            self.ui_queue.put(("refresh_status",))

        self._run_worker("Publishing to GitHub Pages...", work)

    def _deploy_roku_async(self) -> None:
        def work() -> None:
            ops.deploy_to_roku(self._log)
            self.ui_queue.put(("refresh_status",))

        self._run_worker("Deploying to Roku...", work)

    def _refresh_statuses_async(self) -> None:
        def check() -> None:
            roku_info = ops.query_roku_status(ops.load_roku_host())
            pages_code, pages_msg = ops.check_pages_feed()
            self.ui_queue.put(("status_result", roku_info, pages_code, pages_msg))

        threading.Thread(target=check, daemon=True).start()

    def _open_hosting_doc(self) -> None:
        doc_path = ops.DOCS_DIR / "HOSTING_STRATEGY.md"
        if sys.platform == "win32" and doc_path.exists():
            os.startfile(str(doc_path))

    def _run_worker(self, status_text: str, fn: object) -> None:
        if self.worker_busy:
            return
        self.worker_busy = True
        self.busy_label.configure(text=status_text, fg=ACCENT_YELLOW)

        def runner() -> None:
            try:
                fn()
            except Exception as exc:
                self._log(f"ERROR: {exc}")
                self.ui_queue.put(("error", str(exc)))
            finally:
                self.ui_queue.put(("worker_done",))

        threading.Thread(target=runner, daemon=True).start()

    def _log(self, msg: str) -> None:
        self.log_queue.put(msg)

    def _poll_queues(self) -> None:
        while not self.log_queue.empty():
            line = self.log_queue.get_nowait()
            self.log_text.configure(state="normal")
            self.log_text.insert("end", f"{line}\n")
            self.log_text.see("end")
            self.log_text.configure(state="disabled")

        while not self.ui_queue.empty():
            event = self.ui_queue.get_nowait()
            kind = event[0]
            if kind == "preview":
                self._show_preview_image(event[1])
            elif kind == "preview_text":
                self.preview_img_label.configure(image="", text=event[1])
            elif kind == "after_media_add":
                row_id, size_mb = event[1], event[2]
                self.selected_row_id.set(row_id)
                self._refresh_lineup(select_idx=0)
                self._refresh_storage_gauge()
                if size_mb > ops.GITHUB_HARD_FILE_MB:
                    messagebox.showwarning(
                        "File Exceeds GitHub 100 MB Limit",
                        f"Encoded file is {size_mb:.1f} MB — GitHub blocks files >100 MB. Host this file on Cloudflare R2 and paste the URL instead.",
                    )
                elif size_mb > ops.GITHUB_SOFT_FILE_MB:
                    messagebox.showinfo(
                        "Large File Note",
                        f"Encoded file is {size_mb:.1f} MB (GitHub warns past 50 MB). Consider Cloudflare R2 as your library grows.",
                    )
                self._log(f"Added item to {row_id} ({size_mb:.1f} MB).")
            elif kind == "refresh_status":
                self._refresh_statuses_async()
            elif kind == "status_result":
                roku_info, pages_code, pages_msg = event[1], event[2], event[3]
                if roku_info.get("reachable") == "yes":
                    self.roku_pill.configure(
                        text=f" ROKU: {roku_info.get('activeApp')} ",
                        bg=BG_CARD,
                        fg=ACCENT_GREEN,
                    )
                else:
                    self.roku_pill.configure(text=" ROKU: offline ", bg=BG_CARD, fg=ACCENT_RED)
                if pages_code == 200:
                    self.pages_pill.configure(text=f" FEED: {pages_msg} ", bg=BG_CARD, fg=ACCENT_CYAN)
                else:
                    self.pages_pill.configure(text=" FEED: error ", bg=BG_CARD, fg=ACCENT_RED)
            elif kind == "error":
                messagebox.showerror("Channel 62 Studio", event[1])
            elif kind == "worker_done":
                self.worker_busy = False
                self.busy_label.configure(text="Idle", fg=TEXT_MUTED)

        self.root.after(100, self._poll_queues)


def main() -> None:
    enable_hidpi()
    root = tk.Tk()
    Channel62StudioApp(root)
    root.mainloop()


if __name__ == "__main__":
    main()
