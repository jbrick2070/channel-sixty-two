"""Generate Roku-spec BIF (Base Index Frame) trick-play files for VOD > 15 minutes."""

from __future__ import annotations

import struct
import subprocess
import tempfile
from pathlib import Path

BIF_MAGIC = bytes([0x89, 0x42, 0x49, 0x46, 0x0D, 0x0A, 0x1A, 0x0A])

LONG_FORM_SOURCES = [
    ("otr-buck-rogers-1939", Path(r"D:\channel-sixty-two\out\yt_imports\NpsXyrfjoXI.mp4")),
    ("codex-olympia", Path(r"D:\channel-sixty-two\out\yt_imports\ygZ4tg9cv0A.mp4")),
    ("art-night-bike-la", Path(r"D:\channel-sixty-two\out\yt_imports\RzHJBgySE-4.mp4")),
]

OUT_DIR = Path(r"D:\channel-sixty-two\docs\bif")


def build_bif(video_path: Path, out_bif: Path, interval_sec: int = 10, width: int = 320, height: int = 180) -> tuple[int, int]:
    if not video_path.exists():
        raise FileNotFoundError(f"Source video not found: {video_path}")
    out_bif.parent.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="ch62_bif_") as tmp:
        tmp_dir = Path(tmp)
        pattern = str(tmp_dir / "%06d.jpg")
        cmd = [
            "ffmpeg",
            "-y",
            "-v",
            "error",
            "-i",
            str(video_path),
            "-vf",
            f"fps=1/{interval_sec},scale={width}:{height}:force_original_aspect_ratio=decrease,pad={width}:{height}:(ow-iw)/2:(oh-ih)/2:color=#16161E",
            "-q:v",
            "7",
            pattern,
        ]
        subprocess.run(cmd, check=True)
        frames = sorted(tmp_dir.glob("*.jpg"))
        if not frames:
            raise RuntimeError(f"No frames extracted from {video_path}")

        payloads = [f.read_bytes() for f in frames]
        n = len(payloads)
        timestamp_ms = interval_sec * 1000
        # Header: 64 bytes; Index table: (N + 1) * 8 bytes
        data_offset = 64 + (n + 1) * 8

        header = bytearray()
        header.extend(BIF_MAGIC)
        header.extend(struct.pack("<I", 0))            # version = 0
        header.extend(struct.pack("<I", n))            # image count
        header.extend(struct.pack("<I", timestamp_ms)) # timestamp multiplier (ms)
        header.extend(b"\x00" * 44)                    # reserved

        index = bytearray()
        offset = data_offset
        for idx, blob in enumerate(payloads):
            index.extend(struct.pack("<II", idx, offset))
            offset += len(blob)
        index.extend(struct.pack("<II", 0xFFFFFFFF, offset))

        with out_bif.open("wb") as fh:
            fh.write(header)
            fh.write(index)
            for blob in payloads:
                fh.write(blob)

        return n, out_bif.stat().st_size


def main() -> None:
    for slug, src in LONG_FORM_SOURCES:
        out_path = OUT_DIR / f"{slug}.bif"
        frames, size = build_bif(src, out_path)
        print(f"Generated {out_path.name}: {frames} frames, {size / 1024:.1f} KB")


if __name__ == "__main__":
    main()
