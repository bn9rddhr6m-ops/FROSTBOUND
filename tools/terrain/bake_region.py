#!/usr/bin/env python3
"""Step 2 of tools/terrain/bake.sh: bakes a region's terrain from its layout.

Input: layout JSON from export_layout.gd. Output in OUT_DIR: height.f32
(float32, row-major, z rows from min z, x columns from min x), mask.rgba
(uint8 RGBA: road, sea ice, road kind, rock exposure) and meta.json.

Everything is procedural and seeded, so the bake is reproducible. Needs
numpy, scipy and numba. Usage: bake_region.py LAYOUT.json OUT_DIR
"""
import json
import sys
import time

import numpy as np
from numba import njit
from scipy import ndimage

CELL = 4.0
SEED = 7031
# Roads: flat across the core, blended back to the ground over the shoulder.
ROAD_HALF = 9.0
ROAD_SHOULDER = 30.0
# Steepest road grade after cut and fill. The crawler climbs it at a crawl.
MAX_GRADE = 0.09
# Half width of the valley kept free of mountains around a road, by kind
# (main, detour, shortcut). Narrow valleys make the detours climb passes.
VALLEY_M = (750.0, 260.0, 750.0)
# Flat pads at nodes (outpost, slots, entry, exit).
PAD_RADIUS = 45.0
PAD_SHOULDER = 40.0
# Coastal Shelf: frozen bay east of the main road.
BAY_CENTER = (2500.0, 0.0)
BAY_RADII = (1300.0, 4300.0)
# Hydraulic erosion works in units of HEIGHT_SCALE metres per cell of height.
HEIGHT_SCALE = 6.0
DROPLETS = 1_500_000


# --- Noise ------------------------------------------------------------------

class Perlin:
    """Classic 2D gradient noise, vectorised. Output roughly in [-1, 1]."""

    def __init__(self, seed):
        rng = np.random.default_rng(seed)
        p = rng.permutation(256)
        self.perm = np.concatenate([p, p]).astype(np.int32)
        angles = rng.random(256) * 2.0 * np.pi
        self.grad = np.stack([np.cos(angles), np.sin(angles)], axis=1).astype(np.float32)

    def __call__(self, x, y):
        xi = np.floor(x).astype(np.int32)
        yi = np.floor(y).astype(np.int32)
        xf = (x - xi).astype(np.float32)
        yf = (y - yi).astype(np.float32)
        xi &= 255
        yi &= 255
        perm, grad = self.perm, self.grad

        def dot(ix, iy, dx, dy):
            g = grad[perm[perm[ix] + iy]]
            return g[..., 0] * dx + g[..., 1] * dy

        u = xf * xf * xf * (xf * (xf * 6 - 15) + 10)
        v = yf * yf * yf * (yf * (yf * 6 - 15) + 10)
        n00 = dot(xi, yi, xf, yf)
        n10 = dot(xi + 1, yi, xf - 1, yf)
        n01 = dot(xi, yi + 1, xf, yf - 1)
        n11 = dot(xi + 1, yi + 1, xf - 1, yf - 1)
        a = n00 + u * (n10 - n00)
        b = n01 + u * (n11 - n01)
        return (a + v * (b - a)) * 1.41


def fbm(noise, x, z, freq, octaves, gain=0.5, lacunarity=2.03):
    total = np.zeros_like(x)
    amp, norm = 1.0, 0.0
    for i in range(octaves):
        total += amp * noise(x * freq + i * 17.13, z * freq - i * 9.71)
        norm += amp
        amp *= gain
        freq *= lacunarity
    return total / norm


def ridged(noise, x, z, freq, octaves):
    """Ridged multifractal: sharp crests, detail where the terrain is high."""
    total = np.zeros_like(x)
    weight = np.ones_like(x)
    amp, norm = 1.0, 0.0
    for i in range(octaves):
        r = 1.0 - np.abs(noise(x * freq + i * 31.7, z * freq + i * 47.3))
        r = r * r
        r *= weight
        weight = np.clip(r * 1.6, 0.0, 1.0)
        total += amp * r
        norm += amp
        amp *= 0.5
        freq *= 2.07
    return total / norm


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# --- Terrain ----------------------------------------------------------------

def thermal_erosion(h, iterations, talus):
    """Moves material down slopes steeper than talus (metres per cell)."""
    for _ in range(iterations):
        delta = np.zeros_like(h)
        for axis, shift in ((0, 1), (0, -1), (1, 1), (1, -1)):
            nb = np.roll(h, shift, axis=axis)
            diff = h - nb
            move = np.where(diff > talus, (diff - talus) * 0.25, 0.0)
            delta -= move
            delta += np.roll(move, -shift, axis=axis)
        # np.roll wraps around: keep the border rows and columns fixed.
        delta[0, :] = delta[-1, :] = 0.0
        delta[:, 0] = delta[:, -1] = 0.0
        h += delta
    return h


@njit(cache=True)
def _droplets(h, spawn_x, spawn_z, radius):
    """Hydraulic erosion by water droplets (after S. Lague's well-known
    approach): each droplet runs downhill, picks up sediment where it speeds
    up and drops it where it slows. Carves gullies and fans. h is in
    erosion units (metres / HEIGHT_SCALE), one unit per cell horizontally."""
    d, w = h.shape
    inertia, capacity_k, min_capacity = 0.05, 4.0, 0.01
    erode_k, deposit_k, evaporate, gravity = 0.3, 0.15, 0.015, 4.0
    # Erosion brush.
    offs = []
    weights = []
    for oz in range(-radius, radius + 1):
        for ox in range(-radius, radius + 1):
            dist = np.sqrt(ox * ox + oz * oz)
            if dist <= radius:
                offs.append((ox, oz))
                weights.append(1.0 - dist / radius)
    total = 0.0
    for wt in weights:
        total += wt
    for n in range(spawn_x.shape[0]):
        x, z = spawn_x[n], spawn_z[n]
        dx, dz = 0.0, 0.0
        speed, water, sediment = 1.0, 1.0, 0.0
        for _ in range(64):
            ix, iz = int(x), int(z)
            if ix < 1 or iz < 1 or ix >= w - 2 or iz >= d - 2:
                break
            fx, fz = x - ix, z - iz
            h00, h10 = h[iz, ix], h[iz, ix + 1]
            h01, h11 = h[iz + 1, ix], h[iz + 1, ix + 1]
            gx = (h10 - h00) * (1 - fz) + (h11 - h01) * fz
            gz = (h01 - h00) * (1 - fx) + (h11 - h10) * fx
            here = h00 * (1 - fx) * (1 - fz) + h10 * fx * (1 - fz) + h01 * (1 - fx) * fz + h11 * fx * fz
            dx = dx * inertia - gx * (1 - inertia)
            dz = dz * inertia - gz * (1 - inertia)
            length = np.sqrt(dx * dx + dz * dz)
            if length < 1e-9:
                break
            dx /= length
            dz /= length
            nx, nz = x + dx, z + dz
            jx, jz = int(nx), int(nz)
            if jx < 1 or jz < 1 or jx >= w - 2 or jz >= d - 2:
                break
            gx2, gz2 = nx - jx, nz - jz
            there = (h[jz, jx] * (1 - gx2) * (1 - gz2) + h[jz, jx + 1] * gx2 * (1 - gz2)
                     + h[jz + 1, jx] * (1 - gx2) * gz2 + h[jz + 1, jx + 1] * gx2 * gz2)
            delta = there - here
            capacity = max(-delta, min_capacity) * speed * water * capacity_k
            if sediment > capacity or delta > 0:
                amount = min(delta, sediment) if delta > 0 else (sediment - capacity) * deposit_k
                sediment -= amount
                h[iz, ix] += amount * (1 - fx) * (1 - fz)
                h[iz, ix + 1] += amount * fx * (1 - fz)
                h[iz + 1, ix] += amount * (1 - fx) * fz
                h[iz + 1, ix + 1] += amount * fx * fz
            else:
                amount = min((capacity - sediment) * erode_k, -delta)
                for k in range(len(offs)):
                    bx, bz = ix + offs[k][0], iz + offs[k][1]
                    if bx < 0 or bz < 0 or bx >= w or bz >= d:
                        continue
                    take = amount * weights[k] / total
                    if h[bz, bx] < take:
                        take = h[bz, bx]
                    h[bz, bx] -= take
                    sediment += take
            speed = np.sqrt(max(speed * speed + delta * gravity, 0.0))
            water *= 1 - evaporate
            x, z = nx, nz
    return h


def hydraulic_erosion(h, where, droplets, seed):
    """Runs droplets that start where `where` > 0 (weighted)."""
    rng = np.random.default_rng(seed)
    p = where.ravel().astype(np.float64)
    p /= p.sum()
    cells = rng.choice(p.size, size=droplets, p=p)
    sz, sx = np.divmod(cells, h.shape[1])
    jitter = rng.random((2, droplets))
    eroded = _droplets((h / HEIGHT_SCALE).astype(np.float64), sx + jitter[0], sz + jitter[1], 3)
    return (eroded * HEIGHT_SCALE).astype(np.float32)


def grade_limit(profile, step, grade, fixed):
    """Cuts humps and fills dips until no stretch is steeper than grade:
    the road gets cuttings through crests and embankments over hollows.
    Samples where fixed is True (the flat pads at both ends) stay put."""
    rise = grade * step
    p = profile.copy()
    n = len(p)
    for _ in range(4):
        cut = p.copy()
        for i in range(1, n - 1):  # going up: never climb faster than allowed
            if not fixed[i]:
                cut[i] = min(cut[i], cut[i - 1] + rise)
        for i in range(n - 2, 0, -1):
            if not fixed[i]:
                cut[i] = min(cut[i], cut[i + 1] + rise)
        fill = p.copy()
        for i in range(1, n - 1):
            if not fixed[i]:
                fill[i] = max(fill[i], fill[i - 1] - rise)
        for i in range(n - 2, 0, -1):
            if not fixed[i]:
                fill[i] = max(fill[i], fill[i + 1] - rise)
        p = (cut + fill) * 0.5
    # Final clamp from both pinned ends towards the middle.
    for i in range(1, n - 1):
        if not fixed[i]:
            p[i] = np.clip(p[i], p[i - 1] - rise, p[i - 1] + rise)
    for i in range(n - 2, 0, -1):
        if not fixed[i]:
            p[i] = np.clip(p[i], p[i + 1] - rise, p[i + 1] + rise)
    return p


def resample(points, step):
    """Points every `step` metres along a polyline, with arc length."""
    out = []
    for (ax, az), (bx, bz) in zip(points[:-1], points[1:]):
        n = max(1, int(np.hypot(bx - ax, bz - az) / step))
        for i in range(n):
            t = i / n
            out.append((ax + (bx - ax) * t, az + (bz - az) * t))
    out.append(tuple(points[-1]))
    return np.array(out, dtype=np.float64)


def bilinear(grid, ox, oz, x, z):
    fx = np.clip((x - ox) / CELL, 0, grid.shape[1] - 1.001)
    fz = np.clip((z - oz) / CELL, 0, grid.shape[0] - 1.001)
    ix, iz = fx.astype(int), fz.astype(int)
    tx, tz = fx - ix, fz - iz
    a = grid[iz, ix] * (1 - tx) + grid[iz, ix + 1] * tx
    b = grid[iz + 1, ix] * (1 - tx) + grid[iz + 1, ix + 1] * tx
    return a * (1 - tz) + b * tz


def bake(layout):
    started = time.time()
    size_x, size_z = layout["size"]
    cx, cz = layout["center"]
    w = int(round(size_x / CELL)) + 1
    d = int(round(size_z / CELL)) + 1
    ox, oz = cx - size_x / 2, cz - size_z / 2
    xs = (ox + np.arange(w) * CELL).astype(np.float32)
    zs = (oz + np.arange(d) * CELL).astype(np.float32)
    X, Z = np.meshgrid(xs, zs)
    noise = Perlin(SEED)
    warp = Perlin(SEED + 1)

    # Road centre lines rasterised: distance to the nearest road for every cell.
    road_cells = np.zeros((d, w), dtype=bool)
    kind_cells = [np.zeros((d, w), dtype=bool) for _ in VALLEY_M]
    samples = []
    for road in layout["roads"]:
        pts = resample(road["points"], CELL * 0.5)
        samples.append(pts)
        ix = np.clip(np.round((pts[:, 0] - ox) / CELL).astype(int), 0, w - 1)
        iz = np.clip(np.round((pts[:, 1] - oz) / CELL).astype(int), 0, d - 1)
        road_cells[iz, ix] = True
        kind_cells[road["kind"]][iz, ix] = True
    road_dist, road_idx = ndimage.distance_transform_edt(~road_cells, return_indices=True)
    road_dist = road_dist.astype(np.float32) * CELL
    # How open the valley around the nearest road is: 0 on the road, 1 where
    # mountains may stand at full height.
    valley = np.ones((d, w), dtype=np.float32)
    for kind, cells in enumerate(kind_cells):
        if cells.any():
            dist = ndimage.distance_transform_edt(~cells).astype(np.float32) * CELL
            dist = ndimage.gaussian_filter(dist, 40.0)
            valley = np.minimum(valley, smoothstep(70.0, VALLEY_M[kind], dist))
    print(f"  roads rasterised ({time.time() - started:.1f} s)")

    # Domain warp: bends ridges and valleys so nothing looks grid-aligned.
    wx = X + fbm(warp, X, Z, 1 / 2600, 3) * 700
    wz = Z + fbm(warp, X + 913, Z - 577, 1 / 2600, 3) * 700

    # Rolling tundra and moraine hummocks.
    h = 8.0 + fbm(noise, wx, wz, 1 / 950, 5) * 13.0
    h += fbm(noise, X + 3000, Z, 1 / 170, 3) * 2.2

    # Mountains: high in the west, along the north and south edges, and two
    # massifs between the main road and the detour. Roads keep wide valleys.
    west = smoothstep(-1100.0, -3700.0, X)
    edges = smoothstep(4900.0, 5950.0, np.abs(Z)) * 0.75
    massif = 0.8 * np.exp(-(((X + 1600) / 650) ** 2 + ((Z - 2500) / 900) ** 2))
    massif += 0.7 * np.exp(-(((X + 1350) / 600) ** 2 + ((Z + 2900) / 850) ** 2))
    mask = np.clip(np.maximum(np.maximum(west, edges), massif), 0.0, 1.0)
    mask *= smoothstep(1400.0, 0.0, X - 1200.0)  # never in the bay
    rid = ridged(noise, wx + 5000, wz, 1 / 1700, 6)
    mountains = (rid ** 1.5) * 600.0 * mask * valley
    # Foothills: the mountain mask also lifts the ground under the peaks.
    h += mountains + mask * valley * 35.0 * fbm(noise, wx, wz + 2000, 1 / 600, 4)
    print(f"  relief ({time.time() - started:.1f} s)")

    # Frozen bay with a ragged shore and low coastal bluffs.
    bx, bz = BAY_CENTER
    rx, rz = BAY_RADII
    e = np.sqrt(((X - bx) / rx) ** 2 + ((Z - bz) / rz) ** 2)
    e = e + fbm(noise, X * 1.0, Z * 1.0, 1 / 300, 4) * 0.07
    sea = smoothstep(1.0, 0.955, e)
    h = h * (1.0 - sea) + 0.0 * sea
    h += smoothstep(1.06, 1.0, e) * (1.0 - sea) * 4.0  # bluff lip above the shore
    h = h.astype(np.float32)

    h = hydraulic_erosion(h, mask * valley + 0.02, DROPLETS, SEED)
    print(f"  hydraulic erosion ({time.time() - started:.1f} s)")
    h = thermal_erosion(h, 25, CELL * 0.9)  # rock holds up to ~42 degrees
    # Wind-blown snow fills hollows and softens crests a little.
    soft = ndimage.gaussian_filter(h, 1.2)
    h = h * 0.6 + soft * 0.4
    print(f"  erosion ({time.time() - started:.1f} s)")

    # Roads: each follows the ground, smoothed along its length so grades stay
    # drivable, and is flat across its width.
    road_h = np.zeros((d, w), dtype=np.float32)
    road_kind = np.zeros((d, w), dtype=np.float32)
    # Every road meeting at a node arrives at the same height.
    soft_h = ndimage.gaussian_filter(h, 12.0)
    node_h = {name: float(bilinear(soft_h, ox, oz, np.array([p[0]]), np.array([p[1]]))[0])
              for name, p in layout["nodes"].items()}
    step = CELL * 0.5
    for road, pts in zip(layout["roads"], samples):
        ground = bilinear(h, ox, oz, pts[:, 0], pts[:, 1])
        smooth = ndimage.gaussian_filter1d(ground, sigma=60.0 / step, mode="nearest")
        # Flat across the pads at both ends, at the node height; the climb
        # starts where the pad ends.
        along = np.arange(len(smooth)) * step
        pad = PAD_RADIUS + PAD_SHOULDER
        at_a = along <= pad
        at_b = along[-1] - along <= pad
        smooth[at_a] = node_h[road["from"]]
        smooth[at_b] = node_h[road["to"]]
        smooth = grade_limit(smooth, step, MAX_GRADE, at_a | at_b)
        soft = ndimage.gaussian_filter1d(smooth, sigma=12.0 / step, mode="nearest")
        smooth = np.where(at_a | at_b, smooth, soft)
        ix = np.clip(np.round((pts[:, 0] - ox) / CELL).astype(int), 0, w - 1)
        iz = np.clip(np.round((pts[:, 1] - oz) / CELL).astype(int), 0, d - 1)
        road_h[iz, ix] = smooth
        road_kind[iz, ix] = road["kind"] / 2.0
    near_h = road_h[road_idx[0], road_idx[1]]
    near_kind = road_kind[road_idx[0], road_idx[1]]
    blend = smoothstep(ROAD_HALF, ROAD_HALF + ROAD_SHOULDER, road_dist)
    h = near_h * (1.0 - blend) + h * blend

    # Pads at every node.
    for name, (px, pz) in layout["nodes"].items():
        pad_h = node_h[name]  # the height every road arrives at
        dist = np.hypot(X - px, Z - pz)
        t = smoothstep(PAD_RADIUS, PAD_RADIUS + PAD_SHOULDER, dist)
        h = pad_h * (1.0 - t) + h * t
    print(f"  roads and pads ({time.time() - started:.1f} s)")

    # Masks.
    road = 1.0 - smoothstep(ROAD_HALF * 0.6, ROAD_HALF * 1.25, road_dist)
    ice = sea * (1.0 - road)
    # Rock exposure: convex crests and steep faces lose their snow to the wind.
    gz, gx = np.gradient(h, CELL)
    slope = np.sqrt(gx * gx + gz * gz)
    curv = -ndimage.laplace(ndimage.gaussian_filter(h, 2.0)) / (CELL * CELL)
    rock = np.clip(curv * 6.0, 0.0, 1.0) * smoothstep(0.25, 0.6, slope)
    rock = np.maximum(rock, smoothstep(0.75, 1.1, slope))
    rock *= 1.0 - road
    rgba = np.stack([road, ice, near_kind * (road > 0.01), rock], axis=-1)
    rgba = np.clip(np.round(rgba * 255.0), 0, 255).astype(np.uint8)

    print(f"  heights {h.min():.1f}..{h.max():.1f} m, {w}x{d} samples ({time.time() - started:.1f} s)")
    return h.astype(np.float32), rgba, w, d


def main():
    layout = json.load(open(sys.argv[1]))
    out = sys.argv[2]
    h, rgba, w, d = bake(layout)
    # 1/32 m steps: invisible, and the zeroed low bits let the resource
    # compress to about half.
    (np.round(h * 32.0) / 32.0).astype(np.float32).tofile(f"{out}/height.f32")
    rgba.tofile(f"{out}/mask.rgba")
    json.dump({"width": w, "depth": d, "cell": CELL, "layout_hash": layout["layout_hash"]},
              open(f"{out}/meta.json", "w"))


if __name__ == "__main__":
    main()
