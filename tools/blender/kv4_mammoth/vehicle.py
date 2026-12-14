"""КВ-4 «Мамонт»: articulated two-section tracked arctic crawler, built procedurally.

Axes: Blender +Y = forward (Godot -Z after glTF export), +Z up, ground at Z = 0.
Front unit (tractor/cab) is centred around Y=+4.5, rear living module around Y=-3.9.
"""
import bpy, bmesh, math, random
from math import pi, sin, cos, radians
from mathutils import Vector, Matrix, noise
from lib import *

random.seed(7)

TRACK_X = 2.05        # track centre line, |x|
TRACK_W = 0.95
PLATE_T = 0.06
GROUSER = 0.045
WHEEL_R = 0.32
DECK_Z = 1.55
DECK_T = 0.1
DECK_TOP = DECK_Z + DECK_T

Y_FRONT = 4.5
Y_REAR = -5.75       # rear living module (longer, wider: 'house on tracks')
REAR_LEN = 9.0
REAR_TX = 2.35


def materials():
    M = {}
    M['paint'] = mat_weathered('Paint_Hull', (0.2, 0.21, 0.205), 0.0, 0.55, rust=0.65, wear=0.55)
    M['paint2'] = mat_weathered('Paint_Accent', (0.30, 0.20, 0.07), 0.0, 0.5, rust=0.55, wear=0.6)
    M['dark'] = mat_weathered('Steel_Dark', (0.06, 0.06, 0.06), 0.6, 0.5, rust=0.75, wear=0.5, dirt=0.9)
    M['track'] = mat_weathered('Steel_Track', (0.07, 0.065, 0.06), 0.7, 0.55, rust=0.9, wear=0.9, dirt=1.0,
                               snow=1.3, streaks=False)
    M['blade'] = mat_weathered('Steel_Blade', (0.11, 0.105, 0.10), 0.2, 0.5, rust=0.95, wear=0.8, dirt=0.9)
    M['bare'] = mat_simple('Steel_Bare', (0.55, 0.55, 0.56), 0.3, 1.0)
    M['chrome'] = mat_simple('Chrome_Rod', (0.8, 0.8, 0.82), 0.12, 1.0)
    M['rubber'] = mat_weathered('Rubber', (0.025, 0.025, 0.025), 0.0, 0.85, rust=0.0, wear=0.0, dirt=0.8,
                                snow=1.2, streaks=False)
    M['cable'] = mat_simple('Steel_Cable', (0.18, 0.17, 0.16), 0.45, 1.0)
    M['glass'] = mat_glass('Glass_Cab', 0.35)
    M['lens'] = mat_simple('Lamp_Lens', (1, 1, 1), 0.05, 0, (1.0, 0.93, 0.8), 60.0)
    M['lens_dim'] = mat_simple('Lamp_Lens_Dim', (1, 1, 1), 0.05, 0, (1.0, 0.9, 0.75), 12.0)
    M['amber'] = mat_simple('Lamp_Amber', (1, 0.5, 0.05), 0.1, 0, (1.0, 0.42, 0.03), 40.0)
    M['red'] = mat_simple('Lamp_Red', (1, 0.05, 0.02), 0.1, 0, (1.0, 0.05, 0.02), 25.0)
    M['warm'] = mat_simple('Window_Warm', (0.9, 0.6, 0.3), 0.3, 0, (1.0, 0.55, 0.22), 3.0)
    M['canvas'] = mat_weathered('Canvas_Tarp', (0.09, 0.10, 0.07), 0.0, 0.9, rust=0.0, wear=0.0,
                                dirt=0.5, streaks=False)
    M['ice'] = mat_ice('Ice')
    M['snow'] = mat_snow('Snow_Packed', 1.0)
    M['interior'] = mat_simple('Interior_Dim', (0.2, 0.17, 0.14), 0.7, 0.0, (1.0, 0.55, 0.25), 0.6)
    M['decal'] = mat_weathered('Paint_Stencil', (0.62, 0.60, 0.52), 0.0, 0.6, rust=0.3, wear=1.0, snow=0.6)
    return M


# ------------------------------------------------------------------ tracks

def convex_hull(pts):
    pts = sorted(set(pts))
    def cross(o, a, b): return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo, hi = [], []
    for p in pts:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0: lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(hi) >= 2 and cross(hi[-2], hi[-1], p) <= 0: hi.pop()
        hi.append(p)
    return lo[:-1] + hi[:-1]


def track_samples(circles, pitch):
    pts = []
    for (y, z, r) in circles:
        rr = r + PLATE_T / 2
        for i in range(96):
            a = 2 * pi * i / 96
            pts.append((round(y + rr * cos(a), 5), round(z + rr * sin(a), 5)))
    h = convex_hull(pts)
    segs = []
    L = 0
    for i in range(len(h)):
        a, b = V(h[i]), V(h[(i + 1) % len(h)])
        segs.append((a, b, L))
        L += (b - a).length
    n = int(L / pitch)
    step = L / n
    track_samples.last_hull = h
    out = []
    si = 0
    for k in range(n):
        d = k * step
        while si < len(segs) - 1 and segs[si + 1][2] <= d:
            si += 1
        a, b, l0 = segs[si]
        t = (d - l0) / max((b - a).length, 1e-6)
        p = a.lerp(b, t)
        tan = (b - a).normalized()
        out.append((p, tan))
    return out, step


def link_template(pitch):
    p = Part('tmp', None)
    w = TRACK_W
    p.box((0, 0, 0), (w, pitch * 0.86, PLATE_T))                       # shoe plate
    p.box((0, -pitch * 0.18, -PLATE_T / 2 - GROUSER / 2), (w * 0.98, 0.035, GROUSER))  # grouser (outside = -z)
    p.box((0.36, pitch * 0.18, -PLATE_T / 2 - 0.012), (0.18, 0.05, 0.024))   # chevron-ish cleats
    p.box((-0.36, pitch * 0.18, -PLATE_T / 2 - 0.012), (0.18, 0.05, 0.024))
    p.box((0, 0.0, PLATE_T / 2 + 0.06), (0.06, pitch * 0.5, 0.12))     # guide horn (inside = +z)
    for x in (-0.3, 0.3):
        p.cyl((x, pitch * 0.45, 0.0), 0.024, 0.26, 'X', 8)            # hinge knuckles
        p.cyl((x * 1.45, pitch * 0.45, 0.0), 0.028, 0.06, 'X', 8)     # pin heads
    for x in (-0.38, -0.2, 0.2, 0.38):
        p.cyl((x, -0.02, -PLATE_T / 2 - 0.002), 0.012, 0.01, 'Z', 6)
    bm = p.bm
    verts = [v.co.copy() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return verts, faces


def road_wheel(name, c, r, side, mats, coll_):
    """Twin road wheel with rubber tyres; side = -1 left, +1 right (outer face direction)."""
    x0, y, z = c
    st = Part(name, mats['dark'], bevel=0.012, coll_=coll_)
    rb = Part(name + '_tyre', mats['rubber'], bevel=0.02, coll_=coll_)
    for dx in (-0.25, 0.25):
        rb.cyl((x0 + dx, y, z), r, 0.24, 'X', 40)
        st.cyl((x0 + dx, y, z), r * 0.8, 0.27, 'X', 32)
        st.cyl((x0 + dx + side * 0.13 * (1 if dx * side > 0 else -1), y, z), r * 0.42, 0.04, 'X', 24)
        for k in range(8):                                     # lightening holes / bolt bosses
            a = 2 * pi * k / 8
            st.cyl((x0 + dx + 0.14 * (1 if dx > 0 else -1), y + r * 0.6 * cos(a), z + r * 0.6 * sin(a)),
                   0.035, 0.02, 'X', 10)
    st.cyl((x0, y, z), 0.09, 0.62, 'X', 16)                       # axle
    st.cyl((x0 + side * 0.4, y, z), 0.11, 0.06, 'X', 6)           # hub nut (hex)
    for k in range(6):
        a = 2 * pi * k / 6
        st.cyl((x0 + side * 0.39, y + 0.075 * cos(a), z + 0.075 * sin(a)), 0.014, 0.05, 'X', 6)
    ob = st.done()
    tyre = rb.done()
    tyre.parent = ob
    return ob


def sprocket(name, c, r, side, mats, coll_, teeth=13):
    x0, y, z = c
    st = Part(name, mats['dark'], bevel=0.01, coll_=coll_)
    for dx in (-0.32, 0.32):
        st.cyl((x0 + dx, y, z), r * 0.85, 0.07, 'X', 48)
        for k in range(teeth):
            a = 2 * pi * k / teeth
            R = Matrix.Rotation(a, 3, 'X')
            st.box(V((x0 + dx, y, z)) + R @ V((0, 0, r * 0.93)), (0.065, 0.09, 0.14), R)
    st.cyl((x0, y, z), r * 0.5, 0.75, 'X', 32)
    st.cyl((x0 + side * 0.42, y, z), r * 0.4, 0.12, 'X', 24)
    for k in range(10):
        a = 2 * pi * k / 10
        st.cyl((x0 + side * 0.49, y + r * 0.28 * cos(a), z + r * 0.28 * sin(a)), 0.018, 0.04, 'X', 6)
    st.cyl((x0 + side * 0.52, y, z), r * 0.18, 0.06, 'X', 16)
    return st.done()


def idler(name, c, r, side, mats, coll_):
    x0, y, z = c
    st = Part(name, mats['dark'], bevel=0.012, coll_=coll_)
    for dx in (-0.25, 0.25):
        st.cyl((x0 + dx, y, z), r, 0.26, 'X', 48)
        st.cyl((x0 + dx + 0.14 * (1 if dx > 0 else -1), y, z), r * 0.75, 0.02, 'X', 40)
        for k in range(6):  # spokes
            a = 2 * pi * k / 6 + 0.3
            R = Matrix.Rotation(a, 3, 'X')
            st.box(V((x0 + dx + 0.14 * (1 if dx > 0 else -1), y, z)) + R @ V((0, 0, r * 0.45)), (0.04, 0.07, r * 0.6), R)
    st.cyl((x0, y, z), 0.1, 0.7, 'X', 16)
    st.cyl((x0 + side * 0.4, y, z), 0.13, 0.07, 'X', 6)
    return st.done()


TRACKS = {}


def track_unit(P, unit, y0, mats, coll_, length=5.7, TX=TRACK_X):
    hl = length / 2
    dx = TX - TRACK_X
    idl = (y0 + hl, 0.80, 0.40)
    spr = (y0 - hl, 0.86, 0.42)
    wz = PLATE_T + GROUSER + WHEEL_R
    nw = int((length - 1.6) / 0.82 + 1e-6) + 1
    span = (nw - 1) * 0.82
    wheels = [(y0 - span / 2 + i * 0.82, wz, WHEEL_R) for i in range(nw)]
    nr = max(3, round(length / 2.0))
    rollers = [(y0 - (hl - 1.35) + k * 2 * (hl - 1.35) / (nr - 1), 1.25, 0.12) for k in range(nr)]
    samples, pitch = track_samples([idl, spr] + wheels + rollers, 0.165)
    TRACKS[unit] = dict(hull=[list(p) for p in track_samples.last_hull], links=len(samples), pitch=pitch, x=TX)
    tv, tf = link_template(pitch)
    if unit == 'Front':
        Part('Front_Track_Link', mats['track'], bevel=0.006, seg=1, coll_=coll_).raw(tv, tf).done()
    wheel_objs = []
    for side in (-1, 1):
        xc = side * TX
        belt = Part(f"{unit}_Track_{'L' if side < 0 else 'R'}", mats['track'], bevel=0.006, seg=1, coll_=coll_)
        for (p, tan) in samples:
            ty, tz = tan
            inward = V((0, -tz, ty))
            M = Matrix(((1, 0, 0, xc), (0, ty, inward.y, p.x), (0, tz, inward.z, p.y), (0, 0, 0, 1)))
            belt.raw(tv, tf, M)
        wheel_objs.append(belt.done())
        sd = 'L' if side < 0 else 'R'
        for i, (y, z, r) in enumerate(wheels):
            wheel_objs.append(road_wheel(f"{unit}_{sd}_RoadWheel_{i}", (xc, y, z), r, side, mats, coll_))
        for i, (y, z, r) in enumerate(rollers):
            st = Part(f"{unit}_{sd}_Roller_{i}", mats['dark'], 0.01, coll_=coll_)
            st.cyl((xc, y, z), r, 0.5, 'X', 24).cyl((xc + side * 0.3, y, z), 0.05, 0.12, 'X', 12)
            wheel_objs.append(st.done())
        wheel_objs.append(sprocket(f"{unit}_{sd}_Sprocket", (xc, spr[0], spr[1]), spr[2], side, mats, coll_))
        wheel_objs.append(idler(f"{unit}_{sd}_Idler", (xc, idl[0], idl[1]), idl[2], side, mats, coll_))

        # suspension: trailing arms + torsion housings + outer bogie frame
        d = P(unit, 'dark', 0.015)
        for i, (y, z, r) in enumerate(wheels):
            hx = side * (TX - TRACK_W / 2 - 0.12)
            d.box((side * (1.56 + dx), y + 0.22, 0.62), (0.12, 0.2, 0.2))                       # torsion housing
            d.tube((side * (1.56 + dx), y + 0.22, 0.62), (hx, y, z), 0.06, 8)
            d.cyl((side * (TX + 0.43), y, z), 0.12, 0.05, 'X', 20)                  # outer hub cap
            if i % 2 == 0 and i + 1 < len(wheels):                                     # bogie link plate
                y1 = wheels[i + 1][0]
                d.box((side * (TX + 0.47), (y + y1) / 2, z + 0.02), (0.035, y1 - y + 0.25, 0.2))
                d.rivets_line((side * (TX + 0.49), y + 0.05, z + 0.08), (side * (TX + 0.49), y1 - 0.05, z + 0.08),
                              (side, 0, 0), 0.1, 0.014)
                # shock absorber
                d.tube((side * (TX + 0.5), y + 0.2, z + 0.1), (side * (TX + 0.5), y + 0.45, 1.35), 0.045, 10)
                P(unit, 'chrome').tube((side * (TX + 0.5), y + 0.33, 0.75), (side * (TX + 0.5), y + 0.43, 1.2), 0.025, 8)
        # idler tensioner + sprocket final drive
        d.box((side * (1.62 + dx), idl[0] - 0.35, idl[1]), (0.18, 0.9, 0.22))
        d.cyl((side * (1.55 + dx), spr[0], spr[1]), 0.3, 0.3, 'X', 24)
        for k in range(12):
            a = 2 * pi * k / 12
            d.cyl((side * (1.4 + dx), spr[0] + 0.25 * cos(a), spr[1] + 0.25 * sin(a)), 0.02, 0.05, 'X', 6)
        # top skirt: outer beam that carries fender & return rollers
        d.box((side * (TX + 0.5), y0, 1.42), (0.06, length + 0.3, 0.16))
        d.rivets_line((side * (TX + 0.535), y0 - hl, 1.42), (side * (TX + 0.535), y0 + hl, 1.42), (side, 0, 0), 0.18, 0.016)
    return wheel_objs, (idl, spr)


# ------------------------------------------------------------------ details

def railing(part, pts, h=1.0, r=0.025, post_every=0.9, closed=False):
    pts = [V(p) for p in pts]
    if closed:
        pts = pts + [pts[0]]
    for a, b in zip(pts, pts[1:]):
        L = (b - a).length
        n = max(1, round(L / post_every))
        for i in range(n + 1):
            q = a.lerp(b, i / n)
            part.tube(q, q + V((0, 0, h)), r, 8)
        part.tube(a + V((0, 0, h)), b + V((0, 0, h)), r, 8)
        part.tube(a + V((0, 0, h * 0.5)), b + V((0, 0, h * 0.5)), r * 0.8, 8)
    for q in pts:
        part.sphere(q + V((0, 0, h)), r * 1.15, u=8, v=6)


def ladder(part, base, top, width=0.45, r=0.022, rung=0.3, normal=(1, 0, 0)):
    base, top = V(base), V(top)
    up = top - base
    n = V(normal)
    side = up.normalized().cross(n).normalized() * width / 2
    part.tube(base - side, top - side, r, 8)
    part.tube(base + side, top + side, r, 8)
    k = int(up.length / rung)
    for i in range(1, k + 1):
        q = base.lerp(top, i / (k + 0.5))
        part.tube(q - side, q + side, r * 0.8, 8)
    # stand-off brackets
    for q in (base.lerp(top, 0.15), base.lerp(top, 0.85)):
        part.tube(q - side, q - side - n * 0.12, r * 0.8, 6)
        part.tube(q + side, q + side - n * 0.12, r * 0.8, 6)


def lamp(P, unit, M, c, direction, r=0.12, depth=0.18, big=False, lights=None, energy=300, spot=35,
         color=(1.0, 0.93, 0.82), cage=True):
    c = V(c)
    d = V(direction).normalized()
    R = look_rot(d)
    body = P(unit, 'dark', 0.01)
    body.cyl(c - d * depth * 0.5, r, depth, 'Z', 28, r * 0.85, R)
    body.cyl(c + d * 0.005, r * 1.08, 0.03, 'Z', 28, R=R)                      # bezel
    P(unit, 'lens' if big else 'lens_dim').cyl(c + d * 0.02, r * 0.95, 0.02, 'Z', 28, R=R)
    if big:  # cooling fins on the back
        for k in range(5):
            body.cyl(c - d * (depth * 0.2 + k * 0.04), r * 1.12, 0.012, 'Z', 28, R=R)
    if cage:
        for k in range(3):
            a = k / 3 * pi * 2
            off = R @ V((cos(a) * r * 0.9, sin(a) * r * 0.9, 0))
            body.tube(c + off, c + off * 0.2 + d * 0.06, 0.006, 4)
    if lights is not None:
        lights.append(dict(type='SPOT', loc=c + d * 0.06, dir=d, energy=energy, spot=spot, color=color,
                           size=r * 0.8))


def exhaust_stack(P, unit, base, top_z, r=0.12, shield=(0.5, 2.0), lean_cap=(0, -1)):
    b = V(base)
    d = P(unit, 'dark', 0.008)
    rs = P(unit, 'dark', 0.0)
    d.cyl((b.x, b.y, (b.z + top_z) / 2), r, top_z - b.z, 'Z', 24)
    for k in range(4):  # flanges/clamps
        z = b.z + (top_z - b.z) * (0.15 + 0.23 * k)
        d.cyl((b.x, b.y, z), r * 1.18, 0.04, 'Z', 24)
    # perforated heat shield: ring of slats with gaps
    z0, z1 = b.z + shield[0], b.z + shield[1]
    n = 20
    for k in range(n):
        a = 2 * pi * k / n
        R = rot('Z', math.degrees(a))
        rs.box(V((b.x, b.y, (z0 + z1) / 2)) + R @ V((r * 1.55, 0, 0)), (0.012, 2 * pi * r * 1.55 / n * 0.62, z1 - z0), R)
    for z in (z0, (z0 + z1) / 2, z1):
        d.torus((b.x, b.y, z), r * 1.58, 0.015, 'Z', 32, 6)
    # weather cap (hinged flap) at the top, tilted
    d.cyl((b.x + lean_cap[0] * 0.05, b.y + lean_cap[1] * 0.05, top_z + 0.04), r * 1.25, 0.02, 'Z', 24,
          R=rot('X', -25 * lean_cap[1]) @ rot('Y', 25 * lean_cap[0]))
    d.cyl((b.x, b.y, top_z - 0.02), r * 1.05, 0.05, 'Z', 24)
    return V((b.x, b.y, top_z))


def louvers(part, x, y0, y1, z0, z1, side, n=10):
    """Angled slats on a vertical wall facing +-X."""
    h = (z1 - z0) / n
    part.box((x + side * 0.015, (y0 + y1) / 2, z0 - 0.03), (0.06, y1 - y0 + 0.08, 0.05))
    part.box((x + side * 0.015, (y0 + y1) / 2, z1 + 0.03), (0.06, y1 - y0 + 0.08, 0.05))
    part.box((x + side * 0.015, y0 - 0.03, (z0 + z1) / 2), (0.06, 0.05, z1 - z0 + 0.1))
    part.box((x + side * 0.015, y1 + 0.03, (z0 + z1) / 2), (0.06, 0.05, z1 - z0 + 0.1))
    for i in range(n):
        z = z0 + h * (i + 0.5)
        part.box((x + side * 0.03, (y0 + y1) / 2, z), (0.008, y1 - y0, h * 1.1), rot('Y', side * -40) if False else rot('Y', 0) @ rot('X', 0))
        part.box((x + side * 0.035, (y0 + y1) / 2, z), (h * 0.9, y1 - y0, 0.01), rot('Y', side * 50))


def panel(part, rv, lo, hi, axis, sign, t=0.012, spacing=0.14):
    """Raised armour/skin plate with rivets around it."""
    lo, hi = V(lo), V(hi)
    a, b = lo.copy(), hi.copy()
    if sign > 0:
        a[axis] = hi[axis]; b[axis] = hi[axis] + t
    else:
        b[axis] = lo[axis]; a[axis] = lo[axis] - t
    part.box_mm(a, b)
    rv.rivet_frame(a, b, axis, sign, spacing, 0.015, 0.04)


def bellows(part, y0, y1, zc, w, h, n=12):
    for i in range(n + 1):
        y = y0 + (y1 - y0) * i / n
        k = 1.0 if i % 2 == 0 else 0.88
        for (cx, cz, sx, sz) in ((0, h / 2 * k, w * k, 0.05), (0, -h / 2 * k, w * k, 0.05),
                                 (w / 2 * k, 0, 0.05, h * k), (-w / 2 * k, 0, 0.05, h * k)):
            part.box((cx, y, zc + cz), (sx, (y1 - y0) / n * 1.05, sz))


def snow_cap(part, x0, x1, y0, y1, z, depth=0.12, res=0.07, edge=0.25, seed=0.0, lip=0.03):
    nx, ny = max(2, int((x1 - x0) / res)), max(2, int((y1 - y0) / res))
    verts, faces = [], []
    for j in range(ny + 1):
        for i in range(nx + 1):
            x = x0 + (x1 - x0) * i / nx
            y = y0 + (y1 - y0) * j / ny
            e = min(x - x0, x1 - x, y - y0, y1 - y) / edge
            f = min(1.0, max(0.0, e)) ** 0.6
            n = noise.noise(V((x * 0.9 + seed, y * 0.9, seed))) * 0.5 + 0.5
            n2 = noise.noise(V((x * 4 + seed, y * 4, 3.3))) * 0.15
            hgt = depth * f * (0.55 + 0.6 * n + n2)
            verts.append((x, y, z + max(0.003, hgt)))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    part.raw(verts, faces)


def icicles(part, p0, p1, every=0.12, max_len=0.3, seed=1):
    rnd = random.Random(seed)
    p0, p1 = V(p0), V(p1)
    L = (p1 - p0).length
    n = int(L / every)
    for i in range(n):
        if rnd.random() < 0.35:
            continue
        q = p0.lerp(p1, (i + rnd.random() * 0.8) / n)
        ln = max_len * (0.15 + rnd.random() ** 2 * 0.85)
        r = 0.008 + ln * 0.06
        part.cyl(q - V((0, 0, ln / 2)), r, ln, 'Z', 6, 0.0015)


def text_mesh(text, coll_, mat, loc, rotation, size=0.3, extrude=0.004):
    cu = bpy.data.curves.new('txt', 'FONT')
    cu.body = text
    cu.size = size
    cu.extrude = extrude
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    ob = bpy.data.objects.new('Stencil_' + text, cu)
    coll_.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = [radians(a) for a in rotation]
    ob.data.materials.append(mat)
    return ob


# ------------------------------------------------------------------ build

def build(coll_, dressing=True):
    mats = materials()
    P = Pools(mats, coll_)
    lights = []
    misc = []

    # ===================== tracks, both units
    fw, (fidl, fspr) = track_unit(P, 'Front', Y_FRONT, mats, coll_)
    rw, (ridl, rspr) = track_unit(P, 'Rear', Y_REAR, mats, coll_, REAR_LEN, REAR_TX)
    misc += fw + rw

    for unit, y0, L, TX in (('Front', Y_FRONT, 5.7, TRACK_X), ('Rear', Y_REAR, REAR_LEN, REAR_TX)):
        p = P(unit, 'paint', 0.02)
        d = P(unit, 'dark', 0.015)
        rv = P(unit, 'paint')
        H = L / 2 + 0.4
        DX = TX + 0.57
        BH = TX - 0.55
        ylo, yhi = y0 - H, y0 + H
        # belly hull between the tracks, sloped nose & tail
        p.hexa([(-BH, ylo + 0.4, 0.42), (BH, ylo + 0.4, 0.42), (BH, yhi - 0.4, 0.42), (-BH, yhi - 0.4, 0.42),
                (-BH, ylo, DECK_Z), (BH, ylo, DECK_Z), (BH, yhi, DECK_Z), (-BH, yhi, DECK_Z)])
        # deck & fenders
        p.box_mm((-DX, ylo, DECK_Z), (DX, yhi, DECK_TOP))
        rv.rivets_line((-(DX - 0.02), ylo + 0.1, DECK_TOP), (-(DX - 0.02), yhi - 0.1, DECK_TOP), (0, 0, 1), 0.2)
        rv.rivets_line(((DX - 0.02), ylo + 0.1, DECK_TOP), ((DX - 0.02), yhi - 0.1, DECK_TOP), (0, 0, 1), 0.2)
        for side in (-1, 1):
            # fender lip
            d.box((side * (DX + 0.02), y0, DECK_Z + 0.02), (0.06, 2 * H, 0.18))
            # angled fender ends front & rear
            for e in (-1, 1):
                ye = y0 + e * H
                p.hexa([(side * (BH + 0.05), ye, DECK_Z), (side * DX, ye, DECK_Z),
                        (side * DX, ye + e * 0.55, DECK_Z - 0.4), (side * (BH + 0.05), ye + e * 0.55, DECK_Z - 0.4),
                        (side * (BH + 0.05), ye, DECK_TOP), (side * DX, ye, DECK_TOP),
                        (side * DX, ye + e * 0.55, DECK_Z - 0.3), (side * (BH + 0.05), ye + e * 0.55, DECK_Z - 0.3)]
                       if side * e > 0 else
                       [(side * DX, ye, DECK_Z), (side * (BH + 0.05), ye, DECK_Z),
                        (side * (BH + 0.05), ye + e * 0.55, DECK_Z - 0.4), (side * DX, ye + e * 0.55, DECK_Z - 0.4),
                        (side * DX, ye, DECK_TOP), (side * (BH + 0.05), ye, DECK_TOP),
                        (side * (BH + 0.05), ye + e * 0.55, DECK_Z - 0.3), (side * DX, ye + e * 0.55, DECK_Z - 0.3)])
                # red marker lamp on the fender end
                lamp(P, unit, mats, (side * (DX - 0.17), ye + e * 0.3, DECK_Z - 0.05), (0, e, 0.3), 0.05, 0.06,
                     lights=lights if e > 0 or unit == 'Rear' else None, energy=3, spot=80,
                     color=(1, 0.08, 0.03), cage=False)
                P(unit, 'red').cyl((side * (DX - 0.17), ye + e * 0.34, DECK_Z - 0.04), 0.045, 0.02, 'Z', 16,
                                   R=look_rot((0, e, 0.3)))
            # mud flaps
            P(unit, 'rubber', 0.01).box((side * TX, y0 - H - 0.7, 0.95), (0.9, 0.025, 0.75))
        # tow hooks
        for side in (-1, 1):
            for e in (-1, 1):
                d.torus((side * 1.2, y0 + e * (H + 0.2), 0.85), 0.11, 0.03, 'X', 20, 8)
                d.box((side * 1.2, y0 + e * (H + 0.07), 0.85), (0.12, 0.2, 0.18))

    # ===================== FRONT UNIT (tractor / cab)
    U = 'Front'
    p = P(U, 'paint', 0.035)
    pa = P(U, 'paint2', 0.03)
    d = P(U, 'dark', 0.015)
    rv = P(U, 'paint')
    gl = P(U, 'glass')

    CAB = dict(x=2.15, y0=4.15, y1=6.95, z0=DECK_TOP, z1=4.15)
    # main cab box
    P(U, 'paint', 0.16, 5).box_mm((-CAB['x'], CAB['y0'], CAB['z0']), (CAB['x'], CAB['y1'], CAB['z1']))
    # skin panels with rivets on the sides
    for side in (-1, 1):
        for (ya, yb) in ((4.32, 5.5), (5.55, 6.76)):
            panel(p, rv, (side * CAB['x'] - 0.001, ya, 1.75), (side * CAB['x'] + 0.001, yb, 2.85), 0, side)
    # nose / hood with grille
    P(U, 'paint', 0.13, 5).hexa([(-1.65, 6.95, DECK_TOP), (1.65, 6.95, DECK_TOP), (1.65, 7.95, DECK_TOP), (-1.65, 7.95, DECK_TOP),
            (-1.65, 6.95, 3.05), (1.65, 6.95, 3.05), (1.65, 7.95, 2.85), (-1.65, 7.95, 2.85)])
    rv.rivets_line((-1.42, 7.1, 3.06), (-1.42, 7.8, 2.88), (0, 0.2, 1), 0.1)
    rv.rivets_line((1.42, 7.1, 3.06), (1.42, 7.8, 2.88), (0, 0.2, 1), 0.1)
    rv.rivets_line((-1.4, 7.95, 2.62), (1.4, 7.95, 2.62), (0, 1, 0), 0.12)
    # hood hinge line and latches
    d.cyl((0, 7.0, 3.07), 0.03, 3.2, 'X', 10)
    for x in (-1.4, 1.4):
        d.box((x, 7.9, 2.7), (0.08, 0.06, 0.18))
    # grille
    d.box_mm((-1.05, 7.95, 1.95), (1.05, 8.02, 2.72))
    g = P(U, 'dark', 0.004)
    for i in range(9):
        z = 2.0 + i * 0.085
        g.box((0, 8.04, z), (2.0, 0.025, 0.04), rot('X', 30))
    for x in (-0.7, 0.0, 0.7):
        g.box((x, 8.05, 2.33), (0.04, 0.04, 0.78))
    # bumper beam under the nose
    d.box_mm((-2.3, 7.75, 1.25), (2.3, 8.15, 1.6))
    rv.rivets_line((-2.25, 8.16, 1.42), (2.25, 8.16, 1.42), (0, 1, 0), 0.15)
    # headlights in boxes at the nose corners (like the reference)
    for side in (-1, 1):
        d.box_mm((side * 1.65 - (0.45 if side > 0 else -0.45) * 0 - 0.2, 7.55, 2.2), (side * 1.65 + 0.2, 8.0, 2.75))
        lamp(P, U, mats, (side * 1.65, 8.03, 2.47), (0.0 + side * 0.05, 1, -0.06), 0.15, 0.1, big=True,
             lights=lights, energy=900, spot=40)
        # small fog lamps on the bumper
        lamp(P, U, mats, (side * 2.0, 8.17, 1.42), (0, 1, -0.05), 0.08, 0.1, lights=lights, energy=200, spot=50)

    # windshield: two flat panes, thick frames, centre pillar, visor
    wz0, wz1 = 3.12, 3.98
    fy = CAB['y1']
    for side in (-1, 1):
        xa, xb = side * 0.1, side * 1.95
        lo, hi = min(xa, xb), max(xa, xb)
        gl.box_mm((lo, fy - 0.02, wz0), (hi, fy + 0.03, wz1))
        if dressing:
            P(U, 'interior').box_mm((lo, fy - 0.6, wz0 - 0.3), (hi, fy - 0.3, wz0 - 0.05))
        # frame
        for (a, b) in (((lo - 0.06, fy, wz0 - 0.08), (hi + 0.06, fy + 0.09, wz0)),
                       ((lo - 0.06, fy, wz1), (hi + 0.06, fy + 0.09, wz1 + 0.08)),
                       ((lo - 0.08, fy, wz0), (lo, fy + 0.09, wz1)),
                       ((hi, fy, wz0), (hi + 0.08, fy + 0.09, wz1))):
            d.box_mm(a, b)
        # wiper
        d.box(((lo + hi) / 2 + 0.1, fy + 0.06, wz0 + 0.33), (0.85, 0.015, 0.025), rot('Y', side * 55))
        d.cyl(((lo + hi) / 2 + side * 0.25, fy + 0.07, wz0 + 0.03), 0.03, 0.05, 'Y', 12)
        # rubber seal hint
    rv.rivets_line((-2.1, fy + 0.01, wz0 - 0.18), (2.1, fy + 0.01, wz0 - 0.18), (0, 1, 0), 0.12)
    rv.rivets_line((-2.1, fy + 0.01, wz1 + 0.12), (2.1, fy + 0.01, wz1 + 0.12), (0, 1, 0), 0.12)
    # visor
    pa.box((0, fy + 0.25, wz1 + 0.12), (4.35, 0.5, 0.05), rot('X', 10))
    for x in (-1.9, 0, 1.9):
        d.tube((x, fy, wz1 + 0.1), (x, fy + 0.45, wz1 + 0.17), 0.02, 6)

    # side windows + doors
    for side in (-1, 1):
        sx = side * CAB['x']
        gl.box_mm((min(sx, sx + side * 0.03), 5.6, 3.05), (max(sx, sx + side * 0.03), 6.7, 3.9))
        for (a, b) in (((5.52, 2.97), (6.78, 3.05)), ((5.52, 3.9), (6.78, 3.98)),
                       ((5.52, 3.05), (5.6, 3.9)), ((6.7, 3.05), (6.78, 3.9))):
            d.box_mm((min(sx, sx + side * 0.07), a[0], a[1]), (max(sx, sx + side * 0.07), b[0], b[1]))
        # door outline, window, handle, hinges
        dx = sx + side * 0.012
        d.box_mm((min(dx, dx + side * 0.02), 4.35, 1.75), (max(dx, dx + side * 0.02), 4.4, 3.95))
        d.box_mm((min(dx, dx + side * 0.02), 5.35, 1.75), (max(dx, dx + side * 0.02), 5.4, 3.95))
        d.box_mm((min(dx, dx + side * 0.02), 4.35, 3.92), (max(dx, dx + side * 0.02), 5.4, 3.97))
        gl.box_mm((min(sx, sx + side * 0.03), 4.5, 3.1), (max(sx, sx + side * 0.03), 5.25, 3.8))
        d.box((sx + side * 0.06, 5.2, 2.6), (0.04, 0.2, 0.05))
        for z in (2.0, 3.5):
            d.cyl((sx + side * 0.04, 4.36, z), 0.03, 0.22, 'Z', 12)
        # grab handles and steps below the door
        d.tube((sx + side * 0.1, 4.3, 2.2), (sx + side * 0.1, 4.3, 3.4), 0.018, 8)
        for z in (0.9, 1.25):
            d.box((side * 2.75, 4.85, z), (0.25, 0.7, 0.03))
        d.box((side * 2.86, 4.85, 1.08), (0.03, 0.7, 0.4))
        # mirror on a tubular arm
        m0 = V((sx, 6.8, 3.6))
        m1 = V((side * 2.65, 7.05, 3.55))
        d.tube(m0, m1, 0.02, 8)
        d.tube(m0 + V((0, 0, -0.5)), m1 + V((0, 0, -0.25)), 0.02, 8)
        d.box(m1 + V((side * 0.03, 0, 0)), (0.06, 0.22, 0.42), rot('Z', side * 10))
        P(U, 'chrome').box(m1 + V((side * 0.03, -0.012, 0)), (0.05, 0.2, 0.38), rot('Z', side * 10))
        # cab side lamp (like the reference's side headlight)
        lamp(P, U, mats, (side * 2.3, 6.75, 2.7), (side * 0.15, 1, -0.05), 0.11, 0.14, big=True,
             lights=lights, energy=500, spot=35)
        d.tube((sx, 6.6, 2.7), (side * 2.3, 6.6, 2.7), 0.03, 8)

    # cab roof: rack, light bar, searchlights, beacon, horns, antenna
    rz = CAB['z1']
    p.box_mm((-1.9, 4.35, rz - 0.02), (1.9, 6.75, rz + 0.06))
    railing(d, [(-1.95, 4.35, rz + 0.08), (1.95, 4.35, rz + 0.08), (1.95, 6.7, rz + 0.08), (-1.95, 6.7, rz + 0.08)],
            h=0.35, r=0.022, post_every=0.8, closed=True)
    for i in range(4):   # light bar
        x = -1.2 + i * 0.8
        lamp(P, U, mats, (x, 6.78, rz + 0.33), (0, 1, -0.08), 0.09, 0.12, lights=lights if i in (0, 3) else None,
             energy=350, spot=45)
    d.box((0, 6.72, rz + 0.25), (2.8, 0.08, 0.06))
    # big searchlights on yokes at the roof corners, swung out to the right/forward like the reference
    for side, aim in ((-1, (0.15, 1, 0.12)), (1, (0.45, 1, 0.18))):
        c = V((side * 1.75, 6.45, rz + 0.65))
        d.cyl((c.x, c.y, rz + 0.2), 0.07, 0.3, 'Z', 16)
        d.box((c.x, c.y, rz + 0.37), (0.5, 0.08, 0.04))
        for e in (-1, 1):
            d.box((c.x + e * 0.24, c.y, c.z - 0.12), (0.03, 0.06, 0.3))
        lamp(P, U, mats, c, aim, 0.21, 0.36, big=True, lights=lights, energy=6000, spot=11, cage=False)
        d.tube(c + V((0, -0.15, 0.2)), c + V((0, 0.05, 0.22)), 0.012, 6)   # handle
    # amber beacons
    for (x, y) in ((-1.7, 4.45), (1.7, 4.45)):
        d.cyl((x, y, rz + 0.15), 0.1, 0.12, 'Z', 20)
        P(U, 'amber').cyl((x, y, rz + 0.3), 0.085, 0.2, 'Z', 20, 0.07)
        lights.append(dict(type='POINT', loc=V((x, y, rz + 0.32)), energy=40, color=(1, 0.45, 0.05), size=0.08))
    # air horns
    for k in range(2):
        d.cyl((-0.6 + k * 0.25, 5.2, rz + 0.18), 0.04, 0.6 + k * 0.15, 'Y', 12, 0.09)
    # antenna
    d.cyl((1.3, 4.6, rz + 0.12), 0.04, 0.1, 'Z', 10)
    d.cyl((1.3, 4.6, rz + 1.1), 0.008, 2.0, 'Z', 6, 0.004)

    # engine compartment behind the cab
    EY0, EY1, EZ = 1.35, 4.15, 3.95
    P(U, 'paint', 0.12, 4).box_mm((-1.85, EY0, DECK_TOP), (1.85, EY1 - 0.05, EZ))
    for side in (-1, 1):
        louvers(d, side * 1.85, 1.6, 2.6, 2.1, 3.1, side, 9)
        louvers(d, side * 1.85, 2.8, 3.8, 2.1, 3.1, side, 9)
        panel(p, rv, (side * 1.85 - 0.001, 1.45, 1.75), (side * 1.85 + 0.001, 4.0, 2.0), 0, side)
    # roof grille (radiator) and access hatch
    d.box_mm((-1.3, 1.6, EZ), (1.3, 2.9, EZ + 0.08))
    for i in range(14):
        g.box((0, 1.65 + i * 0.09, EZ + 0.1), (2.5, 0.02, 0.04))
    p.box_mm((-0.8, 3.1, EZ), (0.8, 3.9, EZ + 0.06))
    rv.rivet_frame((-0.8, 3.1, EZ), (0.8, 3.9, EZ + 0.06), 2, 1, 0.12)
    # rear face access door (gangway connection)
    d.box_mm((-0.75, EY0 - 0.03, 1.72), (0.75, EY0, 3.85))
    # exhaust stack: left side, between cab and engine bay (as in the reference)
    stacks = []
    d.box_mm((-2.3, 3.8, DECK_TOP), (-1.85, 4.15, 2.3))     # muffler box
    stacks.append(exhaust_stack(P, U, (-2.08, 3.95, 2.3), 5.45, 0.12, (0.4, 2.2), (0, -1)))
    d.tube((-1.85, 3.9, 2.0), (-2.08, 3.95, 2.0), 0.08, 12)
    # air pre-cleaner on the right
    d.cyl((2.05, 3.95, 3.3), 0.2, 1.4, 'Z', 24)
    d.cyl((2.05, 3.95, 4.08), 0.26, 0.18, 'Z', 24, 0.15)
    for z in (2.8, 3.6):
        d.torus((2.05, 3.95, z), 0.21, 0.015, 'Z', 24, 6)
    # side deck railings, ladder, fuel tanks
    for side in (-1, 1):
        railing(d, [(side * 2.52, 1.45, DECK_TOP), (side * 2.52, 3.6, DECK_TOP)], h=0.95, post_every=0.7)
        railing(d, [(side * 2.52, 1.45, DECK_TOP), (side * 1.9, 1.45, DECK_TOP)], h=0.95, post_every=0.7)
    ladder(d, (-2.72, 2.5, 0.3), (-2.72, 2.5, DECK_TOP + 0.05), 0.45, normal=(-1, 0, 0))
    # horizontal fuel tank on the right deck
    tk = P(U, 'paint2', 0.02)
    tk.cyl((2.22, 2.55, DECK_TOP + 0.36), 0.32, 1.7, 'Y', 32)
    tk.sphere((2.22, 1.7, DECK_TOP + 0.36), 0.32, (1, 0.3, 1), 24, 12)
    tk.sphere((2.22, 3.4, DECK_TOP + 0.36), 0.32, (1, 0.3, 1), 24, 12)
    for y in (1.95, 3.15):
        d.torus((2.22, y, DECK_TOP + 0.36), 0.335, 0.02, 'Y', 32, 6)
    d.cyl((2.22, 2.55, DECK_TOP + 0.71), 0.07, 0.06, 'Z', 12)

    # winch in front of the grille (big drum with cable, motor, fairlead)
    wy, wz = 8.6, 1.55
    d.box_mm((-1.25, 8.1, 1.05), (1.25, 8.95, 1.15))                 # base plate
    for x in (-0.95, 0.95):
        d.box_mm((x - 0.06, 8.2, 1.15), (x + 0.06, 8.95, 2.0))        # cheek plates
        d.cyl((x, wy, wz), 0.42, 0.05, 'X', 40)                       # drum flanges
    d.cyl((0, wy, wz), 0.26, 1.9, 'X', 32)
    cab = P(U, 'cable')
    for layer in range(3):
        rr = 0.29 + layer * 0.035
        for i in range(24):
            x = -0.86 + i * 0.075 + (0.035 if layer % 2 else 0)
            cab.torus((x, wy, wz), rr, 0.018, 'X', 28, 6)
    for x in (-1.15, 1.15):                                           # hydraulic motor & gearbox
        d.cyl((x, wy, wz), 0.2, 0.3, 'X', 24)
        d.cyl((x + (0.18 if x > 0 else -0.18), wy, wz), 0.13, 0.12, 'X', 16)
    # fairlead rollers & cable run to the hook on the blade
    d.box_mm((-0.3, 9.0, 1.1), (0.3, 9.15, 1.5))
    for z in (1.18, 1.42):
        P(U, 'bare').cyl((0, 9.1, z), 0.04, 0.5, 'X', 12)
    cab.tube((0, wy + 0.3, wz - 0.25), (0, 9.08, 1.3), 0.018, 6)
    cab.tube((0, 9.12, 1.3), (0.25, 9.3, 1.0), 0.018, 6)
    hook = P(U, 'paint2', 0.01)
    hook.torus((0.28, 9.32, 0.88), 0.09, 0.025, 'Y', 20, 8)
    # hydraulic hoses
    hz = P(U, 'rubber')
    for k in range(4):
        hz.tube((-1.0 + k * 0.6, 8.0, 2.2), (-0.9 + k * 0.6, 8.4, 1.95), 0.018, 6)

    # dozer blade with push arms and lift rams
    bl = Part('Front_Blade', mats['blade'], 0.0, coll_=coll_, recalc=False)
    nz, nx = 18, 40
    verts, faces = [], []
    BW = 3.15
    for j in range(nz + 1):
        z = 0.04 + 1.75 * j / nz
        for i in range(nx + 1):
            x = -BW - 0.35 + (2 * BW + 0.7) * i / nx
            y = 9.4 + 0.42 * ((z - 0.9) / 0.9) ** 2 - 0.4
            ax = abs(x)
            if ax > BW - 0.2:
                y += (ax - (BW - 0.2)) * 1.3
            y += (noise.noise(V((x * 1.3, z * 1.3, 0.5))) * 0.012)  # dents
            verts.append((x, y, z))
    for j in range(nz):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + nx + 1, a + nx + 2, a + 1))
    bl.raw(verts, faces)
    blade = bl.done()
    sol = blade.modifiers.new('Solidify', 'SOLIDIFY')
    sol.thickness = 0.05
    sol.offset = -1
    bv = blade.modifiers.new('Bevel', 'BEVEL'); bv.width = 0.01; bv.segments = 2; bv.limit_method = 'ANGLE'
    bk = P(U, 'blade', 0.015)
    for i in range(9):  # vertical ribs on the back
        x = -2.8 + i * 0.7
        bk.box((x, 8.92, 0.92), (0.06, 0.22, 1.6))
    bk.box((0, 8.95, 1.72), (6.3, 0.3, 0.12))
    bk.box((0, 8.95, 0.35), (6.3, 0.3, 0.12))
    for side in (-1, 1):   # end plates
        bk.hexa([(side * (BW + 0.32), 9.42, 0.04), (side * (BW + 0.38), 9.42, 0.04), (side * (BW + 0.38), 9.95, 0.04),
                 (side * (BW + 0.32), 9.95, 0.04)][::(1 if side > 0 else -1)] +
                [(side * (BW + 0.32), 9.42, 1.8), (side * (BW + 0.38), 9.42, 1.8), (side * (BW + 0.38), 9.75, 1.8),
                 (side * (BW + 0.32), 9.75, 1.8)][::(1 if side > 0 else -1)])
    cut = P(U, 'bare', 0.005)
    for i in range(7):     # bolted cutting edge segments
        x = -BW + 0.45 + i * 0.9
        cut.box((x, 9.42, 0.08), (0.88, 0.07, 0.16), rot('X', -15))
        for k in (-0.25, 0.25):
            cut.cyl((x + k, 9.47, 0.1), 0.02, 0.03, 'Y', 6)
    # push arms from the track frame to the blade
    for side in (-1, 1):
        x = side * (TRACK_X + 0.6)
        bk.tube((x, 5.6, 0.75), (side * 2.4, 8.9, 0.6), 0.1, 8)
        d.cyl((x, 5.6, 0.75), 0.14, 0.14, 'X', 20)
        # lift rams nose -> blade top
        a, b = V((side * 1.25, 7.85, 2.5)), V((side * 1.25, 8.95, 1.45))
        mid = a.lerp(b, 0.55)
        d.tube(a, mid, 0.075, 16)
        P(U, 'chrome').tube(mid, b, 0.04, 12)
        d.cyl(a, 0.09, 0.18, 'X', 16)
        d.cyl(b, 0.07, 0.2, 'X', 16)
        # tilt brace
        d.tube((side * 0.6, 8.2, 1.1), (side * 1.6, 8.92, 1.2), 0.05, 10)

    # ===================== articulation / hitch / gangway
    H = 'Hitch'
    hd = P(H, 'dark', 0.015)
    hd.box_mm((-0.35, -1.1, 0.6), (0.35, 1.45, 1.0))
    hd.cyl((0, 0.35, 0.8), 0.32, 0.6, 'Z', 32)
    hd.cyl((0, 0.35, 1.12), 0.36, 0.06, 'Z', 32)
    for k in range(12):
        a = 2 * pi * k / 12
        hd.cyl((0.27 * cos(a), 0.35 + 0.27 * sin(a), 1.16), 0.02, 0.04, 'Z', 6)
    for side in (-1, 1):   # steering rams
        a, b = V((side * 1.2, 1.4, 1.1)), V((side * 0.45, -0.95, 1.0))
        hd.tube(a, a.lerp(b, 0.55), 0.07, 14)
        P(H, 'chrome').tube(a.lerp(b, 0.55), b, 0.035, 10)
        P(H, 'rubber').tube(a + V((0, -0.2, 0.08)), b + V((0, 0.3, 0.1)), 0.02, 6)
    bellows(P(H, 'rubber', 0.01), -1.0, 1.35, DECK_TOP + 1.2, 1.7, 2.45, 14)
    # walkway plate across the joint
    hd.box_mm((-0.75, -1.0, 1.6), (0.75, 1.35, 1.65))

    # ===================== REAR UNIT (living module): sized for 2-4 players walking around inside
    U = 'Rear'
    p = P(U, 'paint', 0.03)
    pb = P(U, 'paint', 0.3, 6)
    pa = P(U, 'paint2', 0.02)
    d = P(U, 'dark', 0.015)
    rv = P(U, 'paint')
    BX, BY0, BY1, BZ = 2.3, -10.45, -1.0, 4.85      # outer box 4.6 x 9.45 x 3.2 (inside ~4.2 x 9.0 x 2.9)
    DXR = REAR_TX + 0.57
    LEN = BY1 - BY0
    def Y(t):
        return BY0 + t * LEN
    pb.box_mm((-BX, BY0, DECK_TOP), (BX, BY1, BZ))
    # skin panels on both sides
    n_pan = 6
    ys = [BY0 + 0.3 + (LEN - 0.6) * i / n_pan for i in range(n_pan + 1)]
    for side in (-1, 1):
        for a_, b_ in zip(ys, ys[1:]):
            panel(p, rv, (side * BX - 0.001, a_ + 0.03, 1.8), (side * BX + 0.001, b_ - 0.03, 3.15), 0, side)
            panel(p, rv, (side * BX - 0.001, a_ + 0.03, 3.22), (side * BX + 0.001, b_ - 0.03, BZ - 0.36), 0, side)
    # side door (left, front part) with porthole
    dy0, dy1 = Y(0.80), Y(0.80) + 1.05
    d.box_mm((-BX - 0.04, dy0, 1.72), (-BX, dy1, 3.9))
    d.torus((-BX - 0.05, (dy0 + dy1) / 2, 3.35), 0.17, 0.035, 'X', 28, 8)
    P(U, 'warm').cyl((-BX - 0.03, (dy0 + dy1) / 2, 3.35), 0.16, 0.02, 'X', 28)
    d.box((-BX - 0.08, dy1 - 0.15, 2.7), (0.04, 0.06, 0.3))
    for z in (2.0, 3.6):
        d.cyl((-BX - 0.04, dy0 + 0.02, z), 0.03, 0.22, 'Z', 12)
    # side door steps down to the deck/snow
    for k, z in enumerate((1.2, 0.8, 0.42)):
        d.box_mm((-DXR - 0.35 - 0.0 * k, dy0, z - 0.03), (-DXR + 0.05, dy1, z))
    # portholes (warm glow) and vents
    for side in (-1, 1):
        for t in (0.12, 0.3, 0.48, 0.64):
            y = Y(t)
            d.torus((side * (BX + 0.05), y, 3.7), 0.22, 0.045, 'X', 28, 8)
            for k in range(8):
                a = 2 * pi * k / 8
                d.cyl((side * (BX + 0.06), y + 0.22 * cos(a), 3.7 + 0.22 * sin(a)), 0.016, 0.03, 'X', 6)
            P(U, 'warm').cyl((side * (BX + 0.03), y, 3.7), 0.2, 0.02, 'X', 28)
            lights.append(dict(type='POINT', loc=V((side * (BX + 0.35), y, 3.7)), energy=6,
                               color=(1, 0.55, 0.25), size=0.15))
        louvers(d, side * BX, Y(0.05), Y(0.05) + 0.7, 2.0, 2.8, side, 7)
        if side > 0:
            louvers(d, side * BX, Y(0.84), Y(0.84) + 0.9, 2.0, 2.8, side, 7)
    # side decks: right = long water/fuel tank; left = jerrycan rack; railings both sides
    tk = P(U, 'paint2', 0.02)
    tx = BX + 0.3
    tk.cyl((tx, Y(0.55), DECK_TOP + 0.3), 0.24, 3.6, 'Y', 32)
    for y in (Y(0.55) - 1.8, Y(0.55) + 1.8):
        tk.sphere((tx, y, DECK_TOP + 0.3), 0.24, (1, 0.3, 1), 24, 12)
    for y in (Y(0.55) - 1.1, Y(0.55) + 1.1):
        d.torus((tx, y, DECK_TOP + 0.3), 0.255, 0.02, 'Y', 32, 6)
    for side in (-1, 1):
        railing(d, [(side * (DXR - 0.08), BY0 + 0.15, DECK_TOP), (side * (DXR - 0.08), BY1 + 0.05, DECK_TOP)], h=0.95)
    jc = P(U, 'paint2', 0.008)
    for i in range(6):
        y = Y(0.08) + i * 0.4
        jc.box((-tx, y, DECK_TOP + 0.36), (0.36, 0.17, 0.5))
        jc.box((-tx, y, DECK_TOP + 0.64), (0.12, 0.08, 0.06))
        d.cyl((-tx, y + 0.05, DECK_TOP + 0.64), 0.025, 0.06, 'Z', 8)
    # front face: gangway door (1.3 x 2.1 m) + spare track links + toolbox
    d.box_mm((-0.75, BY1, 1.72), (0.75, BY1 + 0.04, 3.9))
    for i in range(5):
        d.box((1.55, BY1 + 0.04, 2.0 + i * 0.17), (0.9, 0.05, 0.15))
    pa.box((-1.55, BY1 + 0.2, 2.1), (0.9, 0.4, 0.6))
    # rear hatch (1.2 x 2.0, game layout) with frame, hinges, wheel lock, porthole
    hy = BY0
    d.box_mm((-0.72, hy - 0.06, DECK_TOP + 0.02), (0.72, hy, DECK_TOP + 2.12))
    pa.box_mm((-0.6, hy - 0.1, DECK_TOP + 0.05), (0.6, hy - 0.06, DECK_TOP + 2.05))
    rv.rivet_frame((-0.6, hy - 0.1, DECK_TOP + 0.05), (0.6, hy - 0.06, DECK_TOP + 2.05), 1, -1, 0.11)
    for z in (DECK_TOP + 0.4, DECK_TOP + 1.7):
        d.cyl((0.66, hy - 0.12, z), 0.045, 0.3, 'Z', 12)
        d.box((0.45, hy - 0.11, z), (0.4, 0.03, 0.12))
    d.torus((-0.25, hy - 0.16, DECK_TOP + 1.0), 0.14, 0.018, 'Y', 24, 6)
    for k in range(4):
        a = pi / 4 * k
        d.tube((-0.25 - 0.14 * cos(a), hy - 0.16, DECK_TOP + 1.0 - 0.14 * sin(a)),
               (-0.25 + 0.14 * cos(a), hy - 0.16, DECK_TOP + 1.0 + 0.14 * sin(a)), 0.012, 6)
    d.torus((0, hy - 0.11, DECK_TOP + 1.55), 0.16, 0.03, 'Y', 28, 8)
    P(U, 'warm').cyl((0, hy - 0.1, DECK_TOP + 1.55), 0.15, 0.02, 'Y', 28)
    # rear platform & steps down to the snow
    d.box_mm((-1.0, hy - 0.7, DECK_Z), (1.0, hy, DECK_TOP))
    g = P(U, 'dark', 0.004)
    for z, dy in ((1.15, 0.9), (0.75, 1.05), (0.38, 1.2)):
        y = hy - dy
        g.box_mm((-0.55, y - 0.18, z - 0.03), (0.55, y + 0.18, z))
        for side in (-1, 1):
            d.box((side * 0.6, y, z + 0.2), (0.04, 0.4, 0.45))
    railing(d, [(-1.0, hy - 0.65, DECK_TOP), (-1.0, hy - 0.05, DECK_TOP)], h=1.0, post_every=0.6)
    railing(d, [(1.0, hy - 0.65, DECK_TOP), (1.0, hy - 0.05, DECK_TOP)], h=1.0, post_every=0.6)
    ladder(d, (1.55, hy - 0.07, DECK_TOP + 0.1), (1.55, hy - 0.07, BZ + 0.6), 0.45, normal=(0, -1, 0))
    # tail lights, rear work lamps
    for side in (-1, 1):
        d.box((side * 1.75, hy - 0.03, 2.2), (0.42, 0.08, 0.2))
        P(U, 'red').box((side * 1.75, hy - 0.08, 2.2), (0.38, 0.02, 0.14))
        lights.append(dict(type='POINT', loc=V((side * 1.75, hy - 0.25, 2.2)), energy=8, color=(1, 0.05, 0.02), size=0.1))
        lamp(P, U, mats, (side * 1.2, hy - 0.07, BZ - 0.3), (side * 0.2, -1, -0.35), 0.1, 0.14, lights=lights,
             energy=400, spot=55)
    # roof: rails, roof hatch, stove chimney, crates, tarp cargo, antenna, beacons, rear searchlight
    rz = BZ
    rx = BX - 0.2
    railing(d, [(-rx, BY0 + 0.15, rz), (rx, BY0 + 0.15, rz), (rx, BY1 - 0.15, rz), (-rx, BY1 - 0.15, rz)],
            h=0.55, closed=True)
    p.box_mm((-0.6, Y(0.86), rz - 0.02), (0.6, Y(0.86) + 1.0, rz + 0.12))
    d.cyl((0, Y(0.86) + 0.5, rz + 0.16), 0.08, 0.08, 'Z', 12)
    stacks.append(exhaust_stack(P, U, (-1.3, Y(0.9), rz), rz + 1.35, 0.11, (0.15, 0.8), (0, -1)))
    stacks.append(exhaust_stack(P, U, (1.25, Y(0.25), rz), rz + 0.95, 0.09, (0.1, 0.5), (0, -1)))
    cr = P(U, 'paint2', 0.015)
    for (x, t, sx, sy, sz) in ((-1.1, 0.12, 1.0, 0.9, 0.55), (-1.15, 0.24, 0.9, 0.8, 0.45),
                               (0.9, 0.5, 1.2, 1.0, 0.5), (0.95, 0.63, 1.0, 0.9, 0.4)):
        y = Y(t)
        cr.box((x, y, rz + sz / 2), (sx, sy, sz))
        for e in (-0.3, 0.3):
            d.box((x, y + e * sy, rz + sz / 2), (sx + 0.02, 0.05, sz + 0.02))
    tarp = Part('Rear_Tarp', mats['canvas'], 0.02, coll_=coll_, recalc=False)
    tv, tf = [], []
    nxx, nyy = 16, 24
    ty0, tlen = Y(0.36), 2.8
    for j in range(nyy + 1):
        for i in range(nxx + 1):
            u, v_ = i / nxx, j / nyy
            x = -1.7 + 1.4 * u
            y = ty0 + tlen * v_
            bump = sin(u * pi) * sin(v_ * pi)
            z = rz + 0.05 + 0.7 * bump ** 0.5 + noise.noise(V((x * 3, y * 3, 0.0))) * 0.05 * bump
            tv.append((x, y, z))
    for j in range(nyy):
        for i in range(nxx):
            a = j * (nxx + 1) + i
            tf.append((a, a + 1, a + nxx + 2, a + nxx + 1))
    tarp.raw(tv, tf)
    misc.append(tarp.done())
    for v_ in (0.25, 0.5, 0.75):
        yy = ty0 + tlen * v_
        d.tube((-1.7, yy, rz + 0.05), (-1.0, yy, rz + 0.78), 0.015, 6)
        d.tube((-1.0, yy, rz + 0.78), (-0.3, yy, rz + 0.05), 0.015, 6)
    # antenna mast & radio dish
    ay = Y(0.78)
    d.cyl((1.5, ay, rz + 0.9), 0.05, 1.8, 'Z', 12)
    d.cyl((1.5, ay, rz + 2.6), 0.01, 1.6, 'Z', 6, 0.004)
    d.sphere((1.5, ay + 0.15, rz + 1.6), 0.3, (1, 0.35, 1), 24, 10, rot('X', 70))
    for (x, y) in ((-rx + 0.2, BY1 - 0.35), (rx - 0.2, BY0 + 0.4)):
        d.cyl((x, y, rz + 0.06), 0.1, 0.12, 'Z', 20)
        P(U, 'amber').cyl((x, y, rz + 0.22), 0.085, 0.2, 'Z', 20, 0.07)
        lights.append(dict(type='POINT', loc=V((x, y, rz + 0.25)), energy=35, color=(1, 0.45, 0.05), size=0.08))
    lamp(P, U, mats, (0.3, BY0 + 0.45, rz + 0.55), (0.2, -1, -0.25), 0.17, 0.3, big=True, lights=lights, energy=2500,
         spot=14, cage=False)
    d.cyl((0.3, BY0 + 0.45, rz + 0.2), 0.06, 0.4, 'Z', 12)

    # ===================== stencil text
    st = []
    st.append(text_mesh('КВ-4', coll_, mats['decal'], (-CAB['x'] - 0.014, 4.87, 2.25), (90, 0, -90), 0.32))
    st.append(text_mesh('КВ-4', coll_, mats['decal'], (CAB['x'] + 0.014, 4.87, 2.25), (90, 0, 90), 0.32))
    st.append(text_mesh('МАМОНТ', coll_, mats['decal'], (-BX - 0.015, Y(0.4), 2.5), (90, 0, -90), 0.5))
    st.append(text_mesh('МАМОНТ', coll_, mats['decal'], (BX + 0.015, Y(0.4), 2.5), (90, 0, 90), 0.5))
    st.append(text_mesh('Б-07', coll_, mats['decal'], (0, 8.03, 1.78), (90, 0, 180), 0.16))

    # ===================== snow & ice on the machine
    sn = P('Front', 'snow')
    snow_cap(sn, -1.95, 1.95, 4.3, 6.8, CAB['z1'] + 0.06, 0.16, seed=1.0)
    snow_cap(sn, -1.8, 1.8, 1.4, 4.1, EZ + 0.02, 0.1, seed=2.0)
    snow_cap(sn, -1.6, 1.6, 6.98, 7.9, 2.95, 0.07, seed=8.0)
    snow_cap(sn, -2.0, 2.0, 7.8, 8.12, 1.61, 0.05, seed=9.0, edge=0.1)
    for side in (-1, 1):
        snow_cap(sn, min(side * 1.9, side * 2.6), max(side * 1.9, side * 2.6), 4.15, 7.7, DECK_TOP, 0.12,
                 seed=3.0 + side, edge=0.15)
        snow_cap(sn, min(side * 1.9, side * 2.6), max(side * 1.9, side * 2.6), 1.3, 3.75, DECK_TOP, 0.1,
                 seed=4.0 + side, edge=0.15)
    sr = P('Rear', 'snow')
    snow_cap(sr, -BX + 0.15, BX - 0.15, BY0 + 0.15, BY1 - 0.15, BZ - 0.005, 0.22, seed=5.0, edge=0.4)
    for side in (-1, 1):
        snow_cap(sr, min(side * BX, side * DXR), max(side * BX, side * DXR), BY0 - 0.1, BY1 + 0.15, DECK_TOP, 0.1,
                 seed=6.0 + side, edge=0.12)
    # snow piled up inside the blade's moldboard (scene dressing, not part of the game asset)
    bs = P('Front', 'snow') if dressing else Part('discard', None)
    pts, fs = [], []
    nxx, nzz = 90, 24
    for j in range(nzz + 1):
        for i in range(nxx + 1):
            u, v = i / nxx, j / nzz
            x = -3.3 + 6.6 * u
            z = 0.02 + 1.1 * v * (0.55 + 0.45 * (noise.noise(V((x * 0.8, 1.0, 2.0))) * 0.5 + 0.5))
            z += noise.noise(V((x * 3.0, v * 3.0, 4.0))) * 0.12 * v
            y = 9.0 + 0.5 + (1 - v) * 1.3 + noise.noise(V((x * 2, z * 2, 0.3))) * 0.18 \
                + noise.noise(V((x * 7, z * 7, 1.3))) * 0.05
            pts.append((x, y, z))
    for j in range(nzz):
        for i in range(nxx):
            a = j * (nxx + 1) + i
            fs.append((a, a + nxx + 1, a + nxx + 2, a + 1))
    bs.raw(pts, fs)
    rnd = random.Random(5)
    for k in range(70):
        x = rnd.uniform(-3.6, 3.6)
        y = rnd.uniform(9.6, 11.6)
        r = rnd.uniform(0.05, 0.22)
        bs.sphere((x, y, r * 0.4), r, (1, rnd.uniform(0.7, 1.2), rnd.uniform(0.5, 0.8)), 10, 6,
                  rot('Z', rnd.uniform(0, 90)) @ rot('X', rnd.uniform(-30, 30)))
    ic = P('Front', 'ice')
    icicles(ic, (-2.1, 6.98, CAB['z1'] - 0.02), (2.1, 6.98, CAB['z1'] - 0.02), seed=1, max_len=0.25)
    icicles(ic, (-2.0, fy + 0.5, wz1 + 0.07), (2.0, fy + 0.5, wz1 + 0.07), seed=11, max_len=0.18)
    for side in (-1, 1):
        icicles(ic, (side * 2.68, 1.4, DECK_Z - 0.06), (side * 2.68, 7.6, DECK_Z - 0.06), seed=2 + side, max_len=0.35)
        icicles(ic, (side * 2.17, 4.2, CAB['z1'] - 0.02), (side * 2.17, 6.9, CAB['z1'] - 0.02), seed=4 + side)
    icicles(ic, (-3.1, 9.25, 1.78), (3.1, 9.25, 1.78), seed=7, max_len=0.2)
    ir = P('Rear', 'ice')
    for side in (-1, 1):
        icicles(ir, (side * (DXR + 0.06), BY0 - 0.2, DECK_Z - 0.06), (side * (DXR + 0.06), BY1 + 0.15, DECK_Z - 0.06),
                seed=12 + side, max_len=0.35)
        icicles(ir, (side * (BX + 0.02), BY0 + 0.3, BZ - 0.22), (side * (BX + 0.02), BY1 - 0.3, BZ - 0.22),
                seed=14 + side, max_len=0.3)
    icicles(ir, (-1.9, BY0 - 0.02, BZ - 0.22), (1.9, BY0 - 0.02, BZ - 0.22), seed=17, max_len=0.3)

    # interior glow (warm) so the cab windows read as occupied
    lights.append(dict(type='POINT', loc=V((0, 5.6, 3.5)), energy=150, color=(1, 0.6, 0.3), size=0.4))
    if dressing:
        P('Front', 'interior').box_mm((-2.0, 4.3, DECK_TOP), (2.0, 4.4, 4.0))
    for x in ((-0.9, 0.9) if dressing else ()):   # seats silhouettes
        P('Front', 'interior').box((x, 5.6, 2.3), (0.6, 0.6, 0.1)).box((x, 5.35, 2.7), (0.6, 0.1, 0.8))

    obs = P.done()
    blade.parent = None
    return dict(objects=list(obs.values()) + misc + [blade] + st, lights=lights, stacks=stacks, mats=mats)
