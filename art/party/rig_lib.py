"""Shared helpers for building low-poly rigged characters with bpy (Blender as a module).
Conventions: character faces -Y in Blender (= +Z in glTF/Godot), Z up, meters.
Rotations in poses are given in armature axes, applied in list order, relative to rest.
"""
import os
import math
import bpy
import bmesh
from mathutils import Vector, Matrix, Quaternion
from math import radians


def reset_scene(fps=24):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = fps
    return bpy.context.scene


def srgb(h):
    h = h.lstrip('#')
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return (*[x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c], 1.0)


def make_mat(name, hexc, rough=0.8, metal=0.0, emit=None, strength=0.0, double=False):
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    b = m.node_tree.nodes.get('Principled BSDF')
    b.inputs['Base Color'].default_value = srgb(hexc)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    if emit:
        b.inputs['Emission Color'].default_value = srgb(emit)
        b.inputs['Emission Strength'].default_value = strength
    m.use_backface_culling = not double
    m.diffuse_color = srgb(hexc)
    return m


def make_armature(name, bones):
    scene = bpy.context.scene
    data = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, data)
    scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = {}
    for n, h, t, p in bones:
        b = data.edit_bones.new(n)
        b.head, b.tail = h, t
        if p:
            b.parent = eb[p]
        eb[n] = b
    bpy.ops.object.mode_set(mode='OBJECT')
    return arm


def humanoid_bones(hip_z, chest_top, head_top, shoulder, elbow, wrist, hand_end, knee_z, ankle_z,
                   leg_x, toe=(-0.13, 0.03), head_y=0.0, cape=None):
    """shoulder/elbow/wrist/hand_end: (x, z) for the left side (+X), mirrored for right."""
    spine_z = hip_z + 0.12
    chest_z = spine_z + (chest_top - spine_z) * 0.45
    B = [
        ('root', (0, 0, 0), (0, 0, 0.2), None),
        ('hips', (0, 0, hip_z), (0, 0, spine_z), 'root'),
        ('spine', (0, 0, spine_z), (0, 0, chest_z), 'hips'),
        ('chest', (0, 0, chest_z), (0, 0, chest_top), 'spine'),
        ('head', (0, head_y, chest_top), (0, head_y, head_top), 'chest'),
    ]
    if cape:
        B.append(('cape',) + cape + ('chest',))
    for s, sx in (('L', 1), ('R', -1)):
        B += [
            (f'upperarm.{s}', (shoulder[0] * sx, 0, shoulder[1]), (elbow[0] * sx, 0, elbow[1]), 'chest'),
            (f'forearm.{s}', (elbow[0] * sx, 0, elbow[1]), (wrist[0] * sx, 0, wrist[1]), f'upperarm.{s}'),
            (f'hand.{s}', (wrist[0] * sx, 0, wrist[1]), (hand_end[0] * sx, 0, hand_end[1]), f'forearm.{s}'),
            (f'thigh.{s}', (leg_x * sx, 0, hip_z), (leg_x * sx, 0, knee_z), 'hips'),
            (f'shin.{s}', (leg_x * sx, 0, knee_z), (leg_x * sx, 0, ankle_z), f'thigh.{s}'),
            (f'foot.{s}', (leg_x * sx, 0, ankle_z), (leg_x * sx, toe[0], toe[1]), f'shin.{s}'),
        ]
    return B


class Builder:
    def __init__(self, groups):
        self.bm = bmesh.new()
        self.dl = self.bm.verts.layers.deform.verify()
        self.gi = {g: i for i, g in enumerate(groups)}
        self.groups = list(groups)
        self.mats = []

    def _finish(self, vs, bone, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        mi = self.mats.index(mat)
        vs = [v for v in vs if v.is_valid]
        if bone is not None:
            for v in vs:
                v[self.dl][self.gi[bone]] = 1.0
        for f in {f for v in vs for f in v.link_faces}:
            f.material_index = mi
        return vs

    def _xf(self, vs, Mx):
        bmesh.ops.transform(self.bm, matrix=Mx, verts=vs)

    def box(self, center, size, bone, mat, taper=(1, 1), shift_top=(0, 0)):
        vs = bmesh.ops.create_cube(self.bm, size=1.0)['verts']
        for v in vs:
            x, y, z = v.co
            if z > 0:
                x, y = x * taper[0] + shift_top[0], y * taper[1] + shift_top[1]
            v.co = Vector((x * size[0], y * size[1], z * size[2]))
        self._xf(vs, Matrix.Translation(center))
        return self._finish(vs, bone, mat)

    def cyl(self, p1, p2, r1, r2, bone, mat, segs=8, sxy=(1, 1)):
        p1, p2 = Vector(p1), Vector(p2)
        d = p2 - p1
        vs = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs,
                                   radius1=r1, radius2=r2, depth=d.length)['verts']
        for v in vs:
            v.co.x *= sxy[0]
            v.co.y *= sxy[1]
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        self._xf(vs, Matrix.Translation((p1 + p2) / 2) @ rot)
        return self._finish(vs, bone, mat)

    def ico(self, center, r, bone, mat, scale=(1, 1, 1), sub=2):
        vs = bmesh.ops.create_icosphere(self.bm, subdivisions=sub, radius=1.0)['verts']
        self._xf(vs, Matrix.Translation(center) @ Matrix.Diagonal((r * scale[0], r * scale[1], r * scale[2], 1)))
        return self._finish(vs, bone, mat)

    def uvs(self, center, r, bone, mat, scale=(1, 1, 1), u=12, v=8, keep=None):
        vs = bmesh.ops.create_uvsphere(self.bm, u_segments=u, v_segments=v, radius=1.0)['verts']
        self._xf(vs, Matrix.Translation(center) @ Matrix.Diagonal((r * scale[0], r * scale[1], r * scale[2], 1)))
        if keep:
            faces = {f for vv in vs for f in vv.link_faces}
            bmesh.ops.delete(self.bm, geom=[f for f in faces if not keep(f.calc_center_median())], context='FACES')
        return self._finish(vs, bone, mat)

    def to_object(self, name, arm=None):
        me = bpy.data.meshes.new(name)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        for p in me.polygons:
            p.use_smooth = False
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        if arm is not None and self.groups:
            for g in self.groups:
                ob.vertex_groups.new(name=g)
            ob.parent = arm
            ob.modifiers.new('Armature', 'ARMATURE').object = arm
        return ob


def attach_to_bone(ob, arm, bone, world=None):
    bpy.context.view_layer.update()
    mw = world if world is not None else ob.matrix_world.copy()
    ob.parent = arm
    ob.parent_type = 'BONE'
    ob.parent_bone = bone
    bpy.context.view_layer.update()
    ob.matrix_world = mw
    return ob


def add_marker(name, arm, bone, pos):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.05
    bpy.context.scene.collection.objects.link(e)
    return attach_to_bone(e, arm, bone, Matrix.Translation(pos))


AX = {'X': Vector((1, 0, 0)), 'Y': Vector((0, 1, 0)), 'Z': Vector((0, 0, 1))}


def merge(*ds):
    out = {}
    for d in ds:
        for k, v in d.items():
            if k == 'loc':
                out.setdefault('loc', {}).update(v)
            else:
                out[k] = v
    return out


class Animator:
    def __init__(self, arm):
        self.arm = arm
        self.PB = arm.pose.bones
        for pb in self.PB:
            pb.rotation_mode = 'QUATERNION'
        arm.animation_data_create()
        self.last_q = {}

    def apply(self, pose):
        for pb in self.PB:
            pb.rotation_quaternion = Quaternion()
            pb.location = Vector()
        for bone, val in pose.items():
            if bone == 'loc':
                for bn, v in val.items():
                    pb = self.PB[bn]
                    pb.location = pb.bone.matrix_local.to_3x3().inverted() @ Vector(v)
                continue
            pb = self.PB[bone]
            q = Quaternion()
            for ax, deg in val:
                q = Quaternion(AX[ax], radians(deg)) @ q
            R = pb.bone.matrix_local.to_quaternion()
            pb.rotation_quaternion = R.inverted() @ q @ R

    def key(self, frame, pose):
        self.apply(pose)
        for pb in self.PB:
            q = pb.rotation_quaternion.copy()
            if pb.name in self.last_q and self.last_q[pb.name].dot(q) < 0:
                q.negate()
                pb.rotation_quaternion = q
            self.last_q[pb.name] = q
            pb.keyframe_insert('rotation_quaternion', frame=frame)
            pb.keyframe_insert('location', frame=frame)

    def action(self, name, frames, poses, loop):
        self.last_q.clear()
        ad = self.arm.animation_data
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        ad.action = act
        if getattr(ad, 'action_slot', None) is None and hasattr(act, 'slots') and len(act.slots):
            ad.action_slot = act.slots[0]
        for f, p in zip(frames, poses):
            self.key(f, p)
        act.frame_range = (frames[0], frames[-1])
        try:
            act.use_frame_range = True
            act.use_cyclic = loop
        except Exception:
            pass
        tr = ad.nla_tracks.new()
        tr.name = name
        tr.strips.new(name, int(frames[0]), act)
        ad.action = None
        return act

    def rest(self):
        for pb in self.PB:
            pb.rotation_quaternion = Quaternion()
            pb.location = Vector()


def save_and_export(out_dir, base, objects):
    os.makedirs(out_dir, exist_ok=True)
    bpy.context.scene.frame_start, bpy.context.scene.frame_end = 0, 48
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, base + '.blend'))
    for ob in bpy.data.objects:
        ob.select_set(ob.name in objects)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, base + '.glb'), export_format='GLB',
                              use_selection=True, export_animation_mode='ACTIONS', export_yup=True)


def run_cycle(f, base, leg_amp=1.0, lean=14, arm_amp=1.0, bob=1.0, extra=None):
    """16-frame run pose at frame f (0,4,8,12,16). base: pose dict merged under."""
    LEG = {0: (-38, 8, 25), 4: (-8, 25, -17), 8: (35, 25, -30), 12: (-20, 95, -35)}
    pr, pl = f % 16, (f + 8) % 16
    sgn = 1 if f % 16 < 8 else -1
    tw = f % 8 == 0
    z = {0: -0.04, 4: 0.01, 8: -0.04, 12: 0.01}[f % 16] * bob
    p = merge(base, {
        'loc': {'hips': (0, 0, z)},
        'spine': [('X', lean)],
        'hips': [('Z', 6 * sgn if tw else 0)],
        'chest': [('Z', -8 * sgn if tw else 0)],
        'head': [('X', -lean * 0.6), ('Z', 5 * sgn if tw else 0)],
    })
    for s, ph, sx in (('R', pr, -1), ('L', pl, 1)):
        t, sh, ft = LEG[ph]
        p[f'thigh.{s}'] = [('Y', -3 * sx), ('X', t * leg_amp)]
        p[f'shin.{s}'] = [('X', sh * leg_amp)]
        p[f'foot.{s}'] = [('X', ft * leg_amp)]
    swing = {0: 1, 4: 0, 8: -1, 12: 0}[f % 16]
    if extra:
        p = merge(p, extra(f, swing, arm_amp))
    return p


def render_portrait(path, head_z, size=256, samples=24):
    """Square front-3/4 portrait of the head and shoulders, transparent background."""
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = samples
    scene.cycles.device = 'CPU'
    scene.render.film_transparent = True
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    cam_data = bpy.data.cameras.new('PortraitCam')
    cam_data.lens = 85
    cam = bpy.data.objects.new('PortraitCam', cam_data)
    scene.collection.objects.link(cam)
    target = Vector((0, 0, head_z - 0.08))
    cam.location = target + Vector((-0.55, -1.75, 0.18))
    direction = target - cam.location
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    scene.camera = cam
    for name, loc, energy in (('Key', (-1.5, -2.0, 2.5), 300), ('Fill', (2.0, -1.5, 1.5), 120), ('Rim', (0.5, 2.0, 2.5), 200)):
        ld = bpy.data.lights.new(name, 'AREA')
        ld.energy = energy
        ld.size = 1.5
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        lo.rotation_euler = (Vector((0, 0, head_z)) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(lo)
    world = bpy.data.worlds.new('W')
    world.use_nodes = True
    world.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.4
    scene.world = world
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
