"""Draws only some seconds of the show and checks them for flashing light, without making a film.
  python roku-visualizer/render/try_flashes.py --work <folder> 18.4-27 34-37"""
import sys
from multiprocessing import Pool
from pathlib import Path
import cv2, numpy as np
import show as s, flashes_core as core
def one(job):
    s.WORK = Path(job[1]); cv2.setNumThreads(1); return cv2.resize(s.frame(job[0]), (96, 54), interpolation=cv2.INTER_AREA)[..., ::-1]
if __name__ == '__main__':
    work = sys.argv[sys.argv.index('--work') + 1]; parts = [tuple(map(float, x.split('-'))) for x in sys.argv[3:]]
    s.WORK = Path(work); s.prepare(); over = False
    with Pool(18) as p:
        for a, b in parts: over |= core.report(np.array(p.map(one, [(a + i / core.FPS, work) for i in range(int((b - a) * core.FPS))], chunksize=4)), a, f'{a:g} to {b:g} s')
    sys.exit(1 if over else 0)
