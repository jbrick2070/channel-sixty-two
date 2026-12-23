"""Checks the finished film for flashing light, after WCAG 2.3.1: in any one second, no more than a quarter
of any 10-degree field of view (a third of the screen each way) may flash more than three times. A flash is a pair of opposite
changes of at least 10% in brightness, with the darker side below 80%. Also counts changes to and from strong red.
  python roku-visualizer/render/flashes.py <film>"""
import json, subprocess, sys
import numpy as np
import flashes_core as core
film = sys.argv[1]
run = subprocess.run(['ffmpeg', '-v', 'error', '-i', film, '-map', '0:v:0', '-vf', f'fps={core.FPS},scale=96:54:flags=area', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'], capture_output=True, stdin=subprocess.DEVNULL)
problem = run.stderr.decode('utf-8', 'replace').strip()
if run.returncode or problem: sys.exit(f'Not checked: ffmpeg could not read the whole film.\n{problem}')
pictures = np.frombuffer(run.stdout, np.uint8).reshape(-1, 54 * 96, 3)

# A cut-off film can still open without a complaint, so compare what was read with the length it claims.
about = json.loads(subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries', 'stream=duration:format=duration', '-of', 'json', film], capture_output=True, check=True, stdin=subprocess.DEVNULL).stdout)
length = about['streams'][0].get('duration') or about['format'].get('duration')
if not length: sys.exit('Not checked: the film does not say how long it is.')
if len(pictures) < (float(length) - 0.5) * core.FPS: sys.exit(f'Not checked: only {len(pictures) / core.FPS:.1f} of {float(length):.1f} seconds have pictures.')
if len(pictures) <= core.FPS: sys.exit('Not checked: the film must be longer than one second.')
sys.exit(1 if core.report(pictures, -2.0, 'whole film') else 0)
