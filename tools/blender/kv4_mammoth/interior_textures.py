"""Seamless PBR tiles for the KV-4 interior (numpy + Pillow, no external assets).

Every pattern is periodic over the tile (integer-frequency waves, FFT-filtered
noise), so the game can repeat them with triplanar mapping without seams.

Run:  python3 interior_textures.py OUT_DIR [SIZE]
Writes <name>_albedo.png, <name>_normal.png (OpenGL, +Y up), <name>_orm.png
(R = ambient occlusion, G = roughness, B = metallic), plus map_sheet.png.
"""
import os, sys
import numpy as np
from PIL import Image

OUT = sys.argv[1] if len(sys.argv) > 1 else 'out'
N = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(11)
u = np.arange(N) / N
X, Y = np.meshgrid(u, u)  # 0..1 over the tile, periodic


def noise(scale, octaves=5, falloff=0.55, seed=None):
    """Periodic fractal noise in [0, 1]: band-limited white noise via FFT per octave."""
    g = np.random.default_rng(seed if seed is not None else rng.integers(1 << 30))
    out = np.zeros((N, N))
    amp, total = 1.0, 0.0
    f = np.fft.fftfreq(N) * N
    FX, FY = np.meshgrid(f, f)
    R = np.sqrt(FX ** 2 + FY ** 2)
    for o in range(octaves):
        freq = scale * (2 ** o)
        band = np.exp(-((R - freq) / (0.6 * freq + 1e-6)) ** 2)
        spec = np.fft.fft2(g.standard_normal((N, N))) * band
        layer = np.real(np.fft.ifft2(spec))
        layer /= (np.abs(layer).max() + 1e-9)
        out += amp * layer
        total += amp
        amp *= falloff
    out /= total
    return np.clip(out * 0.5 + 0.5 + 0.0, 0.0, 1.0)


def normal_from_height(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * N
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * N
    nx, ny, nz = -dx * strength, dy * strength, np.ones_like(h)
    ln = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
    return np.stack([nx / ln, ny / ln, nz / ln], -1) * 0.5 + 0.5


def save(name, albedo, height, strength, rough, metal, ao=None):
    if ao is None:
        ao = np.clip(1.0 - (height.max() - height) * 0.6, 0.0, 1.0)
    Image.fromarray((np.clip(albedo, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)).save(f'{OUT}/{name}_albedo.png')
    Image.fromarray((normal_from_height(height, strength) * 255).astype(np.uint8)).save(f'{OUT}/{name}_normal.png')
    orm = np.stack([ao, np.clip(rough, 0, 1), np.clip(metal, 0, 1)], -1)
    Image.fromarray((orm * 255).astype(np.uint8)).save(f'{OUT}/{name}_orm.png')
    print('wrote', name)


def lerp(a, b, t):
    return a + (b - a) * t[..., None]


def col(*c):
    return np.array(c, dtype=float)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# --- floor: diamond (tread) checker plate, worn bright on the bosses, 0.5 m tile
def checker_plate():
    k = 8  # bosses per tile side (tile = 0.5 m -> 6 cm pitch)
    gx, gy = X * k, Y * k
    cell_x, cell_y = gx % 1.0, gy % 1.0
    alt = (np.floor(gx) + np.floor(gy)) % 2
    # elongated lens bosses, alternating 45 / -45 degrees
    cx, cy = cell_x - 0.5, cell_y - 0.5
    a = np.where(alt > 0, 1.0, -1.0)
    p = (cx + a * cy) / np.sqrt(2)
    q = (cx - a * cy) / np.sqrt(2)
    lens = 1.0 - (p / 0.36) ** 2 - (q / 0.08) ** 2
    boss = smooth(0.0, 0.35, lens)
    grime = noise(3, seed=1)
    wear = noise(6, seed=2)
    pits = noise(60, 2, seed=3)
    h = boss * 0.8 + pits * 0.1
    base = col(0.16, 0.16, 0.16)
    bright = col(0.55, 0.55, 0.53)
    dirt = col(0.07, 0.06, 0.05)
    alb = lerp(base, bright, boss * smooth(0.35, 0.75, wear))
    alb = lerp(alb, dirt, smooth(0.45, 0.8, grime) * (1 - boss) * 0.85)
    rough = 0.55 - 0.25 * boss * wear + 0.3 * smooth(0.45, 0.8, grime)
    metal = 0.9 - 0.6 * smooth(0.45, 0.8, grime) * (1 - boss)
    save('checker_plate', alb, h, 0.035, rough, metal)


# --- walls / ceiling / cabinets: green-grey enamel on 1 m steel panels with
# riveted seams, chips to primer and bare steel, grime low down. 1 m tile.
def painted_panel():
    seam = np.minimum(np.minimum(X, 1 - X), np.minimum(Y, 1 - Y)) * N  # px to the tile edge
    seam_h = smooth(0.0, 5.0, seam)
    rv = np.zeros_like(X)
    for i in range(16):
        for (cx, cy) in (((i + 0.5) / 16, 0.025), ((i + 0.5) / 16, 0.975), (0.025, (i + 0.5) / 16), (0.975, (i + 0.5) / 16)):
            d = np.sqrt(((X - cx + 0.5) % 1 - 0.5) ** 2 + ((Y - cy + 0.5) % 1 - 0.5) ** 2)
            rv = np.maximum(rv, smooth(0.008, 0.0, d))
    ripple = noise(2, 3, seed=4)
    chips = smooth(0.72, 0.76, noise(10, 5, 0.6, seed=5))
    deep = smooth(0.8, 0.83, noise(10, 5, 0.6, seed=5))
    grime = noise(2, 4, seed=6) * (0.4 + 0.6 * (1 - Y))  # Y=1 at the top in image space
    paint = col(0.33, 0.42, 0.36)
    alb = paint * (0.92 + 0.16 * ripple)[..., None]
    alb = lerp(alb, col(0.36, 0.17, 0.11), chips)          # red-oxide primer
    alb = lerp(alb, col(0.3, 0.3, 0.3), deep)              # bare steel
    alb = lerp(alb, col(0.1, 0.09, 0.07), smooth(0.5, 0.85, grime) * 0.6)
    alb = alb * (0.55 + 0.45 * seam_h)[..., None]
    h = seam_h * 0.5 + rv * 0.6 + ripple * 0.05 - chips * 0.05
    rough = 0.42 + 0.25 * chips + 0.25 * smooth(0.5, 0.85, grime)
    metal = 0.05 + 0.8 * deep
    save('painted_panel', alb, h, 0.02, rough, metal)


# --- bare dark steel with mill scale and light rust, 1 m tile
def dark_steel():
    n1, n2 = noise(4, seed=7), noise(18, 4, seed=8)
    rust = smooth(0.62, 0.8, noise(3, 5, seed=9))
    alb = lerp(col(0.12, 0.12, 0.125), col(0.2, 0.2, 0.21), n2)
    alb = lerp(alb, col(0.3, 0.14, 0.06), rust * 0.8)
    rough = 0.4 + 0.25 * n1 + 0.3 * rust
    metal = 0.9 - 0.7 * rust
    save('dark_steel', alb, n2 * 0.3 + rust * 0.2, 0.01, rough, metal)


# --- planks (bench tops, tool board, table), grain along X, 1 m tile, 8 planks
def wood():
    k = 8
    row = np.floor(Y * k)
    off = (row * 0.37) % 1.0
    grain_n = noise(3, 4, seed=10)
    lines = np.sin(((Y * k) % 1.0) * 2 * np.pi * 7 + grain_n * 9 + row * 3) * 0.5 + 0.5
    fibers = noise(40, 3, seed=12)
    gap = smooth(0.0, 0.03, np.minimum((Y * k) % 1.0, 1 - (Y * k) % 1.0))
    butt = smooth(0.0, 0.004, np.abs(((X + off) % 0.5) - 0.25) - 0.246 + 0.004)
    tone = (row * 0.618) % 1.0
    base = lerp(col(0.36, 0.22, 0.11), col(0.5, 0.33, 0.17), tone)
    alb = base * (0.8 + 0.25 * lines + 0.1 * fibers)[..., None]
    alb = alb * (0.35 + 0.65 * gap * (1 - butt * 0))[..., None]
    alb = lerp(alb, col(0.12, 0.09, 0.06), smooth(0.55, 0.9, noise(3, seed=13)) * 0.5)
    h = gap * 0.6 + lines * 0.05 + fibers * 0.05
    save('wood', alb, h, 0.03, 0.65 + 0.2 * fibers, np.zeros_like(X))


# --- wool blanket: twill weave + felted noise; tile 0.5 m in game
def wool():
    k = 24
    a = np.sin((X * k + Y * k) * 2 * np.pi) * 0.5 + 0.5
    b = np.sin((X * k) * 2 * np.pi) * 0.5 + 0.5
    weave = a * 0.6 + b * 0.4
    fuzz = noise(30, 4, seed=14)
    stripe = smooth(0.0, 0.01, np.abs(((Y + 0.5) % 1.0) - 0.5) - 0.42)
    alb = lerp(col(0.33, 0.12, 0.09), col(0.4, 0.16, 0.11), weave * 0.5 + fuzz * 0.5)
    alb = lerp(alb, col(0.55, 0.5, 0.4), stripe)  # cream bands near the blanket ends
    save('wool', alb, weave * 0.4 + fuzz * 0.3, 0.02, 0.95 * np.ones_like(X), np.zeros_like(X))


# --- canvas ticking (mattresses, straps, curtains): plain weave + stains, 0.5 m in game
def canvas():
    k = 40
    weave = (np.sin(X * k * 2 * np.pi) * np.sin(Y * k * 2 * np.pi)) * 0.5 + 0.5
    stain = smooth(0.6, 0.85, noise(4, 4, seed=15))
    stripes = smooth(0.0, 0.005, np.abs(((X * 6) % 1.0) - 0.5) - 0.45)
    alb = lerp(col(0.5, 0.47, 0.38), col(0.3, 0.33, 0.38), stripes)  # narrow blue ticking stripes
    alb = alb * (0.9 + 0.12 * weave)[..., None]
    alb = lerp(alb, col(0.33, 0.27, 0.17), stain * 0.6)
    save('canvas', alb, weave * 0.3, 0.015, 0.9 * np.ones_like(X), np.zeros_like(X))


# --- topographic chart for the map table (not tiled): contours of a periodic
# relief, a grid, the coast and the winter road drawn in red.
def map_sheet():
    h = noise(2.5, 6, 0.5, seed=21)
    paper = col(0.8, 0.74, 0.6)
    alb = np.ones((N, N, 3)) * paper * (0.92 + 0.08 * noise(20, 3, seed=22))[..., None]
    sea = h < 0.42
    alb[sea] = alb[sea] * col(0.75, 0.86, 0.92)
    levels = h * 18
    cont = np.abs((levels % 1.0) - 0.5)
    lines = smooth(0.44, 0.5, cont)  # thin brown contour every 1/18 of the relief
    alb = lerp(alb, col(0.45, 0.3, 0.18), lines * (~sea) * 0.7)
    grid = (np.abs(((X * 8 + 0.5) % 1.0) - 0.5) < 0.012) | (np.abs(((Y * 8 + 0.5) % 1.0) - 0.5) < 0.012)
    alb[grid] = alb[grid] * 0.6
    # winter road: a wobbly line from bottom-left to top-right
    t = np.linspace(0, 1, 4000)
    rx = 0.1 + 0.8 * t + 0.05 * np.sin(t * 13)
    ry = 0.9 - 0.8 * t + 0.04 * np.sin(t * 7 + 1)
    for x_, y_ in zip(rx, ry):
        i, j = int(y_ * N), int(x_ * N)
        alb[max(i - 2, 0):i + 3, max(j - 2, 0):j + 3] = col(0.6, 0.08, 0.05)
    Image.fromarray((np.clip(alb, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)).save(f'{OUT}/map_sheet.png')
    print('wrote map_sheet')


for f in (checker_plate, painted_panel, dark_steel, wood, wool, canvas, map_sheet):
    f()
