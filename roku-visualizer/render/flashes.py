"""Checks the finished film for flashing light, after WCAG 2.3.1: in any one second, no more than a quarter
of any 10-degree field of view (a third of the screen each way) may flash more than three times. A flash is a pair of opposite
changes of at least 10% in brightness, with the darker side below 80%. Also counts changes to and from strong red.
  python roku-visualizer/render/flashes.py <film>"""
import subprocess, sys
import numpy as np
import flashes_core as core
raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', sys.argv[1], '-vf', f'fps={core.FPS},scale=96:54:flags=area', '-an', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'], capture_output=True, stdin=subprocess.DEVNULL).stdout
sys.exit(1 if core.report(np.frombuffer(raw, np.uint8).reshape(-1, 54 * 96, 3), -2.0, 'whole film') else 0)
