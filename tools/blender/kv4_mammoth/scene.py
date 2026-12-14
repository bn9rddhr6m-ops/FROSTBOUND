"""Night blizzard scene + render. Usage: python scene.py <out_dir> [preview] [shots...]"""
import sys, os, math, random, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
from math import pi, sin, cos, radians
from mathutils import Vector, Matrix, noise
from lib import *
import vehicle

OUT = sys.argv[1] if len(sys.argv) > 1 else '/tmp/mammoth'
PREVIEW = 'preview' in sys.argv
SHOTS = [a for a in sys.argv[2:] if a not in ('preview', 'nofog', 'save', 'studio')]
NOFOG = 'nofog' in sys.argv
os.makedirs(OUT, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
VEH = coll('Mammoth')
ENV = coll('Environment')

t0 = time.time()
res = vehicle.build(VEH)
print('vehicle built in %.1fs, objects=%d' % (time.time() - t0, len(res['objects'])))
mats = res['mats']


# ----------------------------------------------------------------- ground
def ground():
    size, n = 160.0, 360
    bm = bmesh.new()
    verts = []
    for j in range(n + 1):
        for i in range(n + 1):
            x = -size / 2 + size * i / n
            y = -size / 2 + size * j / n + 10
            h = noise.noise(V((x * 0.03, y * 0.03, 0.2))) * 0.9 + noise.noise(V((x * 0.12, y * 0.12, 1.4))) * 0.25
            h += noise.noise(V((x * 0.6, y * 0.6, 3.1))) * 0.04
            h += max(0.0, abs(x) - 9) * 0.04           # gentle rise away from the path
            # flatten under & around the vehicle, carve track ruts behind it
            r = max(0.0, min(1.0, (abs(x) - 3.2) / 6.0))
            h = h * (0.08 + 0.92 * r)
            for tx in ((-2.05, 2.05) if y > 0.5 else (-2.35, 2.35)):
                d = abs(x - tx)
                if d < 0.6 and y < 9.4:
                    h -= 0.11 * (1 - (d / 0.6) ** 2) * (1.0 if y < 7.0 else (9.4 - y) / 2.4)
                elif d < 0.85 and y < 9.4:
                    h += 0.06 * (1 - (d - 0.6) / 0.25)
            # plowed berm alongside and in front of the blade
            if 9.2 < y < 12 and abs(x) < 4.2:
                h += 0.35 * sin((y - 9.2) / 2.8 * pi) * (1 - abs(x) / 4.2) ** 0.4
            for e in (-1, 1):
                bx = e * 3.9
                if y < 9.6:
                    h += 0.28 * max(0.0, 1 - abs(x - bx) / 0.9) * (0.6 + 0.4 * noise.noise(V((x, y * 0.5, 5.0))))
            verts.append(bm.verts.new((x, y, h + 0.07)))
    for j in range(n):
        for i in range(n):
            a = j * (n + 1) + i
            bm.faces.new((verts[a], verts[a + 1], verts[a + n + 2], verts[a + n + 1]))
    me = bpy.data.meshes.new('Ground')
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    ob = bpy.data.objects.new('Ground', me)
    ENV.objects.link(ob)
    me.materials.append(mat_snow('Snow_Ground', 0.95))
    return ob


def ice_slabs():
    rnd = random.Random(3)
    m = mat_ice('Ice_Slab')
    for k in range(60):
        side = rnd.choice((-1, 1))
        x = side * rnd.uniform(5.5, 20)
        y = rnd.uniform(-10, 30)
        if (-16 < x < 0 and 9 < y < 26) or (3 < x < 17 and -28 < y < -10) or abs(x) < 7:
            continue
        sx, sy, sz = rnd.uniform(1.5, 4.5), rnd.uniform(1.2, 3.5), rnd.uniform(0.25, 0.7)
        p = Part(f'IceSlab_{k}', m, 0.04, coll_=ENV)
        R = rot('Z', rnd.uniform(0, 180)) @ rot('X', rnd.uniform(-14, 14)) @ rot('Y', rnd.uniform(-14, 14))
        p.box((x, y, sz * 0.2), (sx, sy, sz), R)
        ob = p.done()
        sub = ob.modifiers.new('Sub', 'SUBSURF'); sub.levels = 3; sub.render_levels = 4
        sub.subdivision_type = 'SIMPLE'
        tex = bpy.data.textures.new(f'ice_tx{k}', 'VORONOI'); tex.noise_scale = 0.6
        dsp = ob.modifiers.new('Disp', 'DISPLACE'); dsp.texture = tex; dsp.strength = 0.6
        tex2 = bpy.data.textures.new(f'ice_tc{k}', 'CLOUDS'); tex2.noise_scale = 0.3
        dsp2 = ob.modifiers.new('Disp2', 'DISPLACE'); dsp2.texture = tex2; dsp2.strength = 0.15
        ob.modifiers.move(ob.modifiers.find('Bevel'), len(ob.modifiers) - 1)
    # distant pressure ridges / ice cliffs
    for k, (x, y, sx, sy, sz, a) in enumerate(((-34, 25, 14, 28, 9, 20), (-28, -15, 10, 22, 6, -10),
                                               (38, 30, 18, 30, 7, -25), (30, -10, 12, 16, 5, 15),
                                               (-5, 70, 40, 10, 8, 0))):
        p = Part(f'IceCliff_{k}', m, 0.0, coll_=ENV)
        p.box((x, y, sz * 0.35), (sx, sy, sz), rot('Z', a))
        ob = p.done()
        sub = ob.modifiers.new('Sub', 'SUBSURF'); sub.levels = 4; sub.render_levels = 5
        sub.subdivision_type = 'SIMPLE'
        tex = bpy.data.textures.new(f'cliff_tx{k}', 'VORONOI'); tex.noise_scale = 3.5
        dsp = ob.modifiers.new('Disp', 'DISPLACE'); dsp.texture = tex; dsp.strength = 2.5
        tex2 = bpy.data.textures.new(f'cliff_tx2{k}', 'CLOUDS'); tex2.noise_scale = 1.2
        dsp2 = ob.modifiers.new('Disp2', 'DISPLACE'); dsp2.texture = tex2; dsp2.strength = 1.2


def snowfall(center, count=9000, extent=(36, 40, 16), seed=1, avoid=()):
    rnd = random.Random(seed)
    bm = bmesh.new()
    wind = V((0.55, -0.35, -1.0)).normalized()
    R = look_rot(wind)
    tmpl = Part('t', None)
    for i in range(count):
        p = V(center) + V((rnd.uniform(-1, 1) * extent[0] / 2, rnd.uniform(-1, 1) * extent[1] / 2,
                           rnd.uniform(0, extent[2])))
        if any((p - V(a)).length < 5.0 for a in avoid):
            continue
        r = rnd.uniform(0.005, 0.012)
        L = rnd.uniform(0.03, 0.12)   # slight motion-blur streak
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0,
                                   matrix=Matrix.Translation(p) @ R.to_4x4() @ Matrix.Diagonal((r, r, L, 1)))
    me = bpy.data.meshes.new('Snowfall')
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new('Snowfall', me)
    ENV.objects.link(ob)
    m = mat_simple('Snowflake', (0.9, 0.93, 1.0), 0.6, 0, (0.75, 0.82, 1.0), 0.04)
    m.node_tree.nodes['Principled BSDF'].inputs['Transmission Weight'].default_value = 0.3
    me.materials.append(m)
    ob.visible_shadow = False
    return ob


def fog(density=0.018):
    p = Part('FogVolume', None, coll_=ENV, smooth=False)
    p.box((0, 10, 14), (150, 160, 28))
    ob = p.done()
    ob.data.materials.clear()
    nb = NB('Fog')
    nb.nt.nodes.remove(nb.bsdf)
    vol = nb.n('ShaderNodeVolumePrincipled')
    n = nb.noise(nb.mapping(nb.co, (1, 1, 1)), 0.08, 3, 0.5)
    pz = nb.sep(nb.geo.outputs['Position'])[2]
    falloff = nb.ramp(pz, 1.0, 22.0, 1.0, 0.25)
    dens = nb.mul(nb.mul(nb.ramp(n, 0.3, 0.7, 0.55, 1.4), falloff), density * 10)
    nb.link(nb.math('MULTIPLY', dens, 0.1), vol.inputs['Density'])
    vol.inputs['Color'].default_value = (0.75, 0.82, 0.95, 1)
    vol.inputs['Anisotropy'].default_value = 0.35
    nb.link(vol.outputs[0], nb.out.inputs['Volume'])
    ob.data.materials.append(nb.m)
    ob.visible_shadow = False
    return ob


def smoke(top, length=7.0, seed=0.0, dense=1.0):
    """Black diesel smoke plume drifting back with the wind."""
    top = V(top)
    p = Part('Smoke', None, coll_=ENV, smooth=False)
    d = V((0.25, -1.0, 0.55)).normalized()
    c = top + d * length / 2
    R = look_rot(d)
    p.box(c, (2.6, 2.6, length + 0.6), R)
    ob = p.done()
    ob.data.materials.clear()
    nb = NB('SmokeMat')
    nb.nt.nodes.remove(nb.bsdf)
    vol = nb.n('ShaderNodeVolumePrincipled')
    # local coords along the plume: transform object coords back into plume space
    to_local = R.transposed()
    pos = nb.geo.outputs['Position']
    sub = nb.n('ShaderNodeVectorMath', operation='SUBTRACT')
    nb.link(pos, sub.inputs[0]); sub.inputs[1].default_value = top
    vt = nb.n('ShaderNodeVectorTransform')  # placeholder unused
    # project onto plume axis and radial distance
    dot = nb.n('ShaderNodeVectorMath', operation='DOT_PRODUCT')
    nb.link(sub.outputs[0], dot.inputs[0]); dot.inputs[1].default_value = d
    t = dot.outputs['Value']
    scl = nb.n('ShaderNodeVectorMath', operation='SCALE')
    scl.inputs[0].default_value = d
    nb.link(t, scl.inputs['Scale'])
    rad = nb.n('ShaderNodeVectorMath', operation='SUBTRACT')
    nb.link(sub.outputs[0], rad.inputs[0]); nb.link(scl.outputs[0], rad.inputs[1])
    ln = nb.n('ShaderNodeVectorMath', operation='LENGTH')
    nb.link(rad.outputs[0], ln.inputs[0])
    r = ln.outputs['Value']
    width = nb.add(0.12, nb.mul(t, 0.16))
    widthc = nb.math('ADD', 0.12, nb.math('MULTIPLY', t, 0.16))
    shape = nb.ramp(nb.math('DIVIDE', r, widthc), 1.0, 0.2)
    turb = nb.noise(nb.mapping(pos, (1, 1, 1), (seed, seed, -seed)), 1.3, 8, 0.65, dist=1.2)
    turb = nb.ramp(turb, 0.35, 0.75)
    along = nb.mul(nb.ramp(t, 0.0, 0.25), nb.ramp(t, length, length * 0.3))
    dens = nb.mul(nb.mul(shape, turb), along)
    nb.link(nb.math('MULTIPLY', dens, 4.0 * dense), vol.inputs['Density'])
    vol.inputs['Color'].default_value = (0.04, 0.04, 0.045, 1)
    vol.inputs['Absorption Color'].default_value = (0.02, 0.02, 0.02, 1)
    nb.link(vol.outputs[0], nb.out.inputs['Volume'])
    ob.data.materials.append(nb.m)
    return ob


def world():
    w = bpy.data.worlds.new('Night')
    scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes['Background']
    grad = nt.nodes.new('ShaderNodeTexGradient')
    tc = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    nt.links.new(tc.outputs['Generated'], sep.inputs[0])
    mr = nt.nodes.new('ShaderNodeMapRange')
    nt.links.new(sep.outputs[2], mr.inputs[0])
    mix = nt.nodes.new('ShaderNodeMix'); mix.data_type = 'RGBA'
    nt.links.new(mr.outputs[0], mix.inputs[0])
    mix.inputs[6].default_value = (0.05, 0.07, 0.11, 1)
    mix.inputs[7].default_value = (0.006, 0.009, 0.018, 1)
    mr.inputs['From Min'].default_value = 0.5
    mr.inputs['From Max'].default_value = 0.8
    nt.links.new(mix.outputs[2], bg.inputs['Color'])
    bg.inputs['Strength'].default_value = 1.0


def add_lights(lights):
    sun = bpy.data.lights.new('Moon', 'SUN')
    sun.energy = 0.5
    sun.color = (0.62, 0.72, 1.0)
    sun.angle = radians(2)
    so = bpy.data.objects.new('Moon', sun)
    ENV.objects.link(so)
    so.rotation_euler = V((0.9, -0.35, -0.55)).to_track_quat('-Z', 'Y').to_euler()
    for i, L in enumerate(lights):
        ld = bpy.data.lights.new(f'L{i}', L['type'])
        ld.energy = L['energy']
        ld.color = L['color']
        ld.shadow_soft_size = L.get('size', 0.1)
        if L['type'] == 'SPOT':
            ld.spot_size = radians(L['spot'])
            ld.spot_blend = 0.35
        lo = bpy.data.objects.new(f'Light_{i}', ld)
        VEH.objects.link(lo)
        lo.location = L['loc']
        if 'dir' in L:
            lo.rotation_euler = V((0, 0, -1)).rotation_difference(V(L['dir']).normalized()).to_euler()


def camera(name, loc, target, lens=35, shift=(0, 0)):
    cd = bpy.data.cameras.new(name)
    cd.lens = lens
    cd.shift_x, cd.shift_y = shift
    cd.clip_end = 400
    co = bpy.data.objects.new(name, cd)
    ENV.objects.link(co)
    co.location = loc
    co.rotation_euler = (V(target) - V(loc)).to_track_quat('-Z', 'Y').to_euler()
    return co


ground()
ice_slabs()
world()
add_lights(res['lights'])
for i, s in enumerate(res['stacks']):
    smoke(s, [9.0, 6.0, 4.0][i % 3], seed=i * 3.7, dense=[1.0, 0.7, 0.35][i % 3])
if not NOFOG:
    fog(0.02)


cams = {
    'hero': camera('cam_hero', (-7.2, 15.2, 1.35), (0.3, 4.0, 2.5), 24),
    'side': camera('cam_side', (-29, -0.8, 3.0), (0, -0.8, 2.3), 36),
    'rear': camera('cam_rear', (10.5, -22.5, 3.4), (0, -6.0, 2.5), 30),
    'detail': camera('cam_detail', (-6.2, 12.6, 1.0), (-1.6, 7.4, 1.3), 28),
    'top': camera('cam_top', (-14, 16, 13), (0, 1.5, 1.5), 32),
}

STUDIO = 'studio' in sys.argv
if not STUDIO:
    snowfall((-2, 8, 0), 16000, (40, 44, 14), avoid=[c.location for c in cams.values()])
else:
    for ob in list(ENV.objects):
        if ob.name.startswith(('Smoke', 'Fog', 'Ice')):
            bpy.data.objects.remove(ob)
    bg = scene.world.node_tree.nodes['Background']; bg.inputs['Strength'].default_value = 25
    bpy.data.objects['Moon'].data.energy = 3.0

# ---------------------------------------------------------------- render
scene.render.engine = 'CYCLES'
cy = scene.cycles
cy.device = 'CPU'
cy.samples = 24 if PREVIEW else 96
cy.use_adaptive_sampling = True
cy.adaptive_threshold = 0.02
cy.use_denoising = True
cy.denoiser = 'OPENIMAGEDENOISE'
cy.max_bounces = 6
cy.diffuse_bounces = 3
cy.glossy_bounces = 3
cy.transmission_bounces = 6
cy.volume_bounces = 1
cy.volume_step_rate = 4.0 if PREVIEW else 2.0
cy.sample_clamp_indirect = 8.0
cy.use_light_tree = True
scene.render.resolution_x = 960 if PREVIEW else 1600
scene.render.resolution_y = 540 if PREVIEW else 900
scene.render.image_settings.file_format = 'PNG'
scene.view_settings.view_transform = 'AgX'
try:
    scene.view_settings.look = 'AgX - Medium High Contrast'
except Exception:
    pass
scene.view_settings.exposure = 0.85
scene.render.threads_mode = 'AUTO'

if 'save' in sys.argv:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, 'mammoth_scene.blend'))

for name in (SHOTS or ['hero']):
    scene.camera = cams[name]
    scene.render.filepath = os.path.join(OUT, f'{name}.png')
    t = time.time()
    bpy.ops.render.render(write_still=True)
    print(f'rendered {name} in {time.time() - t:.0f}s', flush=True)
