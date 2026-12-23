"""Counts flashing light in small pictures (96x54, 60 a second), after WCAG 2.3.1."""
import numpy as np
FPS = 60          # as fast as the film: at 30, a flash on every other picture can't be seen


def turns(x, step, dark):
    """1 where a pixel has just finished a change of at least `step` in the other direction than its last one."""
    n = x.shape[1]; low, high, way = x[0].copy(), x[0].copy(), np.zeros(n, int); out = np.zeros(x.shape, np.int8)
    for i in range(1, len(x)):
        low, high = np.minimum(low, x[i]), np.maximum(high, x[i])
        up = (x[i] - low >= step) & (low < dark) & (way != 1); down = (high - x[i] >= step) & (x[i] < dark) & (way != -1)
        out[i] = up | down; way[up] = 1; way[down] = -1
        high = np.where(up | (way == -1), x[i], high); low = np.where(down | (way == 1), x[i], low)
    return out


def worst_block(cells):
    """The largest share of any 10-degree field of view (a third of the screen each way) that is marked."""
    c = np.pad(cells.reshape(-1, 54, 96).astype(int).cumsum(1).cumsum(2), ((0, 0), (1, 0), (1, 0)))
    return ((c[:, 18:, 32:] - c[:, :-18, 32:] - c[:, 18:, :-32] + c[:, :-18, :-32]) / (18 * 32) * 100).max((1, 2))


def report(v, start, name):
    """True when, in some second, more than a quarter of a 10-degree field of view flashes more than 3 times."""
    v = v.reshape(len(v), -1, 3).astype(np.float32) / 255; lin = np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4); total = lin.sum(2)
    light = lin @ np.array([0.2126, 0.7152, 0.0722]); bad = False
    red = np.where((total > 1e-3) & (lin[..., 0] / np.maximum(total, 1e-3) >= 0.8), np.clip(lin[..., 0] - lin[..., 1] - lin[..., 2], 0, None) * 320, 0)
    for kind, x, step, dark in (('light', light, 0.10, 0.80), ('red', red, 20, 1e9)):
        t = np.cumsum(np.vstack([np.zeros((1, x.shape[1]), int), turns(x, step, dark)]), 0); area = worst_block(t[FPS:] - t[:-FPS] > 6); over = area > 25; bad |= bool(over.any())
        edge = np.flatnonzero(np.diff(np.r_[0, over, 0])); where = ', '.join(f'{a / FPS + start:.1f}-{(b + FPS) / FPS + start:.1f} s ({area[a:b].max():.0f}%)' for a, b in zip(edge[::2], edge[1::2]))
        print(f'{name}, {kind}: worst {area.max():.0f}% at {area.argmax() / FPS + start:.1f} s (limit 25%). {"Over: " + where if where else "Good."}', flush=True)
    return bad
