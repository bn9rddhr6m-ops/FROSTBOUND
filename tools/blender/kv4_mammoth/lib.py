"""Helpers for procedural modeling and materials (Blender 5.3, bpy)."""
import bpy, bmesh, math, random
from math import pi, sin, cos, radians
from mathutils import Vector, Matrix, noise

V = Vector


def coll(name, parent=None):
    c = bpy.data.collections.get(name) or bpy.data.collections.new(name)
    if c.name not in (parent or bpy.context.scene.collection).children:
        (parent or bpy.context.scene.collection).children.link(c)
    return c


def rot(axis, deg):
    return Matrix.Rotation(radians(deg), 3, axis)


def look_rot(d, up=V((0, 0, 1))):
    """3x3 rotation mapping local +Z onto direction d."""
    return V((0, 0, 1)).rotation_difference(V(d).normalized()).to_matrix()


class Part:
    """Accumulates primitives (world coordinates) into one mesh object."""

    def __init__(self, name, mat, bevel=0.0, seg=2, angle=35, coll_=None, smooth=True, recalc=True):
        self.recalc = recalc
        self.name, self.mat, self.bevel, self.seg = name, mat, bevel, seg
        self.angle, self.coll, self.smooth = angle, coll_, smooth
        self.bm = bmesh.new()
        self.extra_mats = []

    # --- primitives -------------------------------------------------------
    def box(self, c, s, R=None):
        M = Matrix.Translation(V(c)) @ (R.to_4x4() if R else Matrix()) @ Matrix.Diagonal((*s, 1))
        bmesh.ops.create_cube(self.bm, size=1.0, matrix=M)
        return self

    def box_mm(self, lo, hi, R=None):
        lo, hi = V(lo), V(hi)
        return self.box((lo + hi) / 2, hi - lo, R)

    def cyl(self, c, r, depth, axis='Z', segs=24, r2=None, R=None):
        ax = {'X': Matrix.Rotation(pi / 2, 4, 'Y'), 'Y': Matrix.Rotation(-pi / 2, 4, 'X'), 'Z': Matrix()}[axis]
        M = Matrix.Translation(V(c)) @ (R.to_4x4() if R else Matrix()) @ ax
        bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs,
                              radius1=r, radius2=(r if r2 is None else r2), depth=depth, matrix=M)
        return self

    def tube(self, p0, p1, r, segs=12, r2=None):
        p0, p1 = V(p0), V(p1)
        d = p1 - p0
        if d.length < 1e-5:
            return self
        return self.cyl((p0 + p1) / 2, r, d.length, 'Z', segs, r2, look_rot(d))

    def sphere(self, c, r, scale=(1, 1, 1), u=16, v=10, R=None):
        M = Matrix.Translation(V(c)) @ (R.to_4x4() if R else Matrix()) @ Matrix.Diagonal((*scale, 1))
        bmesh.ops.create_uvsphere(self.bm, u_segments=u, v_segments=v, radius=r, matrix=M)
        return self

    def torus(self, c, R_, r, axis='X', segs=32, rsegs=8, R=None):
        ax = {'X': Matrix.Rotation(pi / 2, 4, 'Y'), 'Y': Matrix.Rotation(-pi / 2, 4, 'X'), 'Z': Matrix()}[axis]
        M = Matrix.Translation(V(c)) @ (R.to_4x4() if R else Matrix()) @ ax
        verts = []
        for i in range(segs):
            a = 2 * pi * i / segs
            for j in range(rsegs):
                b = 2 * pi * j / rsegs
                p = V(((R_ + r * cos(b)) * cos(a), (R_ + r * cos(b)) * sin(a), r * sin(b)))
                verts.append(self.bm.verts.new(M @ p))
        for i in range(segs):
            for j in range(rsegs):
                a = verts[i * rsegs + j]
                b = verts[((i + 1) % segs) * rsegs + j]
                c_ = verts[((i + 1) % segs) * rsegs + (j + 1) % rsegs]
                d = verts[i * rsegs + (j + 1) % rsegs]
                self.bm.faces.new((a, b, c_, d))
        return self

    def hexa(self, pts):
        """8 corners: bottom quad (4) then top quad (4), CCW seen from above."""
        vs = [self.bm.verts.new(V(p)) for p in pts]
        idx = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        for f in idx:
            self.bm.faces.new([vs[i] for i in f])
        return self

    def raw(self, verts, faces, M=Matrix()):
        vs = [self.bm.verts.new(M @ V(p)) for p in verts]
        for f in faces:
            self.bm.faces.new([vs[i] for i in f])
        return self

    def rivets_line(self, p0, p1, n_dir, spacing=0.13, r=0.016, skip_ends=True):
        p0, p1 = V(p0), V(p1)
        L = (p1 - p0).length
        n = max(1, int(L / spacing))
        R = look_rot(n_dir)
        for i in range(n + 1):
            if skip_ends and (i == 0 or i == n) and n > 2:
                continue
            p = p0.lerp(p1, i / n)
            self.sphere(p, r, (1, 1, 0.55), u=8, v=4, R=R)
        return self

    def rivet_frame(self, lo, hi, axis, sign, spacing=0.13, r=0.016, inset=0.05):
        """Rivets around a rectangle lying on a plane normal to `axis` at the given face."""
        lo, hi = V(lo), V(hi)
        n = V((0, 0, 0)); n[axis] = sign
        o = [i for i in range(3) if i != axis]
        face = hi[axis] if sign > 0 else lo[axis]
        def P(a, b):
            p = V((0, 0, 0)); p[axis] = face; p[o[0]] = a; p[o[1]] = b; return p
        a0, a1 = lo[o[0]] + inset, hi[o[0]] - inset
        b0, b1 = lo[o[1]] + inset, hi[o[1]] - inset
        for (p, q) in ((P(a0, b0), P(a1, b0)), (P(a1, b0), P(a1, b1)), (P(a1, b1), P(a0, b1)), (P(a0, b1), P(a0, b0))):
            self.rivets_line(p, q, n, spacing, r, skip_ends=False)
        return self

    # --- finish ---------------------------------------------------------
    def done(self):
        if len(self.bm.verts) == 0:
            self.bm.free()
            return None
        if self.recalc:
            bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        ob = bpy.data.objects.new(self.name, me)
        (self.coll or bpy.context.scene.collection).objects.link(ob)
        me.materials.append(self.mat)
        if self.smooth:
            me.shade_smooth()
            me.set_sharp_from_angle(angle=radians(self.angle))
        if self.bevel > 0:
            m = ob.modifiers.new('Bevel', 'BEVEL')
            m.width = self.bevel
            m.segments = self.seg
            m.limit_method = 'ANGLE'
            m.angle_limit = radians(40)
            m.harden_normals = True
            m.use_clamp_overlap = True
        return ob


class Pools:
    """Parts keyed by (unit, material key, bevel) so each unit stays a separate node."""

    def __init__(self, mats, coll_):
        self.mats, self.coll, self.parts = mats, coll_, {}

    def __call__(self, unit, mk, bevel=0.0, seg=2):
        key = (unit, mk, bevel)
        if key not in self.parts:
            name = f"{unit}_{mk}" + (f"_b{int(bevel*1000)}" if bevel else "")
            self.parts[key] = Part(name, self.mats[mk], bevel, seg, coll_=self.coll,
                                   recalc=mk not in ('snow', 'ice'))
        return self.parts[key]

    def done(self):
        obs = {}
        for k, p in self.parts.items():
            ob = p.done()
            if ob:
                obs[k] = ob
        return obs


# ============================ materials ===================================

class NB:
    def __init__(self, name):
        self.m = bpy.data.materials.new(name)
        self.m.use_nodes = True
        self.nt = self.m.node_tree
        self.nt.nodes.clear()
        self.out = self.n('ShaderNodeOutputMaterial')
        self.bsdf = self.n('ShaderNodeBsdfPrincipled')
        self.link(self.bsdf.outputs[0], self.out.inputs[0])
        tc = self.n('ShaderNodeTexCoord')
        self.co = tc.outputs['Object']
        self.geo = self.n('ShaderNodeNewGeometry')

    def n(self, t, **kw):
        node = self.nt.nodes.new(t)
        for k, v in kw.items():
            setattr(node, k, v)
        return node

    def link(self, a, b):
        self.nt.links.new(a, b)

    def set(self, sock, val):
        if isinstance(val, bpy.types.NodeSocket):
            self.link(val, sock)
        else:
            try:
                sock.default_value = val
            except (TypeError, ValueError):
                sock.default_value = (*val, 1.0)

    def mapping(self, vec, scale=(1, 1, 1), loc=(0, 0, 0)):
        m = self.n('ShaderNodeMapping')
        self.set(m.inputs['Vector'], vec)
        m.inputs['Scale'].default_value = scale
        m.inputs['Location'].default_value = loc
        return m.outputs[0]

    def noise(self, vec, scale, detail=6.0, rough=0.6, dist=0.0, col=False):
        t = self.n('ShaderNodeTexNoise')
        self.set(t.inputs['Vector'], vec)
        t.inputs['Scale'].default_value = scale
        t.inputs['Detail'].default_value = detail
        t.inputs['Roughness'].default_value = rough
        t.inputs['Distortion'].default_value = dist
        return t.outputs['Color' if col else 'Fac']

    def voronoi(self, vec, scale, out='Distance'):
        t = self.n('ShaderNodeTexVoronoi')
        self.set(t.inputs['Vector'], vec)
        t.inputs['Scale'].default_value = scale
        return t.outputs[out]

    def ramp(self, x, a, b, lo=0.0, hi=1.0):
        m = self.n('ShaderNodeMapRange', clamp=True)
        self.set(m.inputs['Value'], x)
        m.inputs['From Min'].default_value = a
        m.inputs['From Max'].default_value = b
        m.inputs['To Min'].default_value = lo
        m.inputs['To Max'].default_value = hi
        return m.outputs[0]

    def math(self, op, a, b=0.0, clamp=False):
        m = self.n('ShaderNodeMath', operation=op, use_clamp=clamp)
        self.set(m.inputs[0], a)
        self.set(m.inputs[1], b)
        return m.outputs[0]

    def mul(self, a, b): return self.math('MULTIPLY', a, b, True)
    def add(self, a, b): return self.math('ADD', a, b, True)
    def maxf(self, a, b): return self.math('MAXIMUM', a, b)

    def mixc(self, f, a, b):
        m = self.n('ShaderNodeMix', data_type='RGBA')
        self.set(m.inputs[0], f)
        self.set(m.inputs[6], a)
        self.set(m.inputs[7], b)
        return m.outputs[2]

    def mixf(self, f, a, b):
        m = self.n('ShaderNodeMix', data_type='FLOAT')
        self.set(m.inputs[0], f)
        self.set(m.inputs[2], a)
        self.set(m.inputs[3], b)
        return m.outputs[0]

    def sep(self, vec):
        s = self.n('ShaderNodeSeparateXYZ')
        self.set(s.inputs[0], vec)
        return s.outputs

    def bump(self, h, strength=0.3, dist=0.01, normal=None):
        b = self.n('ShaderNodeBump')
        self.set(b.inputs['Height'], h)
        b.inputs['Strength'].default_value = strength
        b.inputs['Distance'].default_value = dist
        if normal is not None:
            self.link(normal, b.inputs['Normal'])
        return b.outputs[0]

    def p(self, name, val):
        self.set(self.bsdf.inputs[name], val)


def snow_mask(nb, amount=1.0, up_lo=0.5, up_hi=0.85, scale=3.0):
    nz = nb.sep(nb.geo.outputs['Normal'])[2]
    up = nb.ramp(nz, up_lo, up_hi)
    n = nb.noise(nb.co, scale, 8, 0.65)
    cover = nb.ramp(n, 0.5 - 0.25 * amount, 0.58 - 0.25 * amount)
    return nb.mul(nb.mul(up, cover), amount)


def mat_weathered(name, base, metallic=0.0, rough=0.55, rust=0.5, wear=0.5, dirt=0.6, snow=1.0,
                  rust_col=(0.20, 0.075, 0.025), streaks=True, frost=1.0):
    nb = NB(name)
    co = nb.co
    base = V(base)
    v1 = nb.noise(co, 1.3, 6, 0.55)
    c = nb.mixc(nb.ramp(v1, 0.3, 0.7), tuple(base * 0.75), tuple(base * 1.2))
    # rust patches
    n2 = nb.noise(co, 0.9, 10, 0.62, dist=0.3)
    patch = nb.ramp(n2, 0.66 - 0.2 * rust, 0.74 - 0.2 * rust)
    n4 = nb.noise(co, 22, 10, 0.7)
    fine = nb.ramp(n4, 0.42, 0.62)
    rust_m = nb.mul(patch, nb.add(0.35, fine))
    if streaks:
        cs = nb.mapping(co, scale=(7, 7, 0.45))
        n3 = nb.noise(cs, 2.2, 4, 0.5)
        st = nb.mul(nb.ramp(n3, 0.56, 0.74), 0.85 * rust)
        rust_m = nb.maxf(rust_m, st)
    rust_m = nb.math('MINIMUM', rust_m, 1.0)
    rc = nb.mixc(nb.ramp(n4, 0.3, 0.7), rust_col, tuple(V(rust_col) * 0.45))
    c = nb.mixc(rust_m, c, rc)
    # edge wear (bevel trick)
    bev = nb.n('ShaderNodeBevel', samples=6)
    bev.inputs['Radius'].default_value = 0.025
    dot = nb.n('ShaderNodeVectorMath', operation='DOT_PRODUCT')
    nb.link(bev.outputs[0], dot.inputs[0])
    nb.link(nb.geo.outputs['Normal'], dot.inputs[1])
    edge = nb.ramp(dot.outputs['Value'], 0.995, 0.93)
    n5 = nb.noise(co, 16, 10, 0.7)
    wear_m = nb.mul(nb.mul(edge, nb.ramp(n5, 0.35, 0.55)), 1.6 * wear)
    wear_m = nb.math('MINIMUM', wear_m, 1.0)
    c = nb.mixc(wear_m, c, (0.32, 0.31, 0.30))
    # grime near the ground
    pz = nb.sep(nb.geo.outputs['Position'])[2]
    dm = nb.mul(nb.ramp(pz, 1.6, 0.1), nb.ramp(nb.noise(co, 3, 6), 0.35, 0.6))
    dm = nb.mul(dm, dirt)
    c = nb.mixc(dm, c, (0.045, 0.04, 0.035))
    # frost & snow
    fr = nb.mul(nb.ramp(nb.noise(co, 35, 4, 0.5), 0.68, 0.85), 0.18 * frost)
    c = nb.mixc(fr, c, (0.75, 0.80, 0.86))
    sm = snow_mask(nb, snow)
    c = nb.mixc(sm, c, (0.86, 0.90, 0.96))
    nb.p('Base Color', c)
    r = nb.mixf(rust_m, rough, 0.88)
    r = nb.mixf(wear_m, r, 0.32)
    r = nb.mixf(dm, r, 0.92)
    r = nb.mixf(fr, r, 0.7)
    r = nb.mixf(sm, r, 0.6)
    nb.p('Roughness', r)
    m = nb.mixf(rust_m, metallic, 0.0)
    m = nb.mixf(wear_m, m, 1.0)
    m = nb.mixf(nb.maxf(sm, dm), m, 0.0)
    nb.p('Metallic', m)
    nb.p('Subsurface Weight', nb.mul(sm, 0.25))
    nb.bsdf.inputs['Subsurface Radius'].default_value = (0.4, 0.5, 0.7)
    nb.bsdf.inputs['Subsurface Scale'].default_value = 0.02
    h = nb.add(nb.mul(rust_m, 0.6), nb.mul(n4, 0.15))
    h = nb.add(h, nb.mul(sm, 1.0))
    nb.p('Normal', nb.bump(h, 0.35, 0.006))
    return nb.m


def mat_simple(name, col, rough=0.5, metal=0.0, emit=None, emit_str=0.0, transm=0.0, ior=1.45, alpha=1.0):
    nb = NB(name)
    nb.p('Base Color', col)
    nb.p('Roughness', rough)
    nb.p('Metallic', metal)
    nb.p('IOR', ior)
    if transm:
        nb.p('Transmission Weight', transm)
    if emit:
        nb.p('Emission Color', emit)
        nb.p('Emission Strength', emit_str)
    return nb.m


def mat_glass(name, frost=0.6, tint=(0.85, 0.9, 0.95)):
    nb = NB(name)
    nb.p('Base Color', tint)
    nb.p('Transmission Weight', 1.0)
    nb.p('IOR', 1.5)
    # frost creeping in from the bottom and edges of the pane
    n = nb.noise(nb.co, 12, 10, 0.7, dist=0.5)
    pz = nb.sep(nb.geo.outputs['Position'])[2]
    f = nb.mul(nb.ramp(n, 0.55 - 0.15 * frost, 0.62 - 0.15 * frost), frost)
    nb.p('Roughness', nb.mixf(f, 0.03, 0.45))
    nb.p('Normal', nb.bump(nb.noise(nb.co, 60, 4), 0.08, 0.002))
    return nb.m


def mat_snow(name, bright=1.0):
    nb = NB(name)
    co = nb.co
    n = nb.noise(co, 0.6, 6)
    nb.p('Base Color', nb.mixc(nb.ramp(n, 0.3, 0.7), (0.74 * bright, 0.80 * bright, 0.90 * bright),
                                 (0.86 * bright, 0.90 * bright, 0.97 * bright)))
    nb.p('Roughness', 0.62)
    nb.p('Subsurface Weight', 0.35)
    nb.bsdf.inputs['Subsurface Radius'].default_value = (0.6, 0.8, 1.0)
    nb.bsdf.inputs['Subsurface Scale'].default_value = 0.04
    h = nb.add(nb.mul(nb.noise(co, 9, 8, 0.6), 0.6), nb.mul(nb.noise(co, 70, 4), 0.25))
    nb.p('Normal', nb.bump(h, 0.3, 0.01))
    # sparkle: tiny voronoi points -> low roughness specks
    vo = nb.voronoi(co, 400, 'Distance')
    sp = nb.ramp(vo, 0.08, 0.0)
    nb.p('Roughness', nb.mixf(sp, 0.62, 0.05))
    return nb.m


def mat_ice(name):
    nb = NB(name)
    co = nb.co
    n = nb.noise(co, 1.5, 8, 0.6, dist=0.4)
    nb.p('Base Color', nb.mixc(n, (0.42, 0.62, 0.74), (0.70, 0.84, 0.92)))
    nb.p('Roughness', nb.ramp(nb.noise(co, 6, 6), 0.3, 0.7, 0.08, 0.35))
    nb.p('Subsurface Weight', 0.8)
    nb.bsdf.inputs['Subsurface Radius'].default_value = (0.3, 0.6, 1.0)
    nb.bsdf.inputs['Subsurface Scale'].default_value = 0.3
    nb.p('Transmission Weight', 0.25)
    sm = snow_mask(nb, 1.0, 0.55, 0.8, 1.5)
    nb.p('Base Color', nb.mixc(sm, nb.bsdf.inputs['Base Color'].links[0].from_socket, (0.85, 0.9, 0.96)))
    nb.p('Normal', nb.bump(nb.add(nb.mul(nb.voronoi(co, 3, 'Distance'), 0.5), nb.mul(n, 0.5)), 0.4, 0.03))
    return nb.m
