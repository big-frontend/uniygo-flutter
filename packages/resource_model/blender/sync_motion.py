"""Synchronize CardLive animation into the eight Blender showcase files.

Run after build_motion.py using Blender 5 in background mode:
blender -b --factory-startup --python-exit-code 1 -P sync_motion.py
Append -- --out /tmp/previews to save copies instead of updating in place.
Append -- elemental_heroes to refresh only that showcase and its counts.
"""

import argparse
import json
from pathlib import Path
import re
import struct
import sys

import bpy
from mathutils import Quaternion, Vector
import numpy as np

HERE = Path(__file__).resolve().parent
HERO_SCENE = '元素英雄合集 · 全部八位'
GROUPS = {
    'blue_eyes_white_dragon': ['blue_eyes_white_dragon'],
    'dark_magicians': ['dark_magician', 'dark_magician_girl'],
    'red_eyes_black_dragon': ['red_eyes_black_dragon'],
    'egyptian_gods': ['obelisk_the_tormentor', 'slifer_the_sky_dragon',
                      'the_winged_dragon_of_ra'],
    'legendary_exodia_incarnate': ['legendary_exodia_incarnate'],
    'rainbow_dragon': ['rainbow_dragon'],
    'cyber_dragon_serpent': ['cyber_dragon_serpent'],
    'elemental_heroes': ['elemental_hero_' + hero for hero in (
        'neos_blender', 'bladedge', 'wildheart', 'avian', 'burstinatrix',
        'clayman', 'bubbleman', 'sparkman')],
}
MARKER = 'cardLiveMotion'
MODIFIER = 'CardLive Motion'


class Motion:
    """Read only the accessor formats written by build_motion.py."""

    def __init__(self, file):
        self.file_stem = file.stem
        data = file.read_bytes()
        length, = struct.unpack_from('<I', data, 12)
        self.doc = json.loads(data[20:20+length])
        self.buffer = memoryview(data)[28+length:]
        if MARKER not in self.doc['asset'].get('extras', {}):
            raise ValueError(f'Run build_motion.py for {file} first')
        self.nodes = self.doc['nodes']
        self.joints = self.doc['skins'][0]['joints']
        self.names = [self.nodes[j]['name'] for j in self.joints]

    def read(self, index):
        a = self.doc['accessors'][index]
        v = self.doc['bufferViews'][a['bufferView']]
        width = {'VEC3': 3, 'VEC4': 4, 'SCALAR': 1}[a['type']]
        dtype = np.dtype({5121: 'u1', 5126: '<f4'}[a['componentType']])
        return np.ndarray((a['count'], width), dtype, self.buffer,
                          v.get('byteOffset', 0) + a.get('byteOffset', 0),
                          strides=(v.get('byteStride', width*dtype.itemsize), dtype.itemsize))

    def meshes(self, scene, hero):
        root = None
        for node in self.nodes:
            if 'mesh' not in node:
                continue
            matches = [o for o in scene.objects if o.type == 'MESH' and o.parent
                       and (hero or o.parent.name == self.file_stem)
                       and re.sub(r'\.\d+$', '', o.name) == node['name']]
            if len(matches) != 1:
                raise ValueError(f"{scene.name}: cannot identify {node['name']}")
            obj = matches[0]
            if root and root != obj.parent:
                raise ValueError('All meshes must share their showcase transform')
            root = obj.parent
            parts = self.doc['meshes'][node['mesh']]['primitives']

            def read_attr(key):
                return np.vstack([self.read(p['attributes'][key]) for p in parts])

            xyz = read_attr('POSITION')[:, [0, 2, 1]]
            xyz[:, 1] *= -1
            dest = np.empty((len(obj.data.vertices), 3), 'f')
            obj.data.vertices.foreach_get('co', dest.ravel())
            if dest.shape != xyz.shape or not np.allclose(dest, xyz, atol=1e-6, rtol=0):
                raise ValueError(f'Mesh differs from the GLB: {obj.name}')
            yield obj, read_attr('JOINTS_0'), read_attr('WEIGHTS_0')


def remove_previous(scene, stem):
    """Remove only objects and groups created by this script."""
    for rig in list(scene.objects):
        if rig.type != 'ARMATURE' or rig.get(MARKER) != stem:
            continue
        armature = rig.data
        for obj in scene.objects:
            mod = obj.modifiers.get(MODIFIER)
            if not mod or mod.type != 'ARMATURE' or mod.object != rig:
                continue
            obj.modifiers.remove(mod)
            for bone in armature.bones:
                group = obj.vertex_groups.get(bone.name)
                if group:
                    obj.vertex_groups.remove(group)
        bpy.data.objects.remove(rig, do_unlink=True)
        if not armature.users:
            bpy.data.armatures.remove(armature)
    for action in list(bpy.data.actions):
        if action.get(MARKER) == stem and not action.users:
            bpy.data.actions.remove(action)


def make_rig(root, motion):
    name = motion.file_stem
    data = bpy.data.armatures.new(name + ' · Rig')
    rig = bpy.data.objects.new(data.name, data)
    root.users_collection[0].objects.link(rig)
    rig[MARKER] = name
    rig.parent = root
    data.display_type = 'STICK'
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    parent = {child: j for j in motion.joints for child in motion.nodes[j].get('children', [])}
    bones = {}
    for j in motion.joints:
        node = motion.nodes[j]
        bone = bones[j] = data.edit_bones.new(node['name'])
        x, y, z = node['translation']
        bone.head = Vector((x, -z, y))
        if j in parent:
            bone.parent = bones[parent[j]]
            bone.head += bone.parent.head
        bone.tail = bone.head + Vector((0, 0, .1))
    size = max((bone.head.length for bone in bones.values()), default=1) * .08
    for j, bone in bones.items():
        children = motion.nodes[j].get('children', [])
        if len(children) == 1 and (bones[children[0]].head - bone.head).length > .001:
            bone.tail = bones[children[0]].head
        else:
            direction = bone.parent.vector.normalized() if bone.parent else Vector((0, 0, 1))
            bone.tail = bone.head + direction * size
    bpy.ops.object.mode_set(mode='OBJECT')
    return rig


def bind(rig, obj, joints, weights, names):
    if any(n in obj.vertex_groups for n in names):
        raise ValueError(f'Vertex group name conflict on {obj.name}')
    groups = [obj.vertex_groups.new(name=n) for n in names]
    # Batch rigid vertices. Fractional influences retain their full precision.
    for col in range(joints.shape[1]):
        ids = joints[:, col]
        w = weights[:, col]
        for i in np.unique(ids[w == 1]):
            groups[i].add(np.flatnonzero((ids == i) & (w == 1)).tolist(), 1., 'REPLACE')
        for index in np.flatnonzero((w > 0) & (w < 1)):
            groups[ids[index]].add([int(index)], float(w[index]), 'REPLACE')
    # The magicians' outlines share mesh data with the shaded objects.
    # Deform both first, then run the pre-existing contour displacement.
    for target in obj.parent.children:
        if target.data != obj.data:
            continue
        if MODIFIER in target.modifiers:
            raise ValueError(f'Modifier name conflict on {target.name}')
        mod = target.modifiers.new(MODIFIER, 'ARMATURE')
        mod.object = rig
        if len(target.modifiers) > 1:
            target.modifiers.move(len(target.modifiers) - 1, 0)


def animate(rig, motion, fps):
    anim = rig.animation_data_create()
    idle = None
    animated = {c['target']['node'] for a in motion.doc['animations'] for c in a['channels']}
    for clip in motion.doc['animations']:
        action = bpy.data.actions.new(motion.file_stem + ' · ' + clip['name'])
        action[MARKER] = motion.file_stem
        anim.action = action
        for channel in clip['channels']:
            target = channel['target']
            if target['path'] != 'rotation':
                raise ValueError(f'Unsupported animation channel: {target}')
            bone = rig.pose.bones[motion.nodes[target['node']]['name']]
            q = bone.bone.matrix_local.to_quaternion()
            inv = q.inverted()
            sampler = clip['samplers'][channel['sampler']]
            frames = motion.read(sampler['input']).ravel() * fps
            # Change glTF Y-up to Blender Z-up and express rotations relative
            # to the editable bone's rest orientation.
            rotations = np.array([tuple(inv @ Quaternion((w, x, -z, y)) @ q)
                                  for x, y, z, w in motion.read(sampler['output'])])
            for i in range(4):
                path = bone.path_from_id('rotation_quaternion')
                curve = action.fcurve_ensure_for_datablock(rig, path, index=i)
                curve.keyframe_points.add(len(frames))
                points = np.column_stack([frames, rotations[:, i]]).astype('f')
                curve.keyframe_points.foreach_set('co', points.ravel())
                for point in curve.keyframe_points:
                    point.interpolation = 'LINEAR'
                curve.update()
        # An action change in Blender leaves unkeyed bones in their last pose.
        # Explicitly reset the other channels, e.g. legs on Walk -> Raise.
        for node in sorted(animated - {c['target']['node'] for c in clip['channels']}):
            bone = rig.pose.bones[motion.nodes[node]['name']]
            path = bone.path_from_id('rotation_quaternion')
            for i, value in enumerate((1., 0., 0., 0.)):
                curve = action.fcurve_ensure_for_datablock(rig, path, index=i)
                curve.keyframe_points.insert(0., value)
        if clip['name'] == 'Idle':
            idle = action
        else:
            track = anim.nla_tracks.new()
            track.name = clip['name']
            track.strips.new(clip['name'], 0, action)
            track.mute = True
    if idle is None:
        raise ValueError('Missing Idle action')
    anim.action = idle
    anim.action_slot = idle.slots[0]
    return round(idle.frame_range[1])


def sync(group, models, out):
    bpy.ops.wm.open_mainfile(filepath=str(HERE / (group + '.blend')))
    hero = group == 'elemental_heroes'
    scene = bpy.data.scenes[HERO_SCENE] if hero else bpy.context.scene
    bpy.context.window.scene = scene
    layer = bpy.context.view_layer
    original = layer.objects.active
    if original and original.get(MARKER):
        original = None
    fps = scene.render.fps / scene.render.fps_base
    for stem in GROUPS[group]:
        motion = Motion(models / (stem + '.glb'))
        remove_previous(scene, stem)
        meshes = list(motion.meshes(scene, hero))
        rig = make_rig(meshes[0][0].parent, motion)
        for obj, joints, weights in meshes:
            bind(rig, obj, joints, weights, motion.names)
        length = animate(rig, motion, fps)
        rig.hide_set(True)
        print(stem, len(meshes), 'meshes', len(motion.names), 'bones')
    layer.objects.active = original
    scene.frame_start, scene.frame_end = 0, length - 1
    scene.frame_set(0)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(out / (group + '.blend')), compress=True)
    if hero:
        return {s.name: len(s.objects) for s in bpy.data.scenes}
    return len(scene.objects)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('groups', nargs='*', help='Showcase stems (default: all)')
    parser.add_argument('--out', type=Path, default=HERE)
    parser.add_argument('--models', type=Path, default=HERE.parent / 'assets/models')
    args = parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if set(args.groups) - GROUPS.keys():
        parser.error(f'Unknown group. Choose from {list(GROUPS)}')
    manifest = out / '分组说明.json'
    counts = json.loads(manifest.read_text()) if manifest.exists() else {}
    for group in args.groups or GROUPS:
        counts[group] = sync(group, args.models.resolve(), out)
    manifest.write_text(json.dumps(counts, ensure_ascii=False, indent=2) + '\n')
