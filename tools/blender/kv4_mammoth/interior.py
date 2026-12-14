"""KV-4 "Mammoth" interior props, procedural (Blender 5.3 bpy).

Each prop is built in its own frame (x right, y forward = towards the tractor,
z up, floor at z = 0, footprint centred on x/y) and exported as one node of
kv4_interior.glb. The game places them from CrawlerLayout boxes and swaps the
INT_* materials for its own tiled PBR materials (by material name).

Run:  /opt/bvenv/bin/python interior.py OUT_DIR
"""
import sys, os, math, random
import bpy
from math import pi, radians, sin, cos
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import Part, V, rot, look_rot, coll

random.seed(7)
OUT = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else (sys.argv[1] if len(sys.argv) > 1 else 'out')
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
C = coll('Interior')

# Simple named materials; the game replaces them by name.
MATS = {}


def mat(key, col, rough=0.6, metal=0.0, emit=None, strength=0.0):
    if key in MATS:
        return MATS[key]
    m = bpy.data.materials.new('INT_' + key)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*col, 1.0)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1.0)
        b.inputs['Emission Strength'].default_value = strength
    MATS[key] = m
    return m


mat('paint', (0.33, 0.42, 0.36), 0.55, 0.2)       # green-grey enamel (frames, cabinets)
mat('steel', (0.18, 0.18, 0.19), 0.45, 0.85)      # bare dark steel
mat('blackened', (0.05, 0.05, 0.05), 0.7, 0.6)    # stove body, flue
mat('brass', (0.62, 0.46, 0.2), 0.35, 1.0)
mat('wood', (0.42, 0.27, 0.14), 0.7)
mat('fabric', (0.32, 0.12, 0.09), 0.95)           # wool blankets
mat('mattress', (0.42, 0.4, 0.33), 0.9)           # canvas ticking
mat('canvas', (0.38, 0.35, 0.24), 0.9)            # straps, curtains
mat('rubber', (0.04, 0.04, 0.04), 0.85)
mat('glass', (0.7, 0.75, 0.7), 0.05)
mat('fire', (0.0, 0.0, 0.0), 0.9, 0.0, (1.0, 0.38, 0.08), 6.0)
mat('bulb', (1.0, 0.85, 0.6), 0.3, 0.0, (1.0, 0.72, 0.4), 8.0)
mat('paper', (0.78, 0.72, 0.58), 0.9)
mat('red', (0.5, 0.06, 0.04), 0.5, 0.2)
mat('firebrick', (0.45, 0.22, 0.14), 0.95)

PROPS = {}


class Prop:
    """One exported node: several Parts (one per material and bevel) joined."""

    def __init__(self, name):
        self.name = name
        self.parts = {}
        PROPS[name] = self

    def __call__(self, key, bevel=0.0, seg=2):
        k = (key, bevel)
        if k not in self.parts:
            self.parts[k] = Part(f'{self.name}_{key}_{int(bevel * 1000)}', MATS[key], bevel, seg, coll_=C,
                                 recalc=True)
        return self.parts[k]

    def build(self):
        obs = [p.done() for p in self.parts.values()]
        obs = [o for o in obs if o]
        bpy.ops.object.select_all(action='DESELECT')
        for o in obs:
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            for m in list(o.modifiers):
                bpy.ops.object.modifier_apply(modifier=m.name)
        bpy.context.view_layer.objects.active = obs[0]
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = 'Prop_' + self.name
        ob.data.name = 'Prop_' + self.name
        return ob


def tube_path(part, pts, r, segs=12, closed=False):
    pts = [V(p) for p in pts]
    n = len(pts) if closed else len(pts) - 1
    for i in range(n):
        part.tube(pts[i], pts[(i + 1) % len(pts)], r, segs)
    for p in pts:
        part.sphere(p, r, u=segs, v=6)


# ============================================================ stove ========
# Riveted steel box stove on legs (fits CrawlerLayout.stove_box 1.0 x 1.0 x 1.1),
# fire door with glow, ash drawer, flue to the ceiling (2.8 m), heat shield on
# the wall behind (+x and -y side = module corner), kettle, coal scuttle.
def stove():
    P = Prop('Stove')
    body = P('blackened', 0.025)
    body.box_mm((-0.33, -0.3, 0.18), (0.33, 0.3, 0.86))          # firebox
    body.box_mm((-0.36, -0.33, 0.86), (0.36, 0.33, 0.9))         # top plate
    body.box_mm((-0.35, -0.32, 0.14), (0.35, 0.32, 0.18))        # base plate
    for x in (-0.3, 0.3):
        for y in (-0.27, 0.27):
            body.box_mm((x - 0.025, y - 0.025, 0.0), (x + 0.025, y + 0.025, 0.15))
            body.box_mm((x - 0.045, y - 0.045, 0.0), (x + 0.045, y + 0.045, 0.012))
    st = P('steel')
    st.rivets_line((-0.33, -0.302, 0.22), (-0.33, -0.302, 0.84), (0, -1, 0), 0.08, 0.009)
    st.rivets_line((0.33, -0.302, 0.22), (0.33, -0.302, 0.84), (0, -1, 0), 0.08, 0.009)
    # fire door on the aisle side (-x), hinged, with air slots and handle
    door = P('blackened', 0.008)
    door.box_mm((-0.345, -0.17, 0.42), (-0.33, 0.17, 0.74))
    fire = P('fire')
    for i in range(5):
        y = -0.12 + i * 0.06
        fire.box_mm((-0.352, y - 0.012, 0.47), (-0.344, y + 0.012, 0.56))
    P('brass', 0.004).tube((-0.37, 0.12, 0.6), (-0.37, 0.12, 0.68), 0.012, 10)
    for z in (0.46, 0.7):
        st.cyl((-0.34, -0.18, z), 0.015, 0.06, 'Z', 10)
    # ash drawer
    door.box_mm((-0.345, -0.15, 0.22), (-0.33, 0.15, 0.34))
    P('brass', 0.004).tube((-0.365, -0.05, 0.28), (-0.365, 0.05, 0.28), 0.01, 8)
    # flue: up from the top, collar, damper, through the ceiling at 2.8 m
    fl = P('blackened')
    fl.cyl((0.12, 0.1, 0.93), 0.1, 0.06, 'Z', 24)
    fl.cyl((0.12, 0.1, 1.9), 0.075, 1.94, 'Z', 24)
    fl.cyl((0.12, 0.1, 1.3), 0.085, 0.04, 'Z', 24)
    fl.cyl((0.12, 0.1, 2.76), 0.14, 0.04, 'Z', 24)               # ceiling collar
    P('brass').tube((0.02, 0.1, 1.45), (0.22, 0.1, 1.45), 0.008, 8)
    # heat shields on the two walls (+x wall and -y rear wall), on stand-offs
    sh = P('steel', 0.01)
    sh.box_mm((0.46, -0.48, 0.15), (0.48, 0.48, 1.6))
    sh.box_mm((-0.48, -0.5, 0.15), (0.48, -0.48, 1.6))
    sh.rivet_frame((0.46, -0.48, 0.15), (0.48, 0.48, 1.6), 0, -1, 0.18, 0.008, 0.04)
    # kettle on the top plate
    k = P('steel', 0.004)
    k.cyl((-0.12, -0.08, 0.99), 0.11, 0.17, 'Z', 24, 0.08)
    k.cyl((-0.12, -0.08, 1.09), 0.04, 0.03, 'Z', 16)
    k.tube((-0.02, -0.08, 0.96), (0.07, -0.08, 1.06), 0.014, 8, 0.008)
    tube_path(P('blackened'), [(-0.2, -0.08, 1.08), (-0.18, -0.08, 1.16), (-0.06, -0.08, 1.16), (-0.04, -0.08, 1.08)], 0.008, 8)
    # coal scuttle by the aisle with a poker
    sc = P('paint', 0.006)
    sc.cyl((-0.52, 0.32, 0.16), 0.15, 0.32, 'Z', 24, 0.13)
    P('blackened').cyl((-0.52, 0.32, 0.3), 0.125, 0.03, 'Z', 24)
    P('steel').tube((-0.45, 0.3, 0.05), (-0.42, 0.22, 0.75), 0.01, 8)
    return P


# ============================================================ bunk =========
# Two-tier bunk 0.8 x 2.0 m, top at 1.95 m: tube frame, steel slats, mattress,
# rolled blanket, pillow, ladder at the aisle end, canvas curtain on a rail.
def bunk():
    P = Prop('Bunk')
    W, L = 0.8, 2.0
    x0, x1, y0, y1 = -W / 2, W / 2, -L / 2, L / 2
    fr = P('paint')
    r = 0.022
    for x in (x0 + 0.03, x1 - 0.03):
        for y in (y0 + 0.03, y1 - 0.03):
            fr.tube((x, y, 0.0), (x, y, 1.95), r, 12)
            fr.cyl((x, y, 0.005), 0.04, 0.01, 'Z', 12)
    for z in (0.4, 1.35):
        for x in (x0 + 0.03, x1 - 0.03):
            fr.tube((x, y0 + 0.03, z), (x, y1 - 0.03, z), r, 12)
        for y in (y0 + 0.03, y1 - 0.03):
            fr.tube((x0 + 0.03, y, z), (x1 - 0.03, y, z), r, 12)
        slats = P('steel')
        for i in range(9):
            y = y0 + 0.15 + i * (L - 0.3) / 8
            slats.box_mm((x0 + 0.05, y - 0.03, z - 0.01), (x1 - 0.05, y + 0.03, z + 0.005))
        # mattress, blanket, pillow
        P('mattress', 0.04, 3).box_mm((x0 + 0.06, y0 + 0.06, z + 0.005), (x1 - 0.06, y1 - 0.06, z + 0.13))
        P('fabric', 0.05, 3).box_mm((x0 + 0.05, y0 + 0.4, z + 0.12), (x1 - 0.05, y1 - 0.45, z + 0.16))
        P('fabric', 0.03).cyl((0.0, y0 + 0.3, z + 0.2), 0.08, W - 0.18, 'X', 16)
        P('mattress', 0.05, 3).box_mm((x0 + 0.12, y1 - 0.42, z + 0.13), (x1 - 0.12, y1 - 0.1, z + 0.24))
    # guard rail on the upper tier, top rails
    for x in (x0 + 0.03, x1 - 0.03):
        fr.tube((x, y0 + 0.03, 1.62), (x, y1 - 0.03, 1.62), r * 0.8, 12)
    # ladder on the aisle side (-x), at the rear end
    for y in (y0 + 0.2, y0 + 0.55):
        fr.tube((x0 - 0.02, y, 0.0), (x0 - 0.02, y, 1.62), 0.016, 10)
    for z in (0.3, 0.65, 1.0):
        fr.tube((x0 - 0.02, y0 + 0.2, z), (x0 - 0.02, y0 + 0.55, z), 0.013, 10)
    # curtain rail + bunched curtains at both ends of each tier
    P('steel').tube((x0 - 0.06, y0, 1.93), (x0 - 0.06, y1, 1.93), 0.01, 8)
    for yc in (y0 + 0.12, y1 - 0.12):
        cur = P('canvas', 0.02)
        for j in range(4):
            dx = 0.025 * sin(j * 2.1)
            cur.box_mm((x0 - 0.09 + dx, yc - 0.1 + j * 0.05, 0.45), (x0 - 0.05 + dx, yc - 0.06 + j * 0.05, 1.92))
    # small reading lamp on the upper tier
    P('steel', 0.004).cyl((x1 - 0.1, y1 - 0.2, 1.72), 0.05, 0.08, 'Z', 16, 0.03)
    P('bulb').sphere((x1 - 0.1, y1 - 0.2, 1.69), 0.025, u=10, v=6)
    return P


# ============================================================ workbench ====
# 0.65 deep x 1.6 m long bench, top at 0.95: steel frame, plank top, vice,
# drawer unit, tool board on the wall (+x is the aisle side here: wall at -x).
def workbench():
    P = Prop('Workbench')
    D, L, H = 0.65, 1.6, 0.95
    x0, x1, y0, y1 = -D / 2, D / 2, -L / 2, L / 2
    fr = P('paint', 0.006)
    for x in (x0 + 0.03, x1 - 0.03):
        for y in (y0 + 0.03, y1 - 0.03):
            fr.box_mm((x - 0.025, y - 0.025, 0.0), (x + 0.025, y + 0.025, H - 0.05))
    fr.box_mm((x0 + 0.01, y0 + 0.01, 0.12), (x1 - 0.01, y1 - 0.01, 0.15))   # lower shelf
    fr.box_mm((x0, y0, H - 0.06), (x1, y1, H - 0.04))
    wood = P('wood', 0.008)
    for i in range(5):
        x = x0 + i * D / 5
        wood.box_mm((x + 0.003, y0, H - 0.04), (x + D / 5 - 0.003, y1, H))
    # drawer unit under the top, aisle side
    cab = P('paint', 0.006)
    cab.box_mm((x0 + 0.05, y1 - 0.55, 0.15), (x1 - 0.02, y1 - 0.05, H - 0.06))
    for i in range(3):
        z = 0.22 + i * 0.22
        P('steel', 0.003).box_mm((x1 - 0.025, y1 - 0.5, z), (x1 - 0.01, y1 - 0.1, z + 0.18))
        P('brass').tube((x1, y1 - 0.36, z + 0.12), (x1, y1 - 0.24, z + 0.12), 0.008, 8)
    # vice on the front-left corner
    v = P('steel', 0.006)
    v.box_mm((x1 - 0.2, y0 + 0.1, H), (x1 - 0.02, y0 + 0.3, H + 0.06))
    v.box_mm((x1 - 0.12, y0 + 0.12, H + 0.06), (x1 - 0.04, y0 + 0.28, H + 0.16))
    v.box_mm((x1 - 0.05, y0 + 0.12, H + 0.06), (x1 + 0.08, y0 + 0.28, H + 0.15))
    P('steel').tube((x1 + 0.12, y0 + 0.2, H + 0.1), (x1 + 0.28, y0 + 0.2, H + 0.1), 0.012, 8)
    P('steel').tube((x1 + 0.26, y0 + 0.08, H + 0.1), (x1 + 0.26, y0 + 0.32, H + 0.1), 0.01, 8)
    # tool board on the wall with tools
    board = P('wood', 0.005)
    board.box_mm((x0 - 0.02, y0 + 0.05, H + 0.15), (x0 + 0.01, y1 - 0.05, H + 0.95))
    tools = P('steel', 0.003)
    for i in range(6):
        y = y0 + 0.2 + i * 0.2
        ln = 0.18 + 0.05 * (i % 3)
        tools.box_mm((x0 + 0.015, y - 0.012, H + 0.75 - ln), (x0 + 0.03, y + 0.012, H + 0.75))
        tools.torus((x0 + 0.022, y, H + 0.77), 0.025, 0.007, 'X', 16, 6)
    P('red', 0.004).box_mm((x0 + 0.015, y1 - 0.35, H + 0.3), (x0 + 0.05, y1 - 0.12, H + 0.42))
    P('wood', 0.006).tube((x0 + 0.03, y0 + 0.35, H + 0.25), (x0 + 0.03, y0 + 0.35, H + 0.45), 0.018, 10)
    P('steel', 0.004).box_mm((x0 + 0.02, y0 + 0.31, H + 0.45), (x0 + 0.05, y0 + 0.39, H + 0.52))   # hammer head
    # tool box and an oil can on the top
    P('red', 0.006).box_mm((-0.12, -0.2, H), (0.12, 0.25, H + 0.18))
    P('steel', 0.003).tube((0.0, -0.12, H + 0.24), (0.0, 0.17, H + 0.24), 0.01, 8)
    P('brass', 0.004).cyl((0.15, 0.55, H + 0.08), 0.06, 0.16, 'Z', 18)
    P('brass').tube((0.15, 0.55, H + 0.16), (0.15, 0.47, H + 0.3), 0.008, 8, 0.004)
    # work lamp on an arm
    P('steel').tube((x0 + 0.05, y0 + 0.6, H + 0.95), (x0 + 0.3, y0 + 0.6, H + 0.85), 0.012, 8)
    P('paint', 0.004).cyl((x0 + 0.33, y0 + 0.6, H + 0.78), 0.08, 0.12, 'Z', 18, 0.04)
    P('bulb').sphere((x0 + 0.33, y0 + 0.6, H + 0.72), 0.03, u=10, v=6)
    return P


# ============================================================ map table ====
# 1.0 x 1.3 m navigator's table, top at 0.8 m, raised lip, map sheet area left
# flat (the game lays a map texture there), radio set, lamp, stool.
def map_table():
    P = Prop('MapTable')
    W, L, H = 1.0, 1.3, 0.8
    x0, x1, y0, y1 = -W / 2, W / 2, -L / 2, L / 2
    fr = P('paint', 0.006)
    for x in (x0 + 0.05, x1 - 0.05):
        for y in (y0 + 0.05, y1 - 0.05):
            fr.box_mm((x - 0.025, y - 0.025, 0.0), (x + 0.025, y + 0.025, H - 0.04))
    fr.box_mm((x0 + 0.03, y0 + 0.03, 0.18), (x1 - 0.03, y1 - 0.03, 0.2))
    P('wood', 0.01).box_mm((x0, y0, H - 0.04), (x1, y1, H))
    lip = P('wood', 0.004)
    lip.box_mm((x0, y0, H), (x1, y0 + 0.025, H + 0.03))
    lip.box_mm((x0, y1 - 0.025, H), (x1, y1, H + 0.03))
    lip.box_mm((x0, y0, H), (x0 + 0.025, y1, H + 0.03))
    # radio set at the wall end (+x), with dials
    rad = P('paint', 0.008)
    rad.box_mm((x1 - 0.32, y0 + 0.1, H), (x1 - 0.02, y0 + 0.55, H + 0.3))
    for i in range(3):
        P('rubber', 0.002).cyl((x1 - 0.33, y0 + 0.18 + i * 0.13, H + 0.1), 0.025, 0.03, 'X', 16)
    P('glass').box_mm((x1 - 0.325, y0 + 0.16, H + 0.17), (x1 - 0.318, y0 + 0.49, H + 0.26))
    P('rubber').tube((x1 - 0.17, y0 + 0.6, H + 0.02), (x1 - 0.17, y0 + 0.75, H + 0.06), 0.03, 12)   # handset
    tube_path(P('rubber'), [(x1 - 0.1, y0 + 0.55, H + 0.15), (x1 - 0.05, y0 + 0.65, H + 0.05), (x1 - 0.12, y0 + 0.68, H + 0.03)], 0.006, 6)
    # instruments on the map: dividers, compass, pencil
    P('brass', 0.003).cyl((-0.15, 0.2, H + 0.006), 0.06, 0.012, 'Z', 24)
    P('glass').cyl((-0.15, 0.2, H + 0.014), 0.05, 0.004, 'Z', 24)
    P('steel').tube((0.05, -0.2, H + 0.004), (0.2, -0.05, H + 0.004), 0.004, 6)
    P('steel').tube((0.05, -0.2, H + 0.004), (0.22, -0.18, H + 0.004), 0.004, 6)
    P('red').tube((-0.3, -0.35, H + 0.006), (-0.15, -0.4, H + 0.006), 0.005, 6)
    # hanging chart lamp
    P('steel').tube((0.0, 0.0, 2.8), (0.0, 0.0, 2.0), 0.006, 6)
    P('paint', 0.004).cyl((0.0, 0.0, 1.95), 0.13, 0.12, 'Z', 24, 0.05)
    P('bulb').sphere((0.0, 0.0, 1.89), 0.035, u=12, v=6)
    # stool on the aisle side
    st = P('paint', 0.005)
    for a in range(3):
        ang = a * 2 * pi / 3
        st.tube((x0 - 0.3 + 0.18 * cos(ang), 0.0 + 0.18 * sin(ang), 0.0), (x0 - 0.3 + 0.1 * cos(ang), 0.1 * sin(ang), 0.5), 0.015, 8)
    P('wood', 0.01).cyl((x0 - 0.3, 0.0, 0.52), 0.17, 0.04, 'Z', 24)
    return P


# ============================================================ cargo slot ===
# One tie-down bay 1.3 (x) x 1.2 (y): floor rails with ring bolts, wall rail
# and a hanging cargo strap with a ratchet buckle (wall at +x).
def cargo_bay():
    P = Prop('CargoBay')
    W, L = 1.3, 1.2
    x0, x1, y0, y1 = -W / 2, W / 2, -L / 2, L / 2
    rail = P('steel', 0.004)
    for y in (y0 + 0.08, y1 - 0.08):
        rail.box_mm((x0 + 0.05, y - 0.03, 0.0), (x1, y + 0.03, 0.025))
        for x in (x0 + 0.2, 0.0, x1 - 0.25):
            rail.torus((x, y, 0.045), 0.035, 0.008, 'Y', 16, 6)
    rail.box_mm((x1 - 0.04, y0 + 0.05, 0.5), (x1, y1 - 0.05, 0.56))
    rail.box_mm((x1 - 0.04, y0 + 0.05, 1.2), (x1, y1 - 0.05, 1.26))
    for y in (y0 + 0.15, y1 - 0.15):
        rail.torus((x1 - 0.06, y, 1.23), 0.03, 0.007, 'Y', 16, 6)
    strap = P('canvas', 0.003)
    strap.box_mm((x1 - 0.075, -0.03, 0.56), (x1 - 0.065, 0.03, 1.2))
    P('steel', 0.004).box_mm((x1 - 0.1, -0.045, 0.75), (x1 - 0.06, 0.045, 0.86))
    # bump stop at the aisle edge of the floor
    P('rubber', 0.006).box_mm((x0, y0 + 0.05, 0.0), (x0 + 0.05, y1 - 0.05, 0.06))
    return P


# ============================================================ seat =========
# Crew seat on a pedestal (driver / navigator), 0.9 x 0.8 footprint, cushion at 0.5,
# backrest towards -y (the seat faces +y = forward).
def seat():
    P = Prop('Seat')
    st = P('steel', 0.005)
    st.box_mm((-0.25, -0.2, 0.0), (0.25, 0.2, 0.02))
    st.cyl((0.0, 0.0, 0.2), 0.05, 0.36, 'Z', 16)
    st.box_mm((-0.24, -0.22, 0.36), (0.24, 0.22, 0.4))
    P('rubber', 0.05, 3).box_mm((-0.26, -0.24, 0.4), (0.26, 0.26, 0.5))
    P('steel').tube((-0.24, -0.26, 0.45), (-0.24, -0.3, 1.05), 0.015, 8)
    P('steel').tube((0.24, -0.26, 0.45), (0.24, -0.3, 1.05), 0.015, 8)
    P('rubber', 0.05, 3).box_mm((-0.25, -0.34, 0.52), (0.25, -0.24, 1.08), rot('X', 6))
    P('rubber', 0.03, 3).box_mm((-0.12, -0.34, 1.1), (0.12, -0.26, 1.25))
    for s in (-1, 1):
        P('steel').tube((s * 0.27, -0.2, 0.62), (s * 0.27, 0.15, 0.62), 0.016, 8)
        P('steel').tube((s * 0.27, 0.15, 0.62), (s * 0.27, 0.15, 0.45), 0.016, 8)
    return P


# ============================================================ dashboard ====
# Cab dashboard 3.9 (x) x 0.6 (y) x 0.9 m: sloped panel with gauge bezels
# (the game's live dials sit in front of the driver), switches, two steering
# levers (tracked vehicle) and pedals in front of the driver seat (x = -0.9).
def dashboard():
    P = Prop('Dashboard')
    W, D, H = 3.9, 0.6, 0.9
    x0, x1 = -W / 2, W / 2
    body = P('paint', 0.01)
    body.box_mm((x0, -D / 2 + 0.25, 0.0), (x1, D / 2, H - 0.25))
    pts = []
    body.hexa([(x0, -D / 2 + 0.25, H - 0.25), (x1, -D / 2 + 0.25, H - 0.25), (x1, D / 2, H - 0.25), (x0, D / 2, H - 0.25),
               (x0, -D / 2 + 0.25, H - 0.2), (x1, -D / 2 + 0.25, H - 0.2), (x1, D / 2, H), (x0, D / 2, H)])
    st = P('steel', 0.003)
    gl = P('glass')
    for i, x in enumerate((-1.55, -1.3, -0.55, 0.25, 0.55)):
        y = -D / 2 + 0.33
        z = H - 0.18
        R = rot('X', 90 - 20)
        st.cyl((x, y + 0.08, z + 0.05), 0.065, 0.03, 'Z', 24, R=R)
        gl.cyl((x, y + 0.065, z + 0.056), 0.055, 0.006, 'Z', 24, R=R)
    for i in range(8):
        x = -0.2 + i * 0.09
        P('rubber').tube((x, -D / 2 + 0.26, H - 0.33), (x, -D / 2 + 0.2, H - 0.28), 0.007, 6)
        P('red' if i % 4 == 0 else 'steel', 0.002).box_mm((x - 0.02, -D / 2 + 0.25, H - 0.4), (x + 0.02, -D / 2 + 0.255, H - 0.36))
    # steering levers + pedals in front of the driver
    for s in (-1, 1):
        x = -0.9 + s * 0.22
        P('steel').tube((x, -D / 2 + 0.1, 0.05), (x, -D / 2 - 0.25, 0.7), 0.018, 10)
        P('rubber', 0.01).cyl((x, -D / 2 - 0.27, 0.74), 0.03, 0.12, 'Z', 12)
    for x in (-1.1, -0.9, -0.7):
        P('steel', 0.004).box_mm((x - 0.05, -D / 2 - 0.05, 0.08), (x + 0.05, -D / 2 + 0.03, 0.12), rot('X', -30))
    # map light and a handbook on the navigator side
    P('wood', 0.004).box_mm((0.6, -D / 2 + 0.3, H - 0.17), (0.85, -D / 2 + 0.5, H - 0.13), rot('X', -20))
    return P


# ============================================================ lamp =========
def ceiling_lamp():
    P = Prop('CeilingLamp')
    P('paint', 0.004).cyl((0, 0, -0.02), 0.11, 0.04, 'Z', 24)
    P('glass').sphere((0, 0, -0.1), 0.07, u=16, v=8)
    P('bulb').sphere((0, 0, -0.1), 0.03, u=10, v=6)
    cage = P('steel')
    for a in range(6):
        ang = a * pi / 3
        tube_path(cage, [(0.1 * cos(ang), 0.1 * sin(ang), -0.04), (0.085 * cos(ang), 0.085 * sin(ang), -0.15), (0, 0, -0.19)], 0.004, 6)
    cage.torus((0, 0, -0.1), 0.095, 0.004, 'Z', 24, 6)
    return P


for f in (stove, bunk, workbench, map_table, cargo_bay, seat, dashboard, ceiling_lamp):
    f()

obs = [p.build() for p in PROPS.values()]
x = 0.0
for ob in obs:          # spread out for previews; the game ignores node positions
    ob.location = (x, 0.0, 0.0)
    x += 3.0
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in obs)
print('props', [o.name for o in obs], 'tris', tris)

bpy.ops.object.select_all(action='DESELECT')
for o in obs:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'kv4_interior.glb'), export_format='GLB',
                          use_selection=True, export_apply=True, export_yup=True)
print('written', os.path.join(OUT, 'kv4_interior.glb'))
