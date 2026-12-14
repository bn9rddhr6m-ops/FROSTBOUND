"""Build the crawler alone, bake its procedural PBR materials to texture atlases, export .glb for Godot.

Usage: python export.py <out_dir> [tex_size]
"""
import sys, os, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
from math import radians
from mathutils import Vector, Matrix
from lib import coll, mat_simple
import vehicle

OUT = sys.argv[1] if len(sys.argv) > 1 else '/tmp/mammoth_export'
SIZE = int(sys.argv[2]) if len(sys.argv) > 2 else 2048
GAME = 'game' in sys.argv   # game asset: 2048 atlases, animated track links instead of static belts
os.makedirs(OUT, exist_ok=True)
T0 = time.time()
def log(*a): print('[%5.0fs]' % (time.time() - T0), *a, flush=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
VEH = coll('Mammoth')
res = vehicle.build(VEH, dressing=False)
log('built')

PIVOT = Vector((0.0, 0.35, 0.8))     # articulation joint between the two units

# --- markers for lights (Godot side creates real SpotLight3D/OmniLight3D from these)
markers = []
for i, L in enumerate(res['lights']):
    y = L['loc'].y
    unit = 'Front' if y > PIVOT.y else 'Rear'
    kind = 'Spot' if L['type'] == 'SPOT' else 'Omni'
    e = bpy.data.objects.new(f"{unit}_Light{kind}_{i:02d}", None)
    e.empty_display_type = 'SINGLE_ARROW'
    VEH.objects.link(e)
    e.location = L['loc']
    if 'dir' in L:
        # empty's -Z (Godot light forward after Y-up conversion) points along the beam
        e.rotation_euler = L['dir'].to_track_quat('-Z', 'Y').to_euler()
    e['light_energy_w'] = float(L['energy'])
    e['light_color'] = list(L['color'])
    if 'spot' in L:
        e['spot_angle_deg'] = float(L['spot'])
    markers.append(e)
for i, s in enumerate(res['stacks']):
    e = bpy.data.objects.new(f"{'Front' if s.y > PIVOT.y else 'Rear'}_ExhaustTop_{i}", None)
    VEH.objects.link(e)
    e.location = s
    markers.append(e)

# --- convert text + apply modifiers
meshes = [o for o in VEH.objects if o.type in ('MESH', 'FONT')]
bpy.ops.object.select_all(action='DESELECT')
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.convert(target='MESH')
meshes = [o for o in VEH.objects if o.type == 'MESH']
bpy.ops.object.select_all(action='DESELECT')
for o in meshes:
    if o.parent is None:
        o.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for o in meshes:
    o.parent = None if o.parent and o.parent.type == 'MESH' and 'tyre' not in o.name else o.parent
log('converted', len(meshes))

RUNNING = ('RoadWheel', 'Roller', 'Sprocket', 'Idler')


def join(objs, name):
    objs = [o for o in objs if o.name in bpy.data.objects]
    if not objs:
        return None
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob


def unit_of(o):
    n = o.name
    if n.startswith('Stencil_'):
        return 'Front' if ('КВ' in n or 'Б-07' in n) else 'Rear'
    return n.split('_')[0]


groups = {}
for n in [o.name for o in meshes]:
    o = bpy.data.objects.get(n)
    if o is None or 'tyre' in n:
        continue
    u = unit_of(o)
    if any(k in n for k in RUNNING):
        tyres = [c for c in o.children if c.type == 'MESH']
        for t in tyres:
            t.parent = None
        join([o] + tyres, n)
        groups.setdefault(f'{u}_Running', []).append(bpy.data.objects[n])
    elif '_Track_' in n:
        if GAME and not n.endswith('Track_Link'):
            bpy.data.objects.remove(o)       # belts are animated in the game from the link mesh + path
            continue
        groups.setdefault(f'{u}_Running', []).append(o)
    elif n.startswith('Front_Blade') or n.startswith('Front_blade'):
        groups.setdefault('Front_Blade', []).append(o)
    else:
        groups.setdefault(f'{u}_Body', []).append(o)

blade = join(groups.pop('Front_Blade'), 'Front_Blade')
bodies = {k: join(v, k) for k, v in groups.items() if k.endswith('_Body')}
running = {k: [o for o in v if o.name in bpy.data.objects] for k, v in groups.items() if k.endswith('_Running')}
log('joined', list(bodies), {k: len(v) for k, v in running.items()})

# hitch joins the front body (it is the front unit's tow frame); bodies pivot about the articulation joint
bodies['Front_Body'] = join([bodies['Front_Body'], bodies.pop('Hitch_Body')], 'Front_Body')
for name, ob in bodies.items():
    ob.data.transform(Matrix.Translation(-PIVOT))
    ob.location = PIVOT

bpy.context.view_layer.update()

def parent_keep(child, parent):
    mw = child.matrix_world.copy()
    child.parent = parent
    child.matrix_world = mw

def set_origin(o, point):
    o.data.transform(Matrix.Translation(-point))
    o.matrix_world = Matrix.Translation(point) @ o.matrix_world

for k, objs in running.items():
    for o in objs:
        if '_Track_' not in o.name:
            bb = [Vector(c) for c in o.bound_box]
            set_origin(o, sum(bb, Vector()) / 8.0)     # wheel axle centre: spin about local X
bpy.context.view_layer.update()
set_origin(blade, Vector((0.0, 5.6, 0.75)))            # push-arm hinge on the track frames
bpy.context.view_layer.update()
for k, objs in running.items():
    for o in objs:
        parent_keep(o, bodies[k.replace('_Running', '_Body')])
parent_keep(blade, bodies['Front_Body'])
for e in markers:
    parent_keep(e, bodies['Front_Body' if e.name.startswith('Front') else 'Rear_Body'])

# --- stats
tris = 0
for o in VEH.objects:
    if o.type == 'MESH':
        o.data.calc_loop_triangles()
        tris += len(o.data.loop_triangles)
log('triangles', tris)

# --- bake
KEEP = {'Glass_Cab', 'Lamp_Lens', 'Lamp_Lens_Dim', 'Lamp_Amber', 'Lamp_Red', 'Window_Warm'}
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = 8
scene.render.bake.margin = 6
scene.render.bake.use_clear = True

atlases = {
    'Front': [bodies['Front_Body'], blade],
    'Rear': [bodies['Rear_Body']],
    'Running': running['Front_Running'] + running['Rear_Running'],
}


def baked_mats(objs):
    s = set()
    for o in objs:
        for m in o.data.materials:
            if m and m.name not in KEEP:
                s.add(m)
    return s


def unwrap(objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    for o in objs:
        if not o.data.uv_layers:
            o.data.uv_layers.new(name='UVMap')
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=radians(60), island_margin=0.002, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.002, rotate=True)
    bpy.ops.object.mode_set(mode='OBJECT')


def surface_link(m):
    out = next(n for n in m.node_tree.nodes if n.type == 'OUTPUT_MATERIAL')
    return out, out.inputs['Surface'].links[0].from_socket if out.inputs['Surface'].links else None


def bake_pass(objs, mats, img, socket_name, kind):
    """kind: 'EMIT' via emission rewiring of socket_name, or 'NORMAL'."""
    saved = []
    for m in mats:
        nt = m.node_tree
        tex = nt.nodes.get('BAKE_TARGET') or nt.nodes.new('ShaderNodeTexImage')
        tex.name = 'BAKE_TARGET'
        tex.image = img
        nt.nodes.active = tex
        if kind == 'EMIT':
            out, prev = surface_link(m)
            bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
            em = nt.nodes.new('ShaderNodeEmission')
            src = bsdf.inputs[socket_name]
            if src.links:
                nt.links.new(src.links[0].from_socket, em.inputs['Color'])
            else:
                v = src.default_value
                em.inputs['Color'].default_value = (v, v, v, 1) if isinstance(v, float) else tuple(v)
            nt.links.new(em.outputs[0], out.inputs['Surface'])
            saved.append((m, out, prev, em))
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if kind == 'EMIT':
        bpy.ops.object.bake(type='EMIT')
    else:
        bpy.ops.object.bake(type='NORMAL', normal_space='TANGENT')
    for (m, out, prev, em) in saved:
        if prev:
            m.node_tree.links.new(prev, out.inputs['Surface'])
        m.node_tree.nodes.remove(em)


final_mats = {}
for name, objs in atlases.items():
    objs = [o for o in objs if o]
    size = SIZE if GAME else (SIZE * 2 if name == 'Front' else SIZE)
    unwrap(objs)
    log('unwrapped', name)
    mats = baked_mats(objs)
    imgs = {}
    for ch, cs in (('BaseColor', 'sRGB'), ('Roughness', 'Non-Color'), ('Metallic', 'Non-Color'), ('Normal', 'Non-Color')):
        img = bpy.data.images.new(f'KV4_{name}_{ch}', size, size, alpha=False, float_buffer=(ch == 'Normal'))
        img.colorspace_settings.name = cs
        path = os.path.join(OUT, f'KV4_{name}_{ch}.png')
        if os.path.exists(path) and 'rebake' not in sys.argv:
            img = bpy.data.images.load(path)
            img.colorspace_settings.name = cs
            imgs[ch] = img
            log('reused', name, ch)
            continue
        if ch == 'Normal':
            bake_pass(objs, mats, img, None, 'NORMAL')
        else:
            bake_pass(objs, mats, img, {'BaseColor': 'Base Color'}.get(ch, ch), 'EMIT')
        img.filepath_raw = path
        img.file_format = 'PNG'
        img.save()
        imgs[ch] = img
        log('baked', name, ch)
    # final material
    fm = bpy.data.materials.new(f'KV4_{name}')
    fm.use_nodes = True
    nt = fm.node_tree
    b = nt.nodes['Principled BSDF']
    def tex(img):
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = img; return t
    nt.links.new(tex(imgs['BaseColor']).outputs[0], b.inputs['Base Color'])
    nt.links.new(tex(imgs['Roughness']).outputs[0], b.inputs['Roughness'])
    nt.links.new(tex(imgs['Metallic']).outputs[0], b.inputs['Metallic'])
    nm = nt.nodes.new('ShaderNodeNormalMap')
    nt.links.new(tex(imgs['Normal']).outputs[0], nm.inputs['Color'])
    nt.links.new(nm.outputs[0], b.inputs['Normal'])
    final_mats[name] = fm
    # reassign: every baked slot -> the atlas material (collapse duplicate slots)
    for o in objs:
        me = o.data
        old = list(me.materials)
        new_list, remap = [], {}
        for i, m in enumerate(old):
            tgt = fm if (m and m.name not in KEEP) else m
            if tgt not in new_list:
                new_list.append(tgt)
            remap[i] = new_list.index(tgt)
        idx = [remap[p.material_index] for p in me.polygons]
        me.materials.clear()
        for m in new_list:
            me.materials.append(m)
        for p, i in zip(me.polygons, idx):
            p.material_index = i

if GAME:
    import json
    with open(os.path.join(OUT, 'kv4_tracks.json'), 'w') as f:
        json.dump(dict(model_axes='blender: x right, y forward, z up; ground z=0', units=vehicle.TRACKS,
                       pivot=list(PIVOT)), f, indent=1)
    # Same data as GDScript, ready to copy to src/vehicle/kv4_track_paths.gd.
    lines = ['class_name KV4TrackPaths', 'extends RefCounted',
             '## Track belt paths of the KV-4 model, generated by tools/blender/kv4_mammoth/export.py (game mode).',
             '## Per unit: "hull" = belt centre line in the model side plane as [y forward, z up] points',
             '## (counter-clockwise), "links" = number of track links, "x" = belt centre |x|. Metres.',
             '', 'const UNITS: Dictionary = {']
    for name, t in vehicle.TRACKS.items():
        hull = ', '.join('[%.4f, %.4f]' % (p[0], p[1]) for p in t['hull'])
        lines.append('\t"%s": {"links": %d, "x": %.3f, "hull": [%s]},' % (name, t['links'], t['x'], hull))
    lines.append('}')
    with open(os.path.join(OUT, 'kv4_track_paths.gd'), 'w') as f:
        f.write('\n'.join(lines) + '\n')
    log('track paths written')

# simple, exportable versions of the glass and lamp materials
g = bpy.data.materials['Glass_Cab']
g.node_tree.nodes.clear()
out = g.node_tree.nodes.new('ShaderNodeOutputMaterial')
b = g.node_tree.nodes.new('ShaderNodeBsdfPrincipled')
g.node_tree.links.new(b.outputs[0], out.inputs[0])
b.inputs['Base Color'].default_value = (0.55, 0.62, 0.68, 1)
b.inputs['Roughness'].default_value = 0.12
b.inputs['Metallic'].default_value = 0.0
b.inputs['Alpha'].default_value = 0.35
try:
    g.surface_render_method = 'BLENDED'
except Exception:
    g.blend_method = 'BLEND'

bpy.ops.object.select_all(action='DESELECT')
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, 'kv4_mammoth_export.blend'))
glb = os.path.join(OUT, 'kv4_mammoth.glb')
bpy.ops.export_scene.gltf(filepath=glb, export_format='GLB', use_selection=False, export_apply=True,
                          export_yup=True, export_image_format='JPEG', export_jpeg_quality=(85 if GAME else 92),
                          export_extras=True, export_lights=False, export_cameras=False)
log('exported', glb, os.path.getsize(glb) // 1024, 'KB, tris', tris)
