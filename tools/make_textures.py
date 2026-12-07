# Erzeugt kachelbare Oberflächen-Texturen (Normal-Maps + Rauheit) für die Ausrüstung, ohne fremde Bilder.
# Aufruf: python3 tools/make_textures.py <zielordner>
#   leather_n.png  – Leder mit Narbung (Rollschuh)
#   knit_n.png     – Strick/Jersey-Gewebe (Stutzen, Knieschoner-Ärmel)
#   nylon_n.png    – Ripstop-Nylon mit Steppnähten (Handschuhe, Knieschoner-Kappe)
#   rubber_n.png   – Gummi mit feinen Rillen (Sohle, Stopper)
import sys, os, numpy as np
from PIL import Image

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
os.makedirs(OUT, exist_ok=True)
N = 512
rng = np.random.default_rng(7)

def tile_noise(n, scale, octaves=4, seed=0):
    r = np.random.default_rng(seed)
    out = np.zeros((n, n))
    amp = 1.0
    for o in range(octaves):
        f = scale * 2 ** o
        g = r.standard_normal((f, f))
        # kachelbar: bilineare Interpolation mit Wrap
        x = np.arange(n) * f / n
        x0 = np.floor(x).astype(int); t = x - x0; x1 = (x0 + 1) % f; x0 %= f
        t = t * t * (3 - 2 * t)
        a = g[x0][:, x0] * (1 - t)[None, :] + g[x0][:, x1] * t[None, :]
        b = g[x1][:, x0] * (1 - t)[None, :] + g[x1][:, x1] * t[None, :]
        out += amp * (a * (1 - t)[:, None] + b * t[:, None])
        amp *= 0.5
    out -= out.min(); out /= out.max()
    return out

def cells(n, count, seed=0):
    """Voronoi-Abstand (kachelbar) – ergibt die Narbung von Leder."""
    r = np.random.default_rng(seed)
    pts = r.random((count, 2)) * n
    yy, xx = np.mgrid[0:n, 0:n]
    d1 = np.full((n, n), 1e9); d2 = np.full((n, n), 1e9)
    for px, py in pts:
        dx = np.abs(xx - px); dx = np.minimum(dx, n - dx)
        dy = np.abs(yy - py); dy = np.minimum(dy, n - dy)
        d = np.sqrt(dx * dx + dy * dy)
        m = d < d1
        d2 = np.where(m, d1, np.minimum(d2, d)); d1 = np.where(m, d, d1)
    e = d2 - d1
    return np.clip(e / np.percentile(e, 90), 0, 1)

def to_normal(h, strength):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    nz = np.ones_like(h)
    l = np.sqrt(gx * gx + gy * gy + nz * nz)
    nrm = np.stack([-gx / l, gy / l, nz / l], -1)   # OpenGL-Konvention (glTF)
    return Image.fromarray(((nrm * 0.5 + 0.5) * 255).astype(np.uint8))

# Leder: Zellen-Narbung + feines Rauschen
h = cells(N, 900, 1) ** 0.6 * 0.8 + tile_noise(N, 8, 4, 2) * 0.2
to_normal(h, 3.0).save(os.path.join(OUT, "leather_n.png"))

# Strick: versetzte V-Maschen
yy, xx = np.mgrid[0:N, 0:N] / N
cols, rows = 48, 64
u = (xx * cols) % 1.0; v = (yy * rows + np.abs(u - 0.5) * 0.9) % 1.0
h = np.sin(np.pi * v) ** 2 * (0.6 + 0.4 * np.sin(np.pi * u) ** 2) + tile_noise(N, 16, 2, 3) * 0.15
to_normal(h, 2.2).save(os.path.join(OUT, "knit_n.png"))

# Ripstop-Nylon: feines Raster + gröberes Verstärkungsgitter
fine = (np.sin(2 * np.pi * xx * 96) * np.sin(2 * np.pi * yy * 96)) * 0.15
grid = np.maximum(np.exp(-((xx * 12 % 1.0 - 0.5) / 0.03) ** 2), np.exp(-((yy * 12 % 1.0 - 0.5) / 0.03) ** 2)) * 0.5
h = fine + grid + tile_noise(N, 8, 3, 4) * 0.2
to_normal(h, 2.0).save(os.path.join(OUT, "nylon_n.png"))

# Gummi: feine Längsrillen
h = (np.sin(2 * np.pi * yy * 40) * 0.5 + 0.5) ** 3 + tile_noise(N, 16, 2, 5) * 0.2
to_normal(h, 2.5).save(os.path.join(OUT, "rubber_n.png"))
print("Texturen geschrieben nach", OUT)
