"""Channel 62 1/2 Studio — Desktop manager for nested Roku sections, Bunny Stream uploads, OTR, and deploy."""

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
from tkinter import filedialog, messagebox, simpledialog, ttk
from PIL import Image, ImageOps, ImageTk

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import media_ops as ops  # noqa: E402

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


def enable_hidpi() -> None:
    if sys.platform == "win32":
        try:
            ctypes.windll.shcore.SetProcessDpiAwareness(1)
        except Exception:
            pass


class Channel62StudioApp:
    def __init__(self, root: tk.Tk) -> None:
        self.root = root
        self.root.title("Channel 62 1/2 Studio")
        # Text grows with the Windows display scale, so the window has to grow with it.
        self.scale = max(1.0, self.root.winfo_fpixels("1i") / 96)
        max_w, max_h = self.root.winfo_screenwidth() - 40, self.root.winfo_screenheight() - 120
        self.root.geometry(f"{min(self._px(1280), max_w)}x{min(self._px(900), max_h)}+20+20")
        self.root.minsize(min(self._px(1080), max_w), min(self._px(720), max_h))
        self.root.configure(bg=BG_DARK)
        # Studio runs without a console, so an error nobody shows would go unnoticed.
        self.root.report_callback_exception = self._show_callback_error

        self.log_queue: queue.Queue[str] = queue.Queue()
        self.ui_queue: queue.Queue[object] = queue.Queue()
        self.worker_busy = False
        self.feed: dict = ops.load_feed()
        self.selected_section_id = tk.StringVar()
        self.selected_row_id = tk.StringVar()
        self.selected_item_index: int | None = None
        self._target_map: dict[str, tuple[str, str, str]] = {}
        self.add_captions_chosen: dict[str, Path] = {}
        self.preview_photo: ImageTk.PhotoImage | None = None
        self.otr_art_photo: ImageTk.PhotoImage | None = None
        self.icon_photo: ImageTk.PhotoImage | None = None

        sections = ops.list_sections(self.feed)
        if sections:
            self.selected_section_id.set(sections[0]["id"])
            rows = sections[0].get("rows", [])
            if rows:
                self.selected_row_id.set(rows[0]["id"])

        self._set_window_icon()
        self._configure_styles()
        self._build_layout()
        self._sync_row_dropdown()
        self._refresh_lineup()
        self._load_live_tab_from_feed()
        self._refresh_storage_gauge()
        self._refresh_statuses_async()

        self.root.after(100, self._poll_queues)

    def _px(self, size: int) -> int:
        return int(size * self.scale)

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
        style.configure("Budget.Horizontal.TProgressbar", troughcolor=BG_INPUT, background=ACCENT_CYAN, thickness=12)

    def _build_layout(self) -> None:
        strip = tk.Canvas(self.root, height=8, highlightthickness=0, bd=0, bg=BG_DARK)
        strip.pack(fill="x")
        strip.bind("<Configure>", lambda e: self._draw_smpte(strip, e.width))

        header = tk.Frame(self.root, bg=BG_PANEL, padx=16, pady=10, highlightbackground=ACCENT_CYAN, highlightthickness=1)
        header.pack(fill="x", padx=12, pady=(8, 6))

        tk.Label(
            header,
            text=" CH 62 1/2 STUDIO ",
            bg=ACCENT_YELLOW,
            fg="#16161E",
            font=("Segoe UI", 13, "bold"),
            padx=8,
            pady=4,
        ).pack(side="left")

        tk.Label(
            header,
            text="Lineup, Radio Maker & TV Sync",
            bg=BG_PANEL,
            fg=TEXT_MUTED,
            font=("Segoe UI", 10),
        ).pack(side="left", padx=(12, 12))

        self.live_pill = tk.Label(header, text=" ON DEMAND ", bg=BG_CARD, fg=ACCENT_YELLOW, font=("Segoe UI", 9, "bold"), padx=8, pady=4)
        self.live_pill.pack(side="right", padx=(6, 0))

        self.roku_pill = tk.Label(header, text=" ROKU: checking... ", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9, "bold"), padx=8, pady=4)
        self.roku_pill.pack(side="right", padx=(6, 0))

        self.pages_pill = tk.Label(header, text=" FEED: checking... ", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9, "bold"), padx=8, pady=4)
        self.pages_pill.pack(side="right", padx=(6, 0))

        main_pane = tk.PanedWindow(self.root, orient="horizontal", bg=BG_DARK, sashwidth=6, sashrelief="flat")
        main_pane.pack(fill="both", expand=True, padx=12, pady=4)

        left_panel = tk.Frame(main_pane, bg=BG_PANEL, padx=12, pady=12, highlightbackground="#483670", highlightthickness=1)
        right_panel = tk.Frame(main_pane, bg=BG_DARK)
        main_pane.add(left_panel, minsize=self._px(400), width=self._px(450))
        main_pane.add(right_panel, minsize=self._px(560))

        self._build_left_lineup(left_panel)
        self._build_right_tabs(right_panel)

        log_frame = tk.Frame(self.root, bg=BG_PANEL, padx=12, pady=8, highlightbackground="#483670", highlightthickness=1)
        # Placed before the main area, or a tall tab would push the log off the window.
        log_frame.pack(side="bottom", fill="x", padx=12, pady=(4, 10), before=main_pane)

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
        tk.Label(parent, text="CHANNEL LINEUP", bg=BG_PANEL, fg=ACCENT_YELLOW, font=("Segoe UI", 10, "bold")).pack(anchor="w")

        sec_bar = tk.Frame(parent, bg=BG_PANEL)
        sec_bar.pack(fill="x", pady=(8, 6))
        for col in range(3):
            sec_bar.columnconfigure(col, weight=1, uniform="sections")
        for idx, sec in enumerate(ops.list_sections(self.feed)):
            short = sec["title"].replace("Radio Playlists", "Radio").replace("Featured & Live", "Featured").replace("Video Art", "Film & Art")
            btn = tk.Radiobutton(
                sec_bar,
                text=short,
                variable=self.selected_section_id,
                value=sec["id"],
                indicatoron=False,
                command=self._on_section_changed,
                bg=BG_CARD,
                fg=TEXT_LIGHT,
                selectcolor=ACCENT_CYAN,
                activebackground="#3D2A66",
                font=("Segoe UI", 8, "bold"),
                padx=6,
                pady=4,
                relief="flat",
            )
            btn.grid(row=idx // 3, column=idx % 3, sticky="ew", padx=2, pady=2)

        row_pick = tk.Frame(parent, bg=BG_PANEL)
        row_pick.pack(fill="x", pady=(0, 6))
        self.row_combo = ttk.Combobox(row_pick, state="readonly")
        self.row_combo.pack(side="left", fill="x", expand=True, padx=(0, 6))
        self.row_combo.bind("<<ComboboxSelected>>", self._on_row_combo_selected)
        ttk.Button(row_pick, text="+ Playlist", command=self._add_playlist_row).pack(side="right")

        list_wrap = tk.Frame(parent, bg=BG_INPUT, highlightbackground="#483670", highlightthickness=1)
        list_wrap.pack(fill="both", expand=True, pady=(2, 6))
        self.item_listbox = tk.Listbox(
            list_wrap,
            bg=BG_INPUT,
            fg=TEXT_LIGHT,
            selectbackground=ACCENT_YELLOW,
            selectforeground="#16161E",
            font=("Segoe UI", 9),
            activestyle="none",
            relief="flat",
            height=7,
        )
        self.item_listbox.pack(fill="both", expand=True, padx=4, pady=4)
        self.item_listbox.bind("<<ListboxSelect>>", self._on_item_selected)

        btn_row = tk.Frame(parent, bg=BG_PANEL)
        btn_row.pack(fill="x", pady=(0, 8))
        ttk.Button(btn_row, text="Move Up", command=lambda: self._move_selected(-1)).pack(side="left", expand=True, fill="x", padx=(0, 3))
        ttk.Button(btn_row, text="Move Down", command=lambda: self._move_selected(1)).pack(side="left", expand=True, fill="x", padx=3)
        ttk.Button(btn_row, text="Remove", command=self._remove_selected).pack(side="left", expand=True, fill="x", padx=(3, 0))

        preview_card = tk.Frame(parent, bg=BG_CARD, padx=10, pady=8, highlightbackground=ACCENT_CYAN, highlightthickness=1)
        preview_card.pack(fill="x", pady=(2, 8))

        self.preview_img_label = tk.Label(preview_card, bg=BG_INPUT, width=256, height=136, text="Select an item", fg=TEXT_MUTED)
        self.preview_img_label.pack(pady=(0, 6))

        self.edit_title_var = tk.StringVar()
        self.edit_desc_var = tk.StringVar()
        self.edit_url_var = tk.StringVar()

        tk.Label(preview_card, text="Title", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 8, "bold")).pack(anchor="w")
        ttk.Entry(preview_card, textvariable=self.edit_title_var).pack(fill="x", pady=(2, 4))

        tk.Label(preview_card, text="Description", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 8, "bold")).pack(anchor="w")
        ttk.Entry(preview_card, textvariable=self.edit_desc_var).pack(fill="x", pady=(2, 4))

        tk.Label(preview_card, text="Stream URL", bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 8, "bold")).pack(anchor="w")
        ttk.Entry(preview_card, textvariable=self.edit_url_var).pack(fill="x", pady=(2, 6))

        card_btns = tk.Frame(preview_card, bg=BG_CARD)
        card_btns.pack(fill="x")
        ttk.Button(card_btns, text="Save Item Changes", style="Cyan.TButton", command=self._save_selected_edits).pack(side="left", expand=True, fill="x", padx=(0, 3))
        self.captions_btn = ttk.Button(card_btns, text="Add Captions...", command=self._add_captions_to_selected)
        self.captions_btn.pack(side="left", expand=True, fill="x", padx=(3, 0))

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

        self.notebook.add(tab_add, text="  Add Video  ")
        self.notebook.add(tab_otr, text="  Audio + Art  ")
        self.notebook.add(tab_live, text="  Go Live  ")
        self.notebook.add(tab_publish, text="  Publish to TV  ")

        self._build_add_tab(tab_add)
        self._build_otr_tab(tab_otr)
        self._build_live_tab(tab_live)
        self._build_publish_tab(tab_publish)

    def _build_add_tab(self, tab: ttk.Frame) -> None:
        ttk.Label(tab, text="ADD A VIDEO TO CHANNEL 62 1/2", style="Title.TLabel").pack(anchor="w", pady=(0, 8))

        self.add_mode = tk.StringVar(value="bunny")
        mode_row = ttk.Frame(tab, style="Panel.TFrame")
        mode_row.pack(fill="x", pady=(0, 10))
        modes = [
            ("Video File on PC", "bunny"),
            ("YouTube Link", "youtube"),
            ("Web Stream URL", "url"),
            ("Small Clip (Repo <45 MB)", "github"),
        ]
        for idx, (label, val) in enumerate(modes):
            tk.Radiobutton(
                mode_row,
                text=label,
                variable=self.add_mode,
                value=val,
                command=self._toggle_add_mode,
                bg=BG_PANEL,
                fg=TEXT_LIGHT,
                selectcolor=BG_CARD,
                activebackground=BG_PANEL,
            ).grid(row=idx // 2, column=idx % 2, sticky="w", padx=(0, 14), pady=2)

        self.add_file_var = tk.StringVar()
        self.add_url_var = tk.StringVar()
        self.add_title_var = tk.StringVar()
        self.add_desc_var = tk.StringVar()
        self.add_lang_var = tk.StringVar(value="English")
        self.add_duration_var = tk.StringVar()
        self.add_target_var = tk.StringVar()

        self.add_file_box = ttk.Frame(tab, style="Panel.TFrame")
        self.add_file_box.pack(fill="x", pady=(0, 8))
        ttk.Label(self.add_file_box, text="Local Video File (.mp4, .mov, .mkv, .webm)").pack(anchor="w")
        f_row = ttk.Frame(self.add_file_box, style="Panel.TFrame")
        f_row.pack(fill="x", pady=4)
        ttk.Entry(f_row, textvariable=self.add_file_var).pack(side="left", fill="x", expand=True, padx=(0, 8))
        ttk.Button(f_row, text="Browse...", command=self._browse_video_file).pack(side="right")

        self.add_url_box = ttk.Frame(tab, style="Panel.TFrame")
        ttk.Label(self.add_url_box, text="YouTube or Direct HTTPS Stream URL (.mp4 / .m3u8)").pack(anchor="w")
        ttk.Entry(self.add_url_box, textvariable=self.add_url_var).pack(fill="x", pady=4)

        self.add_meta_anchor = ttk.Frame(tab, style="Panel.TFrame")
        self.add_meta_anchor.pack(fill="x")

        meta_grid = ttk.Frame(self.add_meta_anchor, style="Panel.TFrame")
        meta_grid.pack(fill="x", pady=4)
        meta_grid.columnconfigure(0, weight=3)
        meta_grid.columnconfigure(1, weight=1)
        meta_grid.columnconfigure(2, weight=1)

        ttk.Label(meta_grid, text="Destination Section / Playlist").grid(row=0, column=0, sticky="w")
        ttk.Label(meta_grid, text="Language").grid(row=0, column=1, sticky="w", padx=(8, 0))
        ttk.Label(meta_grid, text="Duration").grid(row=0, column=2, sticky="w", padx=(8, 0))

        self.add_target_combo = ttk.Combobox(meta_grid, textvariable=self.add_target_var, state="readonly")
        self.add_target_combo.grid(row=1, column=0, sticky="ew", pady=(3, 8))
        ttk.Combobox(
            meta_grid,
            textvariable=self.add_lang_var,
            values=["English", "Français", "Español", "Italiano", "Português", "Mandarin", "Japanese", "Punjabi", "Hindi", "Visual"],
        ).grid(row=1, column=1, sticky="ew", padx=(8, 0), pady=(3, 8))
        ttk.Entry(meta_grid, textvariable=self.add_duration_var).grid(row=1, column=2, sticky="ew", padx=(8, 0), pady=(3, 8))

        ttk.Label(self.add_meta_anchor, text="Title").pack(anchor="w")
        ttk.Entry(self.add_meta_anchor, textvariable=self.add_title_var).pack(fill="x", pady=(3, 8))

        ttk.Label(self.add_meta_anchor, text="Description").pack(anchor="w")
        ttk.Entry(self.add_meta_anchor, textvariable=self.add_desc_var).pack(fill="x", pady=(3, 8))

        cap_row = ttk.Frame(self.add_meta_anchor, style="Panel.TFrame")
        cap_row.pack(fill="x", pady=(0, 14))
        ttk.Button(cap_row, text="Choose Captions (.srt)...", command=self._choose_add_captions).pack(side="left")
        self.add_captions_label = ttk.Label(cap_row, text="No captions (optional)", style="Muted.TLabel")
        self.add_captions_label.pack(side="left", padx=(10, 0))

        self.add_submit_btn = ttk.Button(
            self.add_meta_anchor,
            text="Upload Video & Add to Lineup",
            style="Primary.TButton",
            command=self._submit_add_video,
        )
        self.add_submit_btn.pack(fill="x")

        self._refresh_target_dropdowns()

    def _build_otr_tab(self, tab: ttk.Frame) -> None:
        ttk.Label(tab, text="TURN AUDIO + COVER ART INTO A TV VIDEO", style="Title.TLabel").pack(anchor="w", pady=(0, 8))
        ttk.Label(
            tab,
            text="Pick any audio file and cover image — Studio builds a crisp 720p TV video and adds it straight to your lineup.",
            style="Muted.TLabel",
            wraplength=680,
        ).pack(anchor="w", pady=(0, 12))

        self.otr_audio_var = tk.StringVar()
        self.otr_art_var = tk.StringVar(value=str(ops.DEFAULT_TESTCARD))
        self.otr_title_var = tk.StringVar()
        self.otr_desc_var = tk.StringVar()
        self.otr_lang_var = tk.StringVar(value="English")
        self.otr_target_var = tk.StringVar()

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
        ttk.Entry(fields, textvariable=self.otr_title_var).pack(fill="x", pady=(3, 6))
        ttk.Label(fields, text="Description").pack(anchor="w")
        ttk.Entry(fields, textvariable=self.otr_desc_var).pack(fill="x", pady=(3, 6))
        ttk.Label(fields, text="Destination Playlist & Language").pack(anchor="w")
        sub = ttk.Frame(fields, style="Panel.TFrame")
        sub.pack(fill="x", pady=(3, 0))
        self.otr_target_combo = ttk.Combobox(sub, textvariable=self.otr_target_var, state="readonly")
        self.otr_target_combo.pack(side="left", fill="x", expand=True, padx=(0, 6))
        ttk.Combobox(
            sub,
            textvariable=self.otr_lang_var,
            width=12,
            values=["English", "Français", "Español", "Italiano", "Português", "Mandarin", "Japanese", "Punjabi", "Hindi"],
        ).pack(side="right")

        self._refresh_target_dropdowns()

        ttk.Button(
            tab,
            text="Create Video & Add to Lineup",
            style="Primary.TButton",
            command=self._submit_otr_build,
        ).pack(fill="x", pady=(14, 6))

    def _build_live_tab(self, tab: ttk.Frame) -> None:
        ttk.Label(tab, text="GO LIVE ON CHANNEL 62 1/2", style="Title.TLabel").pack(anchor="w", pady=(0, 8))
        ttk.Label(
            tab,
            text="Switch Channel 62 1/2 between On Demand and ON AIR Live. When ON AIR is enabled, viewers see your live stream first in Featured.",
            style="Muted.TLabel",
            wraplength=680,
        ).pack(anchor="w", pady=(0, 14))

        self.live_active_var = tk.BooleanVar(value=False)
        self.live_url_var = tk.StringVar()
        self.live_title_var = tk.StringVar()
        self.live_desc_var = tk.StringVar()

        ttk.Checkbutton(tab, text="CHANNEL 62 1/2 IS ON AIR LIVE NOW", variable=self.live_active_var).pack(anchor="w", pady=(0, 12))

        ttk.Label(tab, text="HLS Livestream URL (https://.../stream.m3u8)").pack(anchor="w")
        ttk.Entry(tab, textvariable=self.live_url_var).pack(fill="x", pady=(3, 10))

        ttk.Label(tab, text="Live Broadcast Title").pack(anchor="w")
        ttk.Entry(tab, textvariable=self.live_title_var).pack(fill="x", pady=(3, 10))

        ttk.Label(tab, text="Live Broadcast Description").pack(anchor="w")
        ttk.Entry(tab, textvariable=self.live_desc_var).pack(fill="x", pady=(3, 14))

        ttk.Button(tab, text="Save Live Switch to Feed", style="Primary.TButton", command=self._save_live_switch).pack(fill="x")

        ttk.Label(
            tab,
            text="Tip: Push OBS RTMP to Owncast, MediaMTX, or Cloudflare Stream, paste the .m3u8 link above, save, and Publish Feed.",
            style="Muted.TLabel",
            wraplength=680,
        ).pack(anchor="w", pady=(12, 0))

    def _build_publish_tab(self, tab: ttk.Frame) -> None:
        ttk.Label(tab, text="PUBLISH UPDATES & SYNC TO ROKU", style="Title.TLabel").pack(anchor="w", pady=(0, 10))

        card1 = tk.Frame(tab, bg=BG_CARD, padx=14, pady=12, highlightbackground=ACCENT_YELLOW, highlightthickness=1)
        card1.pack(fill="x", pady=(0, 10))
        tk.Label(card1, text="1. Publish Lineup Updates to Every TV", bg=BG_CARD, fg=ACCENT_YELLOW, font=("Segoe UI", 10, "bold")).pack(anchor="w")
        tk.Label(
            card1,
            text="Pushes your updated playlists live so every Roku running Channel 62 1/2 gets your changes automatically.",
            bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9), wraplength=660, justify="left",
        ).pack(anchor="w", pady=(4, 8))
        ttk.Button(card1, text="Publish Lineup Updates", style="Primary.TButton", command=self._publish_feed_async).pack(fill="x")

        card2 = tk.Frame(tab, bg=BG_CARD, padx=14, pady=12, highlightbackground=ACCENT_CYAN, highlightthickness=1)
        card2.pack(fill="x", pady=(0, 10))
        tk.Label(card2, text=f"2. Install App on Your Roku ({ops.load_roku_host()})", bg=BG_CARD, fg=ACCENT_CYAN, font=("Segoe UI", 10, "bold")).pack(anchor="w")
        tk.Label(
            card2,
            text="Sends the latest Channel 62 1/2 app package directly to your Roku on the local network.",
            bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9), wraplength=660, justify="left",
        ).pack(anchor="w", pady=(4, 8))
        btn_bar = ttk.Frame(card2, style="Card.TFrame")
        btn_bar.pack(fill="x")
        ttk.Button(btn_bar, text="Send App to Roku", style="Cyan.TButton", command=self._deploy_roku_async).pack(side="left", expand=True, fill="x", padx=(0, 6))
        ttk.Button(btn_bar, text="Check TV & Feed Status", command=self._refresh_statuses_async).pack(side="right", expand=True, fill="x", padx=(6, 0))

        card3 = tk.Frame(tab, bg=BG_CARD, padx=14, pady=12, highlightbackground="#483670", highlightthickness=1)
        card3.pack(fill="x")
        tk.Label(card3, text="Video CDN & Hosting Ready", bg=BG_CARD, fg=TEXT_LIGHT, font=("Segoe UI", 10, "bold")).pack(anchor="w")
        tk.Label(
            card3,
            text="Videos stream over Bunny Stream adaptive HLS; channel lineup and privacy page live on GitHub Pages.",
            bg=BG_CARD, fg=TEXT_MUTED, font=("Segoe UI", 9), wraplength=660, justify="left",
        ).pack(anchor="w", pady=(4, 8))
        ttk.Button(card3, text="View Hosting Notes", command=self._open_hosting_doc).pack(anchor="w")

    # ---- Lineup & Section Management ----

    def _sync_row_dropdown(self) -> None:
        sec = ops.get_section(self.feed, self.selected_section_id.get())
        rows = sec.get("rows", []) if sec else []
        labels = [str(r["title"]) for r in rows]
        self.row_combo["values"] = labels
        if rows:
            current_id = self.selected_row_id.get()
            match_idx = next((i for i, r in enumerate(rows) if r["id"] == current_id), 0)
            self.row_combo.current(match_idx)
            self.selected_row_id.set(rows[match_idx]["id"])
        else:
            self.row_combo.set("")
            self.selected_row_id.set("")

    def _refresh_target_dropdowns(self) -> None:
        targets: list[str] = []
        self._target_map.clear()
        for sec in ops.list_sections(self.feed):
            for r in sec.get("rows", []):
                label = f"{sec['title']}  ›  {r['title']}"
                if label in self._target_map:
                    label = f"{sec['title']}  ›  {r['title']} ({r['id']})"
                self._target_map[label] = (sec["id"], r["id"], sec["title"])
                targets.append(label)
        if hasattr(self, "add_target_combo"):
            self.add_target_combo["values"] = targets
            if targets and self.add_target_var.get() not in targets:
                self.add_target_var.set(targets[0])
        if hasattr(self, "otr_target_combo"):
            self.otr_target_combo["values"] = targets
            otr_default = next(
                (t for t in targets if self._target_map.get(t, ("",))[0] in ("playlists", "shakespeare")),
                targets[0] if targets else "",
            )
            if otr_default and self.otr_target_var.get() not in targets:
                self.otr_target_var.set(otr_default)

    def _parse_target(self, display: str) -> tuple[str, str, str]:
        if display in self._target_map:
            return self._target_map[display]
        return "featured", "live", "Featured"

    def _on_section_changed(self) -> None:
        self._sync_row_dropdown()
        self._refresh_lineup()

    def _on_row_combo_selected(self, _event: object) -> None:
        sec = ops.get_section(self.feed, self.selected_section_id.get())
        idx = self.row_combo.current()
        if sec and 0 <= idx < len(sec.get("rows", [])):
            self.selected_row_id.set(sec["rows"][idx]["id"])
            self._refresh_lineup()

    def _add_playlist_row(self) -> None:
        sec = ops.get_section(self.feed, self.selected_section_id.get())
        if not sec:
            return
        name = simpledialog.askstring("New Playlist / Language Row", f"Row title inside {sec['title']}:", parent=self.root)
        if not name or not name.strip():
            return
        title = name.strip()
        row_id = ops.slugify(title)
        if ops.feed_changed_on_disk():
            self.feed = ops.load_feed()
        ops.ensure_row(self.feed, sec["id"], row_id, title)
        ops.save_feed(self.feed)
        self.selected_row_id.set(row_id)
        self._sync_row_dropdown()
        self._refresh_target_dropdowns()
        self._refresh_lineup()
        self._log(f"Created playlist row '{title}' under {sec['title']}.")

    def _refresh_lineup(self, select_idx: int | None = None) -> None:
        self.item_listbox.delete(0, "end")
        row = ops.get_row(self.feed, self.selected_section_id.get(), self.selected_row_id.get())
        live_active = bool(self.feed.get("channel", {}).get("liveActive"))
        if live_active:
            self.live_pill.configure(text=" ON AIR • LIVE ", bg=ACCENT_RED, fg=TEXT_LIGHT)
        else:
            self.live_pill.configure(text=" ON DEMAND ", bg=BG_CARD, fg=ACCENT_YELLOW)

        if not row:
            return
        items = row.get("items", [])
        for item in items:
            badge = "LIVE" if item.get("isLive") else (item.get("durationLabel") or "VOD")
            self.item_listbox.insert("end", f"[{badge}]  {item.get('title', 'Untitled')}")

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
            self.preview_img_label.configure(image="", text="Playlist is empty")

    def _on_item_selected(self, _event: object) -> None:
        sel = self.item_listbox.curselection()
        if not sel:
            return
        idx = int(sel[0])
        row = ops.get_row(self.feed, self.selected_section_id.get(), self.selected_row_id.get())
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
                    self.ui_queue.put(("preview_text", "Thumbnail encoding or unavailable"))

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
        fitted = ImageOps.fit(img.convert("RGB"), (256, 136), method=Image.Resampling.LANCZOS)
        self.preview_photo = ImageTk.PhotoImage(fitted)
        self.preview_img_label.configure(image=self.preview_photo, text="")

    def _move_selected(self, delta: int) -> None:
        if self._reloaded_newer_feed():
            return
        row = ops.get_row(self.feed, self.selected_section_id.get(), self.selected_row_id.get())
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
        if self._reloaded_newer_feed():
            return
        row = ops.get_row(self.feed, self.selected_section_id.get(), self.selected_row_id.get())
        if not row or self.selected_item_index is None:
            return
        items = row.get("items", [])
        idx = self.selected_item_index
        target = items[idx]
        if not messagebox.askyesno("Remove Item", f"Remove \"{target.get('title')}\" from the lineup?"):
            return
        items.pop(idx)
        ops.save_feed(self.feed)
        self._refresh_lineup(select_idx=min(idx, len(items) - 1) if items else None)
        self._log(f"Removed {target.get('id')} from {row.get('id')}.")

    def _save_selected_edits(self) -> None:
        if self._reloaded_newer_feed():
            return
        row = ops.get_row(self.feed, self.selected_section_id.get(), self.selected_row_id.get())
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

    def _reloaded_newer_feed(self) -> bool:
        """Something else changed the feed while Studio was open: load it instead of overwriting it."""
        if not ops.feed_changed_on_disk():
            return False
        self.feed = ops.load_feed()
        self._sync_row_dropdown()
        self._refresh_target_dropdowns()
        self._refresh_lineup(select_idx=self.selected_item_index)
        messagebox.showinfo(
            "Lineup Reloaded",
            "The lineup was changed outside Studio, so the newer version is now loaded. Please make your change again.",
        )
        return True

    # ---- Captions ----

    def _pick_captions(self) -> dict[str, Path]:
        paths = filedialog.askopenfilenames(title="Choose Caption Files", filetypes=[("Captions", "*.srt")])
        return self._ask_caption_languages([Path(p) for p in paths]) if paths else {}

    def _ask_caption_languages(self, paths: list[Path]) -> dict[str, Path]:
        labels = {info["label"]: code for code, info in ops.CAPTION_LANGUAGES.items()}
        chosen: dict[str, Path] = {}
        win = tk.Toplevel(self.root, bg=BG_PANEL, padx=16, pady=14)
        win.title("Caption Languages")
        win.transient(self.root)
        choices: list[tuple[Path, tk.StringVar]] = []
        for idx, path in enumerate(paths):
            guess = ops.guess_caption_language(path)
            var = tk.StringVar(value=ops.CAPTION_LANGUAGES[guess]["label"] if guess else "")
            ttk.Label(win, text=path.name).grid(row=idx, column=0, sticky="w", padx=(0, 12), pady=4)
            ttk.Combobox(win, textvariable=var, values=sorted(labels), state="readonly", width=24).grid(row=idx, column=1, pady=4)
            choices.append((path, var))

        def accept() -> None:
            picked = [labels.get(var.get(), "") for _path, var in choices]
            if "" in picked or len(set(picked)) != len(picked):
                messagebox.showerror("Caption Languages", "Give every file its own language.", parent=win)
                return
            chosen.update({code: path for code, (path, _var) in zip(picked, choices)})
            win.destroy()

        ttk.Button(win, text="Use These Captions", style="Primary.TButton", command=accept).grid(
            row=len(paths), column=0, columnspan=2, sticky="ew", pady=(12, 0)
        )
        win.grab_set()
        self.root.wait_window(win)
        return chosen

    def _choose_add_captions(self) -> None:
        self._set_add_captions(self._pick_captions())

    def _set_add_captions(self, captions: dict[str, Path]) -> None:
        self.add_captions_chosen = captions
        names = ", ".join(ops.CAPTION_LANGUAGES[code]["label"] for code in captions)
        self.add_captions_label.configure(text=names or "No captions (optional)")

    def _add_captions_to_selected(self) -> None:
        if self._reloaded_newer_feed():
            return
        row = ops.get_row(self.feed, self.selected_section_id.get(), self.selected_row_id.get())
        if not row or self.selected_item_index is None:
            return
        item_id = row["items"][self.selected_item_index]["id"]
        captions = self._pick_captions()
        if captions:
            self._attach_captions(item_id, captions)
            self._refresh_lineup(select_idx=self.selected_item_index)

    def _attach_captions(self, item_id: str, captions: dict[str, Path]) -> None:
        self._log(ops.add_captions(item_id, captions))
        self.feed = ops.load_feed()

    def _add_item(self, sec_id: str, row_id: str, item: dict, captions: dict[str, Path]) -> None:
        """Add to the newest feed on disk, so a long upload can't undo a change made meanwhile."""
        self.feed = ops.load_feed()
        ops.upsert_feed_item(self.feed, sec_id, row_id, item, prepend=True)
        ops.save_feed(self.feed)
        if captions:
            try:
                self._attach_captions(item["id"], captions)
            except RuntimeError as exc:
                raise RuntimeError(f"The video was added, but its captions weren't. {exc}") from exc
            finally:
                self._set_add_captions({})

    def _refresh_storage_gauge(self) -> None:
        count, mb = ops.get_docs_media_stats()
        self.storage_label.configure(text=f"Git repo clips: {count} file(s), {mb:.1f} MB (Cloud videos hosted on CDN)")
        self.storage_bar.configure(value=min(500, mb))

    # ---- Add Video / OTR / Live Actions ----

    def _toggle_add_mode(self) -> None:
        mode = self.add_mode.get()
        self.add_file_box.pack_forget()
        self.add_url_box.pack_forget()
        if mode in ("bunny", "github"):
            self.add_file_box.pack(fill="x", pady=(0, 8), before=self.add_meta_anchor)
        else:
            self.add_url_box.pack(fill="x", pady=(0, 8), before=self.add_meta_anchor)

        labels = {
            "bunny": "Upload Video & Add to Lineup",
            "youtube": "Import from YouTube & Add to Lineup",
            "github": "Add Clip to Repo & Lineup",
            "url": "Add Stream Link to Lineup",
        }
        self.add_submit_btn.configure(text=labels[mode])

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
            self.add_title_var.set(path_obj.stem.replace("_", " "))
        try:
            dur = ops.probe_duration_seconds(path_obj)
            self.add_duration_var.set(ops.format_duration(dur))
        except Exception:
            pass

    def _browse_audio_file(self) -> None:
        chosen = filedialog.askopenfilename(
            title="Choose Old-Time Radio Audio",
            filetypes=[("Audio files", "*.mp3 *.wav *.m4a *.aac *.flac *.ogg"), ("All files", "*.*")],
        )
        if not chosen:
            return
        self.otr_audio_var.set(chosen)
        if not self.otr_title_var.get().strip():
            self.otr_title_var.set(Path(chosen).stem.replace("_", " "))

    def _pick_otr_image(self) -> None:
        chosen = filedialog.askopenfilename(
            title="Choose Cover Image",
            filetypes=[("Images", "*.jpg *.jpeg *.png *.webp"), ("All files", "*.*")],
        )
        if chosen:
            self.otr_art_var.set(chosen)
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

    def _submit_add_video(self) -> None:
        if self.worker_busy:
            return
        mode = self.add_mode.get()
        sec_id, row_id, sec_title = self._parse_target(self.add_target_var.get())
        title = self.add_title_var.get().strip()
        desc = self.add_desc_var.get().strip()
        lang = self.add_lang_var.get().strip() or "English"
        captions = dict(self.add_captions_chosen)

        if mode == "url":
            url = self.add_url_var.get().strip()
            if not url:
                messagebox.showerror("Missing URL", "Paste a direct HTTPS .mp4 or .m3u8 URL.")
                return
            title = title or "Stream Item"
            slug = ops.slugify(title)
            is_hls = ".m3u8" in url
            item = {
                "id": slug,
                "title": title,
                "category": sec_title.upper(),
                "language": lang,
                "description": desc or f"{title} on Channel 62 1/2.",
                "mediaType": "episode" if sec_id in ("shakespeare", "playlists") else "short-form",
                "streamFormat": "hls" if is_hls else "mp4",
                "streamUrl": url,
                "posterUrl": "pkg:/images/poster_id.jpg",
                "durationLabel": self.add_duration_var.get().strip() or ("HLS" if is_hls else "VOD"),
                "isLive": False,
            }
            self._add_item(sec_id, row_id, item, captions)
            self._select_target_in_lineup(sec_id, row_id)
            return

        if mode == "youtube":
            yt_url = self.add_url_var.get().strip()
            if not yt_url:
                messagebox.showerror("Missing URL", "Paste a YouTube video URL.")
                return

            def yt_work() -> None:
                staging = ops.ROOT_DIR / "out" / "yt_imports"
                dl_path, yt_title, dur_label = ops.download_youtube_video(yt_url, staging, self._log)
                final_title = title or yt_title
                slug = ops.slugify(final_title)
                uploaded = ops.upload_video_to_bunny(dl_path, final_title, sec_title, self._log)
                item = {
                    "id": slug,
                    "title": final_title,
                    "category": sec_title.upper(),
                    "language": lang,
                    "description": desc or f"{final_title} on Channel 62 1/2.",
                    "mediaType": "episode" if sec_id in ("shakespeare", "playlists") else "short-form",
                    "streamFormat": "hls",
                    "streamUrl": uploaded["hlsPlaylistUrl"],
                    "posterUrl": uploaded["thumbnailUrl"],
                    "durationLabel": self.add_duration_var.get().strip() or dur_label,
                    "isLive": False,
                }
                self.ui_queue.put(("media_ready", sec_id, row_id, uploaded["sizeMb"], True, item, captions))

            self._run_worker("Importing YouTube → Bunny...", yt_work)
            return

        src_path = Path(self.add_file_var.get().strip())
        if not src_path.exists():
            messagebox.showerror("Missing File", "Select a valid local video file first.")
            return
        final_title = title or src_path.stem.replace("_", " ")
        slug = ops.slugify(final_title)

        if mode == "bunny":
            def bunny_work() -> None:
                uploaded = ops.upload_video_to_bunny(src_path, final_title, sec_title, self._log)
                item = {
                    "id": slug,
                    "title": final_title,
                    "category": sec_title.upper(),
                    "language": lang,
                    "description": desc or f"{final_title} on Channel 62 1/2.",
                    "mediaType": "episode" if sec_id in ("shakespeare", "playlists") else "short-form",
                    "streamFormat": "hls",
                    "streamUrl": uploaded["hlsPlaylistUrl"],
                    "posterUrl": uploaded["thumbnailUrl"],
                    "durationLabel": self.add_duration_var.get().strip() or uploaded["durationLabel"],
                    "isLive": False,
                }
                self.ui_queue.put(("media_ready", sec_id, row_id, uploaded["sizeMb"], True, item, captions))

            self._run_worker(f"Uploading {src_path.name} to Bunny...", bunny_work)
            return

        def gh_work() -> None:
            stream_url, poster_url, dur_label, size_mb = ops.encode_video_to_docs(src_path, slug, self._log)
            item = {
                "id": slug,
                "title": final_title,
                "category": sec_title.upper(),
                "language": lang,
                "description": desc or f"{final_title} on Channel 62 1/2.",
                "mediaType": "short-form",
                "streamFormat": "mp4",
                "streamUrl": stream_url,
                "posterUrl": poster_url,
                "durationLabel": dur_label,
                "isLive": False,
            }
            self.ui_queue.put(("media_ready", sec_id, row_id, size_mb, False, item, captions))

        self._run_worker(f"Encoding {src_path.name}...", gh_work)

    def _submit_otr_build(self) -> None:
        if self.worker_busy:
            return
        audio_path = Path(self.otr_audio_var.get().strip())
        if not audio_path.exists():
            messagebox.showerror("Missing Audio", "Choose an audio file (.mp3, .wav, .m4a, etc.).")
            return
        art_text = self.otr_art_var.get().strip()
        art_path = Path(art_text) if art_text else ops.DEFAULT_TESTCARD
        title = self.otr_title_var.get().strip() or audio_path.stem.replace("_", " ")
        desc = self.otr_desc_var.get().strip() or f"{title} — Channel 62 1/2 broadcast."
        lang = self.otr_lang_var.get().strip() or "English"
        sec_id, row_id, sec_title = self._parse_target(self.otr_target_var.get())
        slug = ops.slugify(title)

        def work() -> None:
            staging = ops.ROOT_DIR / "out" / "otr_renders"
            out_mp4, _stream_url, _poster_url, dur_label, size_mb = ops.build_audio_plus_art_mp4(
                audio_path, slug, self._log, art_path, out_dir=staging
            )
            uploaded = ops.upload_video_to_bunny(out_mp4, title, sec_title, self._log)
            item = {
                "id": slug,
                "title": title,
                "category": sec_title.upper(),
                "language": lang,
                "description": desc,
                "mediaType": "episode",
                "streamFormat": "hls",
                "streamUrl": uploaded["hlsPlaylistUrl"],
                "posterUrl": uploaded["thumbnailUrl"],
                "durationLabel": dur_label,
                "isLive": False,
            }
            self.ui_queue.put(("media_ready", sec_id, row_id, size_mb, True, item, {}))

        self._run_worker(f"Building & uploading {audio_path.name}...", work)

    def _select_target_in_lineup(self, sec_id: str, row_id: str) -> None:
        self.selected_section_id.set(sec_id)
        self._sync_row_dropdown()
        self.selected_row_id.set(row_id)
        self._sync_row_dropdown()
        self._refresh_lineup(select_idx=0)

    def _load_live_tab_from_feed(self) -> None:
        self.live_active_var.set(bool(self.feed.get("channel", {}).get("liveActive")))
        slot = next(
            (it for it in (ops.get_row(self.feed, "featured", "live") or {}).get("items", []) if it.get("id") == "ch62-live-slot"),
            None,
        )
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
        if ops.feed_changed_on_disk():
            self.feed = ops.load_feed()
        ops.update_live_channel_config(
            self.feed,
            live_active,
            hls_url,
            self.live_title_var.get(),
            self.live_desc_var.get(),
        )
        ops.save_feed(self.feed)
        self._select_target_in_lineup("featured", "live")
        self._log(f"Live switch updated -> {'ON AIR LIVE' if live_active else 'ON DEMAND (Standby)'}.")

    # ---- Publish / Roku / Background Worker ----

    def _publish_feed_async(self) -> None:
        def work() -> None:
            ops.publish_docs_to_github("Update Channel 62 1/2 feed from Studio", self._log)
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

    def _show_callback_error(self, _kind: object, exc: BaseException, _trace: object) -> None:
        self._log(f"ERROR: {exc}")
        messagebox.showerror("Channel 62 1/2 Studio", str(exc))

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
            elif kind == "media_ready":
                sec_id, row_id, size_mb, is_bunny, item, captions = event[1:]
                try:
                    self._add_item(sec_id, row_id, item, captions)
                except Exception as exc:
                    self._log(f"ERROR: {exc}")
                    messagebox.showerror("Channel 62 1/2 Studio", str(exc))
                self._select_target_in_lineup(sec_id, row_id)
                self._refresh_storage_gauge()
                if not is_bunny and size_mb > ops.GITHUB_HARD_FILE_MB:
                    messagebox.showwarning("Exceeds GitHub 100 MB Limit", f"Encoded file is {size_mb:.1f} MB. Use Bunny Stream instead.")
                self._log(f"Added item to {sec_id}/{row_id} ({size_mb:.1f} MB).")
            elif kind == "refresh_status":
                self._refresh_statuses_async()
            elif kind == "status_result":
                roku_info, pages_code, pages_msg = event[1], event[2], event[3]
                if roku_info.get("reachable") == "yes":
                    self.roku_pill.configure(text=f" ROKU: {roku_info.get('activeApp')} ", bg=BG_CARD, fg=ACCENT_GREEN)
                else:
                    self.roku_pill.configure(text=" ROKU: offline ", bg=BG_CARD, fg=ACCENT_RED)
                if pages_code == 200:
                    self.pages_pill.configure(text=f" FEED: {pages_msg} ", bg=BG_CARD, fg=ACCENT_CYAN)
                else:
                    self.pages_pill.configure(text=" FEED: error ", bg=BG_CARD, fg=ACCENT_RED)
            elif kind == "error":
                messagebox.showerror("Channel 62 1/2 Studio", event[1])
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
