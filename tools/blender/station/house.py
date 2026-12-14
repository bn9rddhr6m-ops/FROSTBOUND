"""Living house of polar station NORD-7: detailed geometry from the floor plan.

Everything is built in GAME coordinates (x east, y up, z south, metres; the
origin is the region entry node) and turned to Blender's z-up at the end, so
the exported glTF lands in Godot exactly where the game expects it.

Materials are only named slots (red_panel, plaster, ...): the game assigns its
photo-scanned surfaces to them by name. UV0 is a box projection in metres
(the game scales it per surface); UV1 is an atlas for the baked masks.
Objects named '*-colonly' become collision in Godot.
"""
import json
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'kv4_mammoth'))
from lib import Part  # noqa: E402  (bevelled primitive accumulator)

V = Vector
ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
PLAN = json.load(open(os.path.join(ROOT, 'resources', 'station', 'nord7_house.json')))

RX, RZ, RW, RD = PLAN['rect']
X0, X1, Z0, Z1 = RX, RX + RW, RZ, RZ + RD
F = PLAN['floor']
WALL = PLAN['wall']
TOP = F + WALL
TO = PLAN['t_out']
TI = PLAN['t_in']
DW = PLAN['door_w']
DH = PLAN['door_h']
SILL = PLAN['sill']
HEAD = PLAN['head']
RISE = PLAN['roof_rise']
OVER = PLAN['roof_overhang']
XI0, XI1, ZI0, ZI1 = X0 + TO / 2, X1 - TO / 2, Z0 + TO / 2, Z1 - TO / 2
NAMES = {'xi0': XI0, 'xi1': XI1, 'zi0': ZI0, 'zi1': ZI1}
DADO = 1.2


def val(v):
    return NAMES[v] if isinstance(v, str) else float(v)


# --- materials: named slots only ------------------------------------------------

_mats = {}


def M(name):
    if name not in _mats:
        m = bpy.data.materials.new(name)
        _mats[name] = m
    return _mats[name]


class Parts:
    """One Part per (material, bevel); collision boxes kept separately."""

    def __init__(self, prefix):
        self.prefix = prefix
        self.parts = {}
        self.col = Part(prefix + '_collision-colonly', M('collision'), smooth=False)

    def __call__(self, mat, bevel=0.0, seg=2):
        k = (mat, bevel)
        if k not in self.parts:
            name = '%s_%s%s' % (self.prefix, mat, '_b%d' % int(bevel * 1000) if bevel else '')
            self.parts[k] = Part(name, M(mat), bevel, seg, angle=40)
        return self.parts[k]

    def collide(self, lo, hi):
        self.col.box_mm(lo, hi)

    def done(self):
        obs = [p.done() for p in self.parts.values()]
        col = self.col.done()
        return [o for o in obs if o], col


bpy.ops.wm.read_factory_settings(use_empty=True)
P = Parts('house')
rng = random.Random(7)


# --- small helpers --------------------------------------------------------------

def bx(mat, lo, hi, bevel=0.0, collide=False):
    lo, hi = V(lo), V(hi)
    lo, hi = V((min(lo.x, hi.x), min(lo.y, hi.y), min(lo.z, hi.z))), V((max(lo.x, hi.x), max(lo.y, hi.y), max(lo.z, hi.z)))
    if min(hi - lo) <= 1e-4:
        return
    P(mat, bevel).box_mm(lo, hi)
    if collide:
        P.collide(lo, hi)


def tube(mat, a, b, r, segs=12):
    P(mat).tube(a, b, r, segs)


def prism(mat, pts, axis, a0, a1, bevel=0.0):
    """Extrude a 2D polygon `pts` (in the two other axes, in order) from a0 to a1 along axis 0/1/2."""
    o = [i for i in range(3) if i != axis]
    verts = []
    for a in (a0, a1):
        for (u, v) in pts:
            p = [0.0, 0.0, 0.0]
            p[axis] = a
            p[o[0]] = u
            p[o[1]] = v
            verts.append(p)
    n = len(pts)
    faces = [list(range(n))[::-1], list(range(n, 2 * n))]
    for i in range(n):
        j = (i + 1) % n
        faces.append([i, j, n + j, n + i])
    P(mat, bevel).raw(verts, faces)


# --- piles, frame, floor ----------------------------------------------------------

def build_frame():
    # Ring beam: I-sections round the edge and across every 2.2 m.
    def ibeam(a, b, y):
        a, b = V(a), V(b)
        along_x = abs(b.x - a.x) > abs(b.z - a.z)
        h, w, tf, tw = 0.24, 0.16, 0.016, 0.01
        lo = V((min(a.x, b.x), y - h, min(a.z, b.z)))
        hi = V((max(a.x, b.x), y, max(a.z, b.z)))
        if along_x:
            bx('painted_metal', (lo.x, y - tf, a.z - w / 2), (hi.x, y, a.z + w / 2), 0.003)
            bx('painted_metal', (lo.x, y - h, a.z - w / 2), (hi.x, y - h + tf, a.z + w / 2), 0.003)
            bx('painted_metal', (lo.x, y - h, a.z - tw / 2), (hi.x, y, a.z + tw / 2))
        else:
            bx('painted_metal', (a.x - w / 2, y - tf, lo.z), (a.x + w / 2, y, hi.z), 0.003)
            bx('painted_metal', (a.x - w / 2, y - h, lo.z), (a.x + w / 2, y - h + tf, hi.z), 0.003)
            bx('painted_metal', (a.x - tw / 2, y - h, lo.z), (a.x + tw / 2, y, hi.z))
    yb = F - 0.16
    for z in (Z0 + 0.08, (Z0 + Z1) / 2, Z1 - 0.08):
        ibeam((X0, 0, z), (X1, 0, z), yb)
    x = X0 + 0.08
    xs = []
    while x < X1:
        xs.append(x)
        x += 2.2
    xs[-1] = X1 - 0.08
    for x in xs:
        ibeam((x, 0, Z0), (x, 0, Z1), yb - 0.24)
    # Piles: pipe, base plate on a footing, cap plate under the beam.
    piles = [(x, z) for x in xs for z in (Z0 + 0.08, (Z0 + Z1) / 2, Z1 - 0.08)]
    for (x, z) in piles:
        P('painted_metal', 0.004).cyl((x, (yb - 0.48 - 0.6) / 2, z), 0.108, yb - 0.48 + 0.6, 'Y', 20)
        bx('painted_metal', (x - 0.16, yb - 0.5, z - 0.16), (x + 0.16, yb - 0.48, z + 0.16), 0.003)
        P('concrete', 0.01).cyl((x, -0.05, z), 0.3, 0.3, 'Y', 20)
        for k in range(4):
            a = k * math.pi / 2 + math.pi / 4
            P('dark_steel').cyl((x + math.cos(a) * 0.12, yb - 0.47, z + math.sin(a) * 0.12), 0.014, 0.03, 'Y', 6)
        P.collide((x - 0.11, -0.3, z - 0.11), (x + 0.11, yb - 0.48, z + 0.11))
    # X-bracing between piles along the long sides.
    for z in (Z0 + 0.08, Z1 - 0.08):
        for i in range(len(xs) - 1):
            a, b = xs[i], xs[i + 1]
            tube('steel', (a, 0.15, z), (b, yb - 0.55, z), 0.012, 8)
            tube('steel', (b, 0.15, z), (a, yb - 0.55, z), 0.012, 8)
            P('dark_steel').cyl(((a + b) / 2, (0.15 + yb - 0.55) / 2, z), 0.02, 0.12, 'Y', 8)
    # Corrugated steel deck under the floor, edge channel.
    bx('painted_metal', (X0, F - 0.32, Z0), (X1, F - 0.3, Z1))
    for z in (Z0, Z1):
        bx('painted_metal', (X0 - 0.02, F - 0.3, z - 0.02), (X1 + 0.02, F - 0.02, z + 0.02), 0.004)
    for x in (X0, X1):
        bx('painted_metal', (x - 0.02, F - 0.3, Z0 - 0.02), (x + 0.02, F - 0.02, Z1 + 0.02), 0.004)
    bx('floor_boards', (X0, F - 0.3, Z0), (X1, F - 0.02, Z1), 0.0, True)


# --- outer walls --------------------------------------------------------------------

def openings(side):
    o = PLAN['outer'][side]
    cuts = [(a, b, F + SILL, F + HEAD, 'w') for (a, b) in o['windows']]
    cuts += [(a, b, F, F + DH, 'd') for (a, b) in o['doors']]
    return sorted(cuts)


def wall_side(side):
    """Outer wall for a side: (constant coord, outward sign, along-axis lo/hi)."""
    return {
        'south': ('z', Z0, -1, X0, X1),
        'north': ('z', Z1, 1, X0, X1),
        'west': ('x', X0, -1, Z0, Z1),
        'east': ('x', X1, 1, Z0, Z1),
    }[side]


def P3(axis, c, u, y):
    """Point on a wall plane: axis 'z' -> (u, y, c); 'x' -> (c, y, u)."""
    return V((u, y, c)) if axis == 'z' else V((c, y, u))


def wbox(mat, axis, c0, c1, u0, u1, y0, y1, bevel=0.0, collide=False):
    if axis == 'z':
        bx(mat, (u0, y0, c0), (u1, y1, c1), bevel, collide)
    else:
        bx(mat, (c0, y0, u0), (c1, y1, u1), bevel, collide)


def build_outer_walls():
    for side in ('south', 'north', 'west', 'east'):
        axis, c, out, lo, hi = wall_side(side)
        cuts = openings(side)
        pieces = []
        u = lo
        for (a, b, y0, y1, kind) in cuts:
            pieces.append((u, a, F, TOP))
            pieces.append((a, b, F, y0))
            pieces.append((a, b, y1, TOP))
            u = b
        pieces.append((u, hi, F, TOP))
        ci = c - out * TO / 2   # inner face
        co = c + out * TO / 2   # outer face
        for (u0, u1, y0, y1) in pieces:
            if u1 - u0 < 0.005 or y1 - y0 < 0.005:
                continue
            # Panel core and the insulation; ribs and lining added below.
            wbox('red_panel', axis, min(ci, co), max(ci, co), u0, u1, y0, y1, 0.0, True)
            ribs(axis, co, out, u0, u1, y0, y1)
            lining(axis, ci - out * 0.012, ci, -out, max(u0, lo + TO / 2), min(u1, hi - TO / 2), y0, y1)
        # Panel seams every metre and base/eave flashings.
        u = lo + 1.0
        while u < hi - 0.3:
            if not any(a - 0.05 < u < b + 0.05 for (a, b, *_r) in cuts):
                wbox('red_panel', axis, co, co + out * 0.022, u - 0.02, u + 0.02, F - 0.05, TOP, 0.004)
            u += 1.0
        drip = [(0, 0), (0.0, 0.06), (0.05, 0.0)]
        wbox('flashing', axis, co, co + out * 0.035, lo - 0.03, hi + 0.03, F - 0.12, F - 0.06, 0.004)
        wbox('flashing', axis, co, co + out * 0.03, lo - 0.03, hi + 0.03, TOP - 0.1, TOP + 0.02, 0.004)
        for (a, b, y0, y1, kind) in cuts:
            if kind == 'w':
                window(axis, c, out, a, b, y0, y1, side)
            else:
                outer_door(axis, c, out, a, b)
    # Corner flashings.
    for (x, z, sx, sz) in ((X0, Z0, -1, -1), (X1, Z0, 1, -1), (X0, Z1, -1, 1), (X1, Z1, 1, 1)):
        bx('flashing', (x + sx * TO / 2 - (0.0 if sx > 0 else 0.03), F - 0.12, z + sz * TO / 2 - sz * 0.15 - (0.0 if sz < 0 else 0.0)),
           (x + sx * TO / 2 + (0.03 if sx > 0 else 0.0), TOP + 0.02, z + sz * TO / 2), 0.004)
        bx('flashing', (x + sx * TO / 2 - sx * 0.15, F - 0.12, z + sz * TO / 2 - (0.0 if sz > 0 else 0.03)),
           (x + sx * TO / 2, TOP + 0.02, z + sz * TO / 2 + (0.03 if sz > 0 else 0.0)), 0.004)


def ribs(axis, co, out, u0, u1, y0, y1):
    """Trapezoid ribs of the sandwich panel on the outer face, every 0.25 m."""
    step = 0.25
    u = math.ceil((u0 + 0.06) / step) * step
    while u < u1 - 0.06:
        b, t, h = 0.035, 0.016, 0.017
        if axis == 'z':
            pts = [(u - b, co), (u + b, co), (u + t, co + out * h), (u - t, co + out * h)]
            # polygon in (x, z) plane, extruded along y
            prism('red_panel', [(p[0], p[1]) for p in pts] if out < 0 else [(p[0], p[1]) for p in pts][::-1], 1, y0, y1)
        else:
            pts = [(co, u - b), (co, u + b), (co + out * h, u + t), (co + out * h, u - t)]
            prism('red_panel', pts if out > 0 else pts[::-1], 1, y0, y1)
        u += step


def lining(axis, c0, c1, facing, u0, u1, y0, y1, wet=False):
    """Inner finish on a wall face: painted dado, rail, plaster; tiles in the washroom."""
    if u1 - u0 < 0.005 or y1 - y0 < 0.005:
        return
    lo_c, hi_c = min(c0, c1), max(c0, c1)
    split = F + (1.8 if wet else DADO)
    lowm = 'tiles' if wet else 'wall_paint'
    if y0 < split:
        wbox(lowm, axis, lo_c, hi_c, u0, u1, y0, min(y1, split))
    if y1 > split:
        wbox('plaster', axis, lo_c, hi_c, u0, u1, max(y0, split), y1)
    face = c0 if facing * (c0 - c1) > 0 else c1
    if not wet and y0 < split < y1:
        wbox('dark_paint', axis, face, face + facing * 0.018, u0, u1, split - 0.025, split + 0.025, 0.005)
    if y0 <= F + 0.01:
        wbox('dark_paint', axis, face, face + facing * 0.022, u0, u1, F, F + 0.09, 0.006)
    if y1 >= TOP - 0.01:
        wbox('white_trim', axis, face, face + facing * 0.04, u0, u1, TOP - 0.06, TOP, 0.008)


def window(axis, c, out, a, b, y0, y1, side):
    co = c + out * TO / 2
    ci = c - out * TO / 2
    fd = c + out * 0.02           # frame plane, a little out of the wall's middle
    t = 0.065
    # Reveals lined with flashing outside, plaster inside.
    for (u0, u1, v0, v1) in ((a, a + 0.0, y0, y1), (b, b, y0, y1)):
        pass
    wbox('flashing', axis, min(fd, co), max(fd, co), a - 0.0, a + 0.02, y0, y1)
    wbox('flashing', axis, min(fd, co), max(fd, co), b - 0.02, b, y0, y1)
    wbox('flashing', axis, min(fd, co), max(fd, co), a, b, y1 - 0.02, y1)
    wbox('plaster', axis, min(fd, ci), max(fd, ci), a, a + 0.015, y0, y1)
    wbox('plaster', axis, min(fd, ci), max(fd, ci), b - 0.015, b, y0, y1)
    wbox('plaster', axis, min(fd, ci), max(fd, ci), a, b, y1 - 0.015, y1)
    # Sloped outer sill with a drip, inner sill board.
    if axis == 'z':
        pts = [(y0 - 0.005, fd), (y0 + 0.02, fd), (y0 - 0.02, co + out * 0.07), (y0 - 0.045, co + out * 0.07)]
        pts = [(p[0], p[1]) for p in pts]
        prism('flashing', pts if out > 0 else pts[::-1], 0, a - 0.05, b + 0.05)
    else:
        pts = [(fd, y0 - 0.005), (fd, y0 + 0.02), (co + out * 0.07, y0 - 0.02), (co + out * 0.07, y0 - 0.045)]
        prism('flashing', pts if out < 0 else pts[::-1], 2, a - 0.05, b + 0.05)
    wbox('white_trim', axis, min(fd, ci - out * 0.06), max(fd, ci - out * 0.06), a - 0.05, b + 0.05, y0 - 0.03, y0, 0.006)
    # Frame, two sashes, glass with frost.
    f0, f1 = min(fd - out * 0.035, fd + out * 0.035), max(fd - out * 0.035, fd + out * 0.035)
    wbox('window_frame', axis, f0, f1, a, b, y0, y0 + t, 0.006)
    wbox('window_frame', axis, f0, f1, a, b, y1 - t, y1, 0.006)
    wbox('window_frame', axis, f0, f1, a, a + t, y0, y1, 0.006)
    wbox('window_frame', axis, f0, f1, b - t, b, y0, y1, 0.006)
    m = (a + b) / 2
    wbox('window_frame', axis, f0, f1, m - 0.03, m + 0.03, y0, y1, 0.006)
    s0, s1 = min(fd - out * 0.025, fd + out * 0.015), max(fd - out * 0.025, fd + out * 0.015)
    for (sa, sb) in ((a + t, m - 0.03), (m + 0.03, b - t)):
        st = 0.045
        wbox('window_frame', axis, s0, s1, sa, sb, y0 + t, y0 + t + st, 0.005)
        wbox('window_frame', axis, s0, s1, sa, sb, y1 - t - st, y1 - t, 0.005)
        wbox('window_frame', axis, s0, s1, sa, sa + st, y0 + t, y1 - t, 0.005)
        wbox('window_frame', axis, s0, s1, sb - st, sb, y0 + t, y1 - t, 0.005)
        g = fd - out * 0.005
        wbox('glass', axis, g - 0.003, g + 0.003, sa + st, sb - st, y0 + t + st, y1 - t - st)
        g2 = fd + out * 0.012
        wbox('frost', axis, g2 - 0.002, g2 + 0.002, sa + st, sb - st, y0 + t + st, y1 - t - st)
        # Handle on the inside.
        hp = P3(axis, fd - out * 0.04, sb - 0.025 if sa < m else sa + 0.025, (y0 + y1) / 2)
        bx('steel', hp - V((0.012, 0.06, 0.012)), hp + V((0.012, 0.06, 0.012)), 0.004)
    # Curtains inside: two gathered panels on a rod.
    curtain(axis, ci - out * 0.12, out, a - 0.25, b + 0.25, y1 + 0.18)
    # Cast-iron radiator under the window.
    radiator(axis, ci - out * 0.11, out, (a + b) / 2, min(1.0, (b - a) * 0.8))


def curtain(axis, c, out, a, b, y_top):
    tube('steel', P3(axis, c, a - 0.05, y_top), P3(axis, c, b + 0.05, y_top), 0.009, 8)
    for (u0, u1) in ((a, a + (b - a) * 0.22), (b - (b - a) * 0.22, b)):
        bm = P('curtain').bm
        nx, ny = 18, 10
        drop = y_top - 0.02 - (F + 0.55)
        verts = []
        for j in range(ny + 1):
            yy = y_top - 0.02 - drop * j / ny
            for i in range(nx + 1):
                uu = u0 + (u1 - u0) * i / nx
                fold = 0.035 * math.sin(i / nx * math.pi * 6) * (0.7 + 0.3 * j / ny)
                p = P3(axis, c - out * fold, uu, yy)
                verts.append(bm.verts.new(p))
        for j in range(ny):
            for i in range(nx):
                k = j * (nx + 1) + i
                bm.faces.new((verts[k], verts[k + 1], verts[k + nx + 2], verts[k + nx + 1]))


def radiator(axis, c, out, mid, width):
    n = max(4, int(width / 0.085))
    y0, y1 = F + 0.18, F + 0.72
    u = mid - n * 0.085 / 2
    for i in range(n):
        uu = u + i * 0.085 + 0.0425
        wbox('radiator', axis, min(c, c - out * 0.1), max(c, c - out * 0.1), uu - 0.034, uu + 0.034, y0, y1, 0.012)
    for yy in (y0 + 0.06, y1 - 0.06):
        p0 = P3(axis, c - out * 0.05, u, yy)
        p1 = P3(axis, c - out * 0.05, u + n * 0.085, yy)
        tube('radiator', p0, p1, 0.022, 10)
    # Feed pipes down to the floor.
    for uu in (u - 0.06, u + n * 0.085 + 0.06):
        tube('radiator', P3(axis, c - out * 0.05, uu, F), P3(axis, c - out * 0.05, uu, y1 - 0.06), 0.013, 8)
    for (uu, yy) in ((u - 0.06, y1 - 0.06), (u + n * 0.085 + 0.06, y0 + 0.06)):
        tube('radiator', P3(axis, c - out * 0.05, uu, yy), P3(axis, c - out * 0.05, u if uu < u else u + n * 0.085, yy), 0.013, 8)


def outer_door(axis, c, out, a, b):
    co = c + out * TO / 2
    ci = c - out * TO / 2
    w = b - a
    # Steel frame through the wall thickness.
    for (u0, u1) in ((a, a + 0.07), (b - 0.07, b)):
        wbox('painted_metal', axis, min(ci, co + out * 0.02), max(ci, co + out * 0.02), u0, u1, F, F + DH + 0.07, 0.006)
    wbox('painted_metal', axis, min(ci, co + out * 0.02), max(ci, co + out * 0.02), a, b, F + DH, F + DH + 0.07, 0.006)
    wbox('dark_steel', axis, min(ci, co), max(ci, co), a, b, F - 0.02, F + 0.015, 0.004)   # threshold
    # Canopy over the door with brackets.
    cz0, cz1 = co, co + out * 1.0
    wbox('painted_metal', axis, min(cz0, cz1), max(cz0, cz1), a - 0.45, b + 0.45, F + DH + 0.55, F + DH + 0.6, 0.006)
    for uu in (a - 0.35, b + 0.35):
        p0 = P3(axis, co, uu, F + DH + 0.15)
        p1 = P3(axis, co + out * 0.95, uu, F + DH + 0.55)
        tube('painted_metal', p0, p1, 0.018, 8)
    snow_slab(axis, cz0 + out * 0.02, cz1 + out * 0.06, a - 0.5, b + 0.5, F + DH + 0.6, 0.12)
    # The door leaf, open into the room: hinges at u=a.
    door_leaf(axis, c, -out, a + 0.07, b - 0.07, 'door_steel', 0.06, 80.0, steel=True)


def door_leaf(axis, c, push, a, b, mat, thick, angle, steel=False):
    """Leaf hinged at u=a, swung `angle` degrees towards `push` (a unit +-1 across the wall)."""
    w = b - a
    ang = math.radians(angle)
    hinge = P3(axis, c, a, F + 0.01)
    along = V((1, 0, 0)) if axis == 'z' else V((0, 0, 1))
    across = V((0, 0, 1)) if axis == 'z' else V((1, 0, 0))
    d = (along * math.cos(ang) + across * push * math.sin(ang)).normalized()
    n = d.cross(V((0, 1, 0))).normalized()
    R = Matrix((d, V((0, 1, 0)), n)).transposed()
    h = DH - 0.03
    def leaf_box(m, cu, cy, su, sy, sn, bev):
        center = hinge + d * cu + V((0, cy, 0))
        P(m, bev).box(center, (su, sy, sn), R)
    leaf_box(mat, w / 2, h / 2, w, h, thick, 0.006)
    # Panels (raised on steel, recessed frames on wood) on both faces.
    for s in (-1, 1):
        for (py, ph) in ((h * 0.27, h * 0.38), (h * 0.73, h * 0.38)):
            leaf_box(mat, w / 2, py, w - 0.2, ph, thick + (0.012 if steel else -0.012) * 1 + 0.0, 0.01)
    # Handle, lock plate, hinges.
    for s in (-1, 1):
        hp = hinge + d * (w - 0.08) + V((0, 1.0, 0)) + n * s * (thick / 2 + 0.03)
        P('steel', 0.003).box(hp, (0.03, 0.2, 0.012), R)
        P('steel', 0.004).box(hp + d * -0.06 + n * s * 0.02 + V((0, 0.07, 0)), (0.13, 0.022, 0.022), R)
    for hy in (0.25, h - 0.25):
        P('dark_steel').cyl(hinge + V((0, hy, 0)), 0.014, 0.12, 'Y', 10)


def snow_slab(axis, c0, c1, u0, u1, y, depth):
    """Soft snow on a small flat top (canopies, sills)."""
    bm = P('snow').bm
    nu, nc = 12, 5
    verts = []
    for j in range(nc + 1):
        for i in range(nu + 1):
            fu = i / nu
            fc = j / nc
            h = depth * (math.sin(fu * math.pi) ** 0.35) * (math.sin(fc * math.pi) ** 0.35)
            h *= 0.8 + 0.4 * noise.noise(V((u0 + fu * 3.1, c0 * 2.0, fc * 2.7)))
            p = P3(axis, c0 + (c1 - c0) * fc, u0 + (u1 - u0) * fu, y + max(0.0, h))
            verts.append(bm.verts.new(p))
    for j in range(nc):
        for i in range(nu):
            k = j * (nu + 1) + i
            bm.faces.new((verts[k], verts[k + 1], verts[k + nu + 2], verts[k + nu + 1]))


# --- roof ------------------------------------------------------------------------------

def build_roof():
    zc = (Z0 + Z1) / 2
    half = (Z1 - Z0) / 2 + OVER
    xa, xb = X0 - OVER, X1 + OVER
    # Rafters: steel channels under the sheets (seen at the eaves), ridge beam.
    for side in (-1, 1):
        ze = zc + side * half
        # Corrugated sheet: sine profile along x, flat down the slope.
        bm = P('roof_sheet').bm
        period, amp = 0.076, 0.009
        n = int((xb - xa) / (period / 8))
        top_v, eave_v = [], []
        for i in range(n + 1):
            x = xa + (xb - xa) * i / n
            off = amp * math.sin(2 * math.pi * x / period)
            top_v.append(bm.verts.new((x, TOP + RISE + 0.08 + off, zc)))
            eave_v.append(bm.verts.new((x, TOP + 0.08 - OVER * RISE / ((Z1 - Z0) / 2) + off, ze)))
        for i in range(n):
            f = (top_v[i], top_v[i + 1], eave_v[i + 1], eave_v[i]) if side > 0 else (eave_v[i], eave_v[i + 1], top_v[i + 1], top_v[i])
            bm.faces.new(f)
        # Underside (seen from below the eaves) as a flat sheet.
        ue = TOP + 0.06 - OVER * RISE / ((Z1 - Z0) / 2)
        q = [V((xa, TOP + RISE + 0.06, zc)), V((xb, TOP + RISE + 0.06, zc)), V((xb, ue, ze)), V((xa, ue, ze))]
        P('roof_under').raw(q, [[0, 1, 2, 3] if side < 0 else [3, 2, 1, 0]])
        # Gutter and brackets along the eave, downpipes at both ends.
        gy = ue - 0.06
        P('flashing', 0.002).cyl(((xa + xb) / 2, gy, ze + side * 0.08), 0.065, xb - xa, 'X', 16)
        for x in (xa + 0.3, X0 + 3, X0 + 6, X0 + 9, X0 + 12, xb - 0.3):
            tube('flashing', (x, gy + 0.06, ze - side * 0.02), (x, gy - 0.05, ze + side * 0.15), 0.008, 6)
        for x in (X0 + 0.25, X1 - 0.25):
            tube('flashing', (x, gy, ze + side * 0.08), (x, gy - 0.25, ze - side * (OVER - 0.12)), 0.045, 12)
            tube('flashing', (x, gy - 0.25, ze - side * (OVER - 0.12)), (x, F - 0.2, ze - side * (OVER - 0.12)), 0.045, 12)
        # Fascia board.
        bx('flashing', (xa, ue - 0.18, ze - 0.012), (xb, ue + 0.02, ze + 0.012), 0.004)
        # Icicles hanging from the gutter.
        x = xa + 0.2
        while x < xb - 0.2:
            L = rng.uniform(0.05, 0.5) * (1.0 if rng.random() < 0.7 else 0.3)
            P('ice').cyl((x, gy - 0.065 - L / 2, ze + side * 0.08), 0.02 + L * 0.03, L, 'Y', 6, r2=0.002)
            x += rng.uniform(0.15, 0.7)
        snow_roof(side, zc, half, xa, xb)
    # Ridge cap.
    for side in (-1, 1):
        pts = [(TOP + RISE + 0.1, zc), (TOP + RISE + 0.13, zc), (TOP + RISE + 0.13 - 0.06, zc + side * 0.18), (TOP + RISE + 0.1 - 0.06, zc + side * 0.18)]
        prism('flashing', [(p[0], p[1]) for p in pts][::(1 if side < 0 else -1)], 0, xa - 0.02, xb + 0.02)
    # Gables: ribbed red panels up to the roof line, barge boards.
    for (x, out) in ((X0, -1), (X1, 1)):
        n = 22
        for i in range(n):
            za = Z0 + (Z1 - Z0) * i / n
            zb = Z0 + (Z1 - Z0) * (i + 1) / n
            hz = RISE * (1 - abs((za + zb) / 2 - zc) / ((Z1 - Z0) / 2))
            bx('red_panel', (x - TO / 2, TOP, za), (x + TO / 2, TOP + hz + 0.02, zb))
        for side in (-1, 1):
            a = V((x + out * 0.05, TOP + RISE + 0.1, zc))
            b = V((x + out * 0.05, TOP + 0.1 - OVER * RISE / ((Z1 - Z0) / 2), zc + side * half))
            d = b - a
            Rm = Matrix((d.normalized(), V((1, 0, 0)).cross(d.normalized()) * -out, V((1, 0, 0)))).transposed()
            P('flashing', 0.004).box((a + b) / 2, (d.length, 0.2, 0.03), None if False else Matrix((d.normalized(), V((0, 1, 0)) - d.normalized() * d.normalized().y, V((1, 0, 0)))).transposed().normalized() if False else None)
            barge(a, b)
    # Chimney through the roof over the stove: pipe, flashing boot, cap.
    cx, cz = PLAN['chimney']
    yroof = TOP + RISE * (1 - abs(cz - zc) / ((Z1 - Z0) / 2)) + 0.08
    P('dark_steel', 0.003).cyl((cx, TOP + (yroof + 1.4 - TOP) / 2, cz), 0.1, yroof + 1.4 - TOP, 'Y', 20)
    P('dark_steel', 0.003).cyl((cx, yroof + 1.45, cz), 0.2, 0.05, 'Y', 20)
    for k in range(3):
        a = k * 2 * math.pi / 3
        tube('dark_steel', (cx + math.cos(a) * 0.1, yroof + 1.3, cz + math.sin(a) * 0.1), (cx + math.cos(a) * 0.18, yroof + 1.42, cz + math.sin(a) * 0.18), 0.008, 6)
    P('flashing', 0.003).cyl((cx, yroof + 0.08, cz), 0.25, 0.16, 'Y', 20, r2=0.11)
    tube('soot', (cx, yroof + 1.42, cz), (cx, yroof + 1.43, cz), 0.098, 16)
    # Aerial on the ridge with guy wires.
    ax_ = X1 - 0.6
    tube('steel', (ax_, TOP + RISE + 0.1, zc), (ax_, TOP + RISE + 3.2, zc), 0.022, 10)
    for k in range(3):
        a = k * 2 * math.pi / 3
        tube('steel', (ax_, TOP + RISE + 2.4, zc), (ax_ + math.cos(a) * 1.2, TOP + RISE - 0.3, zc + math.sin(a) * 1.4), 0.003, 4)
    for k in range(4):
        tube('steel', (ax_ - 0.5 + k * 0.0, TOP + RISE + 2.6 + k * 0.15, zc), (ax_ + 0.5, TOP + RISE + 2.6 + k * 0.15, zc), 0.006, 6)


def barge(a, b):
    d = b - a
    L = d.length
    t = d.normalized()
    s = V((1, 0, 0))
    u = s.cross(t).normalized()
    R = Matrix((t, u, s)).transposed()
    P('flashing', 0.004).box((a + b) / 2 - u * 0.08, (L, 0.2, 0.03), R)


def snow_roof(side, zc, half, xa, xb):
    """Snow on one roof slope: soft thickness, wind-scoured edges, a cornice
    overhanging the eave and drooping."""
    bm = P('snow').bm
    nx, nz = 64, 14
    verts = []
    zr = zc + side * 0.12
    ze = zc + side * (half + 0.12)
    for j in range(nz + 1):
        fz = j / nz
        for i in range(nx + 1):
            fx = i / nx
            x = xa + 0.05 + (xb - xa - 0.1) * fx
            z = zr + (ze - zr) * fz
            ry = TOP + RISE + 0.1 - (RISE + OVER * RISE / ((Z1 - Z0) / 2)) * (abs(z - zc) / half)
            depth = 0.22 + 0.08 * noise.noise(V((x * 0.35, z * 0.5, 1.7))) + 0.05 * noise.noise(V((x * 1.7, z * 1.9, 3.1)))
            edge_x = min(fx, 1 - fx) * (xb - xa)
            depth *= min(1.0, edge_x / 0.35) ** 0.5
            depth *= min(1.0, fz / 0.03 + 0.2)
            y = ry + 0.02 + depth
            if fz > 0.93:
                # Cornice: snow creeps past the eave and curls down.
                k = (fz - 0.93) / 0.07
                y -= k * k * (0.18 + 0.1 * noise.noise(V((x * 0.9, 0.3, 5.0))))
            verts.append(bm.verts.new((x, y, z)))
    for j in range(nz):
        for i in range(nx):
            k = j * (nx + 1) + i
            f = (verts[k], verts[k + 1], verts[k + nx + 2], verts[k + nx + 1])
            bm.faces.new(f if side > 0 else f[::-1])
    # Thickness at the eave: a lip down to the sheets.
    row = [verts[nz * (nx + 1) + i] for i in range(nx + 1)]
    low = [bm.verts.new((v.co.x, v.co.y - 0.12, v.co.z - side * 0.04)) for v in row]
    for i in range(nx):
        f = (row[i], row[i + 1], low[i + 1], low[i])
        bm.faces.new(f[::-1] if side > 0 else f)


# --- inner walls, floors, ceilings --------------------------------------------------------

def build_interior():
    for w in PLAN['inner']:
        axis = 'x' if w['axis'] == 'x' else 'z'
        at = float(w['at'])
        a, b = val(w['from']), val(w['to'])
        doors = sorted(w['doors'])
        pieces = []
        u = a
        for d in doors:
            pieces.append((u, d - DW / 2, F, TOP))
            pieces.append((d - DW / 2, d + DW / 2, F + DH, TOP))
            inner_door(axis, at, d)
            u = d + DW / 2
        pieces.append((u, b, F, TOP))
        for (u0, u1, y0, y1) in pieces:
            if u1 - u0 < 0.005:
                continue
            wbox('plaster', axis, at - TI / 2, at + TI / 2, u0, u1, y0, y1, 0.0, True)
            for s in (-1, 1):
                c = at + s * TI / 2
                wet = in_wet(axis, c + s * 0.1, (u0 + u1) / 2)
                lining(axis, c, c + s * 0.012, s, u0, u1, y0, y1, wet)
    # Floors per room, thresholds, ceiling with cornice.
    for r in PLAN['rooms']:
        x0, z0, x1, z1 = [val(v) for v in r['rect']]
        bx(r['floor'], (x0, F - 0.02, z0), (x1, F + 0.006, z1), 0.0, True)
    bx('ceiling', (XI0, TOP - 0.03, ZI0), (XI1, TOP, ZI1))
    # Washroom: tiled walls on the outer walls too (lining() handles partitions).
    # Surface wiring: conduit along the cornice in the corridor and to switches.
    zc = 2.8
    tube('cable', (13.5, TOP - 0.12, 2.06 + TI / 2), (XI1 - 0.1, TOP - 0.12, 2.06 + TI / 2), 0.009, 6)
    for w in PLAN['inner']:
        for d in w['doors']:
            axis = w['axis']
            at = float(w['at'])
            for s in (-1, 1):
                c = at + s * (TI / 2 + 0.03)
                u = d + DW / 2 + 0.18
                p = P3('z' if axis == 'z' else 'x', c, u, F + 1.0)
                top = P3('z' if axis == 'z' else 'x', c, u, TOP - 0.12)
                tube('cable', p + V((0, 0.05, 0)), top, 0.008, 6)
                bx('switch', p - V((0.04, 0.05, 0.04)), p + V((0.04, 0.05, 0.04)), 0.008)
    # Sockets low on some walls.
    for (x, z, axis) in ((15.0, ZI0 + 0.01, 'z'), (21.0, ZI0 + 0.01, 'z'), (18.0, ZI1 - 0.01, 'z'), (22.0, ZI1 - 0.01, 'z')):
        bx('switch', (x - 0.04, F + 0.3, z - 0.025), (x + 0.04, F + 0.38, z + 0.025), 0.008)
    # Vent grilles in kitchen and washroom outer walls.
    for (x, z) in ((22.8, ZI0 + 0.015), (26.2, ZI1 - 0.015)):
        bx('dark_paint', (x - 0.12, TOP - 0.45, z - 0.01), (x + 0.12, TOP - 0.25, z + 0.01), 0.004)
        for k in range(6):
            bx('flashing', (x - 0.11, TOP - 0.44 + k * 0.032, z - 0.016), (x + 0.11, TOP - 0.43 + k * 0.032, z + 0.016))


def in_wet(axis, c, u):
    x, z = (u, c) if axis == 'z' else (c, u)
    for r in PLAN['rooms']:
        if r['wet']:
            x0, z0, x1, z1 = [val(v) for v in r['rect']]
            if x0 < x < x1 and z0 < z < z1:
                return True
    return False


def inner_door(axis, at, d):
    a, b = d - DW / 2, d + DW / 2
    # Casings (architraves) on both faces, a lining in the opening.
    for s in (-1, 1):
        c = at + s * (TI / 2 + 0.012)
        for (u0, u1) in ((a - 0.07, a), (b, b + 0.07)):
            wbox('white_trim', axis, min(c, c + s * 0.018), max(c, c + s * 0.018), u0, u1, F, F + DH + 0.07, 0.006)
        wbox('white_trim', axis, min(c, c + s * 0.018), max(c, c + s * 0.018), a - 0.07, b + 0.07, F + DH, F + DH + 0.07, 0.006)
    wbox('white_trim', axis, at - TI / 2 - 0.012, at + TI / 2 + 0.012, a, a + 0.02, F, F + DH)
    wbox('white_trim', axis, at - TI / 2 - 0.012, at + TI / 2 + 0.012, b - 0.02, b, F, F + DH)
    wbox('white_trim', axis, at - TI / 2 - 0.012, at + TI / 2 + 0.012, a, b, F + DH - 0.02, F + DH)
    # Doors open into the rooms, away from the corridor (z 2.0..3.6).
    if axis == 'z':
        push = 1 if at > 2.8 else -1
    else:
        push = -1
    door_leaf(axis, at, push, a + 0.02, b - 0.02, 'door_paint', 0.04, 85.0)


# --- porches -------------------------------------------------------------------------------

def build_porches():
    for p in PLAN['porches']:
        door = V((p['door'][0], 0, p['door'][1]))
        out = V((p['out'][0], 0, p['out'][1]))
        along = V((1, 0, 0)) if out.x == 0 else V((0, 0, 1))
        face = door + out * TO / 2
        land = 1.5
        # Landing: grating on a channel frame, on two posts.
        lo = face - along * 1.0
        hi = face + along * 1.0 + out * land
        bx('grate', (min(lo.x, hi.x), F - 0.06, min(lo.z, hi.z)), (max(lo.x, hi.x), F - 0.02, max(lo.z, hi.z)), 0.004, True)
        for s in (-1, 1):
            e0 = face + along * s * 1.0
            e1 = e0 + out * land
            bx('painted_metal', (min(e0.x, e1.x) - 0.03, F - 0.2, min(e0.z, e1.z) - 0.03), (max(e0.x, e1.x) + 0.03, F - 0.06, max(e0.z, e1.z) + 0.03), 0.004)
            post = face + along * s * 0.95 + out * (land - 0.06)
            P('painted_metal', 0.003).cyl((post.x, (F - 0.2 - 0.3) / 2, post.z), 0.045, F - 0.2 + 0.3, 'Y', 12)
        # Stairs: two channel stringers and grating treads.
        steps = 6
        rise = (F - 0.04) / steps
        run = 0.28
        base = face + out * land
        for s in (-1, 1):
            a = base + along * s * 0.82 + V((0, F - 0.06, 0))
            b = base + along * s * 0.82 + out * run * steps + V((0, 0.0, 0))
            d = b - a
            t = d.normalized()
            R = Matrix((t, V((0, 1, 0)).cross(t).cross(t) * -1 if False else (along.cross(t)).normalized(), along * s)).transposed()
            P('painted_metal', 0.004).box((a + b) / 2 + V((0, -0.08, 0)), (d.length, 0.18, 0.05), Matrix((t, along.cross(t).normalized() * (1 if out.dot(V((1, 0, 0))) + out.dot(V((0, 0, 1))) < 0 else -1), along)).transposed())
        for i in range(steps):
            y = F - 0.04 - (i + 1) * rise
            c0 = base + out * (i * run)
            c1 = base + out * ((i + 1) * run)
            lo = c0 - along * 0.8
            hi = c1 + along * 0.8
            bx('grate', (min(lo.x, hi.x), y - 0.035, min(lo.z, hi.z)), (max(lo.x, hi.x), y, max(lo.z, hi.z)), 0.004, True)
            bx('painted_metal', (min(lo.x, hi.x), y - 0.06, min(lo.z, hi.z)), (max(lo.x, hi.x), y - 0.035, min(lo.z, hi.z) + 0.03) if out.z == 0 else (max(lo.x, hi.x), y - 0.035, max(lo.z, hi.z)), 0.0)
        # Handrails: posts and a sloped rail on both sides, top rail round the landing.
        for s in (-1, 1):
            p0 = face + along * s * 0.97
            p1 = face + along * s * 0.97 + out * land
            p2 = p1 + out * run * steps
            for p in (p0 + out * 0.05, p1, p1 + out * run * 3):
                y0 = F - 0.03 if (p - face).dot(out) <= land + 0.01 else F - 0.04 - 3 * rise
                tube('painted_metal', (p.x, y0, p.z), (p.x, y0 + 0.95, p.z), 0.02, 10)
            tube('painted_metal', (p0.x, F + 0.92, p0.z), (p1.x, F + 0.92, p1.z), 0.022, 10)
            tube('painted_metal', (p1.x, F + 0.92, p1.z), (p2.x, 0.92, p2.z), 0.022, 10)
            tube('painted_metal', (p0.x, F + 0.45, p0.z), (p1.x, F + 0.45, p1.z), 0.015, 8)
            tube('painted_metal', (p2.x, 0.0, p2.z), (p2.x, 0.95, p2.z), 0.02, 10)
        # Snow on the treads and landing edges.
        for i in range(steps):
            y = F - 0.04 - (i + 1) * rise
            c0 = base + out * (i * run + 0.02)
            if out.z != 0:
                snow_slab('z', c0.z, c0.z + out.z * 0.1, c0.x - 0.75, c0.x + 0.75, y, 0.04)
            else:
                snow_slab('x', c0.x, c0.x + out.x * 0.1, c0.z - 0.75, c0.z + 0.75, y, 0.04)


# --- exterior details ------------------------------------------------------------------------

def build_details():
    # Electrical box and cable entry on the west wall, a thermometer by the door,
    # a vent hood, the house number plate.
    x = X0 - TO / 2
    bx('green_metal', (x - 0.18, F + 1.2, 5.5), (x - 0.02, F + 1.8, 6.1), 0.01)
    tube('cable', (x - 0.1, F + 1.2, 5.8), (x - 0.1, F - 0.1, 5.8), 0.02, 8)
    tube('cable', (x - 0.1, F + 1.8, 5.9), (x - 0.1, TOP - 0.1, 5.9), 0.012, 8)
    z = Z0 - TO / 2
    bx('white_trim', (13.0, F + 1.4, z - 0.03), (13.08, F + 1.75, z - 0.01), 0.005)
    bx('red', (13.035, F + 1.45, z - 0.035), (13.045, F + 1.58, z - 0.032))
    bx('green_metal', (22.6, TOP - 0.6, z - 0.32), (23.0, TOP - 0.2, z), 0.01)
    bx('flashing', (21.6, F + 2.25, z - 0.025), (22.2, F + 2.55, z - 0.005), 0.006)


def build():
    build_frame()
    build_outer_walls()
    build_roof()
    build_interior()
    build_porches()
    build_details()
    return P.done()


if __name__ == '__main__':
    obs, col = build()
    print('objects', len(obs), 'faces', sum(len(o.data.polygons) for o in obs))
