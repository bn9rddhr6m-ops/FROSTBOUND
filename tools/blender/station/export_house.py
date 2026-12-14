"""Bake and export the NORD-7 living house for the game.

    /tmp/bpyenv/bin/python tools/blender/station/export_house.py [size=4096] [samples=48]

Writes assets/station/nord7_house.glb (geometry, named material slots, UV0 in
metres for tiling photo-scans, UV1 atlas) and nord7_house_masks.png
(R = large-scale ambient occlusion, G = edge wear from curvature,
B = crevice occlusion). Collision comes out as '*-colonly' meshes.
"""
import math
import os
import sys
import time

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import house  # noqa: E402  (builds into the scene on build())

ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'station')
ARGS = dict(a.split('=', 1) for a in sys.argv[1:] if '=' in a)
SIZE = int(ARGS.get('size', 4096))
SAMPLES = int(ARGS.get('samples', 48))
T0 = time.time()


def log(*a):
    print('[%5.0fs]' % (time.time() - T0), *a, flush=True)


def select(objs, active=None):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or objs[0]


obs, col = house.build()
log('built', len(obs), 'parts')

# 1. apply bevels (keeps hardened custom normals) and join into one mesh
select(obs)
bpy.ops.object.convert(target='MESH')
bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
ob.name = ob.data.name = 'nord7_house'
me = ob.data
log('joined', len(me.polygons), 'faces')

# 2. UV0: box projection in metres (game axes, before turning to z-up)
n = len(me.loops)
co = np.empty(len(me.vertices) * 3, np.float32)
me.vertices.foreach_get('co', co)
co = co.reshape(-1, 3)
lv = np.empty(n, np.int32)
me.loops.foreach_get('vertex_index', lv)
nrm = np.empty(len(me.polygons) * 3, np.float32)
me.polygons.foreach_get('normal', nrm)
nrm = np.abs(nrm.reshape(-1, 3))
ls = np.empty(len(me.polygons), np.int32)
lt = np.empty(len(me.polygons), np.int32)
me.polygons.foreach_get('loop_start', ls)
me.polygons.foreach_get('loop_total', lt)
poly_of_loop = np.repeat(np.arange(len(me.polygons)), lt)
ax = np.argmax(nrm, axis=1)[poly_of_loop]
p = co[lv]
uv = np.where(ax[:, None] == 0, p[:, [2, 1]], np.where(ax[:, None] == 1, p[:, [0, 2]], p[:, [0, 1]]))
while me.uv_layers:
    me.uv_layers.remove(me.uv_layers[0])
uv0 = me.uv_layers.new(name='UV0')
uv0.data.foreach_set('uv', uv.astype(np.float32).ravel())

# 3. turn game y-up into Blender z-up
ob.rotation_euler = (math.pi / 2, 0, 0)
select([ob])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
col.rotation_euler = (math.pi / 2, 0, 0)
select([col])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

# 4. UV1 atlas for baked masks
uv1 = me.uv_layers.new(name='UV1')
me.uv_layers.active = uv1
select([ob])
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.0015, area_weight=0.0, scale_to_bounds=False)
bpy.ops.uv.pack_islands(margin=0.0015, rotate=True)
bpy.ops.object.mode_set(mode='OBJECT')
area = sum(p.area for p in me.polygons)
log('unwrapped; surface %.0f m2, ~%.1f cm per texel' % (area, 100 * math.sqrt(area / (SIZE * SIZE * 0.7))))

# 5. bakes
sc = bpy.context.scene
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = SAMPLES
sc.render.bake.margin = 6
sc.render.bake.use_clear = True
if sc.world is None:
    sc.world = bpy.data.worlds.new('w')


def bake_target(name):
    img = bpy.data.images.new(name, SIZE, SIZE, alpha=False, float_buffer=False)
    img.colorspace_settings.name = 'Non-Color'
    for m in me.materials:
        nt = m.node_tree
        t = nt.nodes.get('BAKE') or nt.nodes.new('ShaderNodeTexImage')
        t.name = 'BAKE'
        t.image = img
        nt.nodes.active = t
    return img


def pixels(img):
    a = np.empty(SIZE * SIZE * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(SIZE, SIZE, 4)[:, :, 0].copy()


select([ob])
chan = {}
for key, dist in (('ao', 1.4), ('crevice', 0.12)):
    sc.world.light_settings.distance = dist
    img = bake_target('mask_' + key)
    bpy.ops.object.bake(type='AO')
    chan[key] = pixels(img)
    log('baked', key)

# edge wear: where the rounded (Bevel node) normal departs from the true one
saved = []
for m in me.materials:
    nt = m.node_tree
    out = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')
    prev = out.inputs['Surface'].links[0].from_socket if out.inputs['Surface'].links else None
    geo = nt.nodes.new('ShaderNodeNewGeometry')
    bev = nt.nodes.new('ShaderNodeBevel')
    bev.samples = 8
    bev.inputs['Radius'].default_value = 0.035
    dot = nt.nodes.new('ShaderNodeVectorMath')
    dot.operation = 'DOT_PRODUCT'
    ramp = nt.nodes.new('ShaderNodeMapRange')
    ramp.inputs['From Min'].default_value = 0.995
    ramp.inputs['From Max'].default_value = 0.8
    em = nt.nodes.new('ShaderNodeEmission')
    nt.links.new(bev.outputs['Normal'], dot.inputs[0])
    nt.links.new(geo.outputs['Normal'], dot.inputs[1])
    nt.links.new(dot.outputs['Value'], ramp.inputs['Value'])
    nt.links.new(ramp.outputs['Result'], em.inputs['Color'])
    nt.links.new(em.outputs[0], out.inputs['Surface'])
    saved.append((m, out, prev, (geo, bev, dot, ramp, em)))
img = bake_target('mask_edge')
sc.cycles.samples = max(8, SAMPLES // 4)
bpy.ops.object.bake(type='EMIT')
chan['edge'] = pixels(img)
log('baked edge')
for m, out, prev, nodes in saved:
    nt = m.node_tree
    for nd in nodes:
        nt.nodes.remove(nd)
    if prev:
        nt.links.new(prev, out.inputs['Surface'])
    nt.nodes.remove(nt.nodes['BAKE'])

os.makedirs(OUT, exist_ok=True)
rgb = np.stack([chan['ao'], chan['edge'], chan['crevice'], np.ones_like(chan['ao'])], axis=-1)
mask = bpy.data.images.new('nord7_house_masks', SIZE, SIZE, alpha=False)
mask.colorspace_settings.name = 'Non-Color'
mask.pixels.foreach_set(rgb.astype(np.float32).ravel())
mask.filepath_raw = os.path.join(OUT, 'nord7_house_masks.png')
mask.file_format = 'PNG'
mask.save()
log('saved masks')

# 6. export (materials stay as named slots without textures)
for img in list(bpy.data.images):
    if img.name.startswith('mask_'):
        bpy.data.images.remove(img)
glb = os.path.join(OUT, 'nord7_house.glb')
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.export_scene.gltf(filepath=glb, export_format='GLB', use_selection=False, export_apply=True,
                          export_yup=True, export_texcoords=True, export_normals=True,
                          export_extras=False, export_lights=False, export_cameras=False)
log('exported', glb, os.path.getsize(glb) // 1024, 'KB')
