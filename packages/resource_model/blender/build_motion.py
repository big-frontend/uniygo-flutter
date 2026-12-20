"""Add articulated motion to CardLive GLBs. Python 3 + NumPy + SciPy.

Run python3 build_motion.py [--out DIR] [model_stem ...]. Only previously
generated rigs can be replaced. Original geometry and materials stay intact.
"""
import argparse
import importlib
import json
from pathlib import Path
import re
import struct

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial.transform import Rotation

PACKAGE = Path(__file__).resolve().parents[1]
MODELS = PACKAGE / 'assets/models'
NAMES = re.findall(r"'models/([^']+)\.glb'", (PACKAGE / 'lib/resource_model.dart').read_text())
DRAGONS = {
    'blue_eyes_white_dragon': 'winged', 'red_eyes_black_dragon': 'winged',
    'slifer_the_sky_dragon': 'divine', 'rainbow_dragon': 'divine',
    'the_winged_dragon_of_ra': 'divine', 'cyber_dragon_serpent': 'cyber',
}


def read(doc, data, idx):
    a = doc['accessors'][idx]
    view = doc['bufferViews'][a['bufferView']]
    size = {'SCALAR': 1, 'VEC3': 3}[a['type']]
    dtype = np.dtype({5121: 'u1', 5123: '<u2', 5125: '<u4', 5126: '<f4'}[a['componentType']])
    return np.ndarray((a['count'], size), dtype, data,
                      view.get('byteOffset', 0) + a.get('byteOffset', 0),
                      (view.get('byteStride', size * dtype.itemsize), dtype.itemsize)).copy()


class Rig:
    def __init__(self, doc, data, primitives):
        vertices, materials, parts = [], [], []
        offset = 0
        for p in primitives:
            xyz = read(doc, data, p['attributes']['POSITION'])
            tris = read(doc, data, p['indices']).reshape(-1, 3)
            graph = coo_matrix((np.ones(tris.size, dtype='u1'),
                                (tris.ravel(), np.roll(tris, 1, axis=1).ravel())),
                               shape=(len(xyz), len(xyz)))
            count, ids = connected_components(graph, directed=False)
            parts.append(ids + offset)
            offset += count
            materials.append(np.full(len(xyz), doc['materials'][p['material']]['name'], object))
            vertices.append(xyz)
        self.xyz = np.concatenate(vertices)
        self.parts = np.concatenate(parts)
        self.material = np.concatenate(materials)
        self.parents, self.pivots, self.weights = {}, {}, {}
        self.bone('Root', None, (0, 0, 0))

    def bone(self, name, parent, pivot):
        assert name not in self.parents and (parent is None or parent in self.parents)
        self.parents[name] = parent
        self.pivots[name] = np.array(pivot, float)
        self.weights[name] = np.zeros(len(self.xyz), np.float32)

    def weight(self, name, w):
        self.weights[name] += w

    def skin(self):
        w = np.stack(list(self.weights.values()), axis=1)
        assert np.isfinite(w).all() and w.min() >= -1e-6 and 2 <= w.shape[1] <= 255
        w[:, 0] += (1 - w.sum(axis=1)).clip(0)
        if w.shape[1] < 4:
            w = np.pad(w, ((0, 0), (0, 4 - w.shape[1])))
        ids = np.argsort(-w, axis=1, kind='stable')[:, :4]
        weights = np.take_along_axis(w, ids, axis=1).clip(0)
        ids[weights == 0] = 0
        return ids.astype('u1'), weights / weights.sum(axis=1, keepdims=True)


def generate(name, out):
    impl = 'sparkman' if name == 'elemental_hero_sparkman' else DRAGONS.get(name, 'cast')
    module = importlib.import_module('motion.' + impl)
    source = (MODELS / (name + '.glb')).read_bytes()
    length, = struct.unpack_from('<I', source, 12)
    doc = json.loads(source[20:20 + length])
    extras = doc['asset'].setdefault('extras', {})
    scene = doc['scenes'][doc.get('scene', 0)]
    primitives = [p for mesh in doc['meshes'] for p in mesh['primitives']]
    marker = 'cardLiveMotion'
    if marker in extras:
        saved = extras[marker]
        for key in ('nodes', 'bufferViews', 'accessors'):
            del doc[key][saved[key]:]
        scene['nodes'].remove(saved['nodes'])
        del doc['skins'], doc['animations']
        for p in primitives:
            for attr in ('WEIGHTS_0', 'JOINTS_0'):
                del p['attributes'][attr]
        doc['buffers'][0]['byteLength'] = saved['bytes']
    assert not doc.get('skins') and not doc.get('animations')
    data = bytearray(source[28 + length:][:doc['buffers'][0]['byteLength']])
    extras[marker] = {key: len(doc[key]) for key in ('nodes', 'bufferViews', 'accessors')}
    extras[marker]['bytes'] = len(data)
    rig = Rig(doc, data, primitives)
    module.rig(rig, name)
    joints, weights = rig.skin()

    def append(arr, kind, vertex=False):
        arr = arr.astype('u1' if arr.dtype == np.uint8 else '<f4')
        data.extend(bytes(-len(data) % 4))
        view = dict(buffer=0, byteOffset=len(data), byteLength=arr.nbytes)
        if vertex:
            view['target'] = 34962
        acc = dict(bufferView=len(doc['bufferViews']), count=len(arr),
                   type=kind, componentType=5121 if arr.dtype == np.uint8 else 5126)
        if kind == 'SCALAR':
            acc.update(min=[float(arr.min())], max=[float(arr.max())])
        doc['bufferViews'].append(view)
        doc['accessors'].append(acc)
        data.extend(arr.tobytes())
        return len(doc['accessors']) - 1

    start = 0
    for p in primitives:
        attrs = p['attributes']
        end = start + doc['accessors'][attrs['POSITION']]['count']
        attrs['JOINTS_0'] = append(joints[start:end], 'VEC4', True)
        attrs['WEIGHTS_0'] = append(weights[start:end], 'VEC4', True)
        start = end
    nodes = doc['nodes']
    for node in nodes:
        if 'mesh' in node:
            assert not {'rotation', 'translation', 'scale', 'matrix'}.intersection(node)
            node['skin'] = 0
    bone_ids = {}
    scene['nodes'].append(len(nodes))
    for bone, parent in rig.parents.items():
        pivot = rig.pivots[bone]
        if parent:
            nodes[bone_ids[parent]].setdefault('children', []).append(len(nodes))
            pivot = pivot - rig.pivots[parent]
        bone_ids[bone] = len(nodes)
        nodes.append(dict(name=bone, translation=pivot.tolist()))
    bind = np.tile(np.eye(4).ravel(), (len(bone_ids), 1))
    bind[:, 12:15] = -np.array(list(rig.pivots.values()))
    doc['skins'] = [dict(name=name, skeleton=bone_ids['Root'], joints=list(bone_ids.values()),
                         inverseBindMatrices=append(bind, 'MAT4'))]
    doc['animations'] = []
    clips = [('Idle', 4), ('Summon', 1.6), ('Roar', 2.4), ('Attack', 1.6)]
    if name == 'dark_magician_girl':
        clips.append(('Flight', module.FLIGHT_SECONDS))
    elif name == 'elemental_hero_sparkman':
        clips.extend([('Walk', 1.), ('Raise', 3.)])
    elif name == 'blue_eyes_white_dragon':
        clips.append(('Breach', 8.))
    elif name == 'slifer_the_sky_dragon':
        clips.append(('Breach', 11.))
    for clip, duration in clips:
        if clip == 'Roar' and name not in DRAGONS:
            continue
        times = np.linspace(0, duration, round(duration * 20) + 1)
        poses = [module.pose(name, clip, t / duration) for t in times]
        assert all(p.keys() <= bone_ids.keys() for p in poses)
        clock = append(times, 'SCALAR')
        samplers, channels = [], []
        for bone, index in bone_ids.items():
            angles = np.array([p.get(bone, (0, 0, 0)) for p in poses])
            if np.allclose(angles, 0):
                continue
            assert np.isfinite(angles).all() and np.allclose(angles[[0, -1]], 0, atol=1e-6), (clip, bone)
            rotations = Rotation.from_euler('xyz', angles).as_quat()
            channels.append(dict(sampler=len(samplers), target=dict(node=index, path='rotation')))
            samplers.append(dict(input=clock, output=append(rotations, 'VEC4'), interpolation='LINEAR'))
        assert channels
        doc['animations'].append(dict(name=clip, channels=channels, samplers=samplers))

    doc['buffers'][0]['byteLength'] = len(data)
    header = json.dumps(doc, separators=(',', ':'), allow_nan=False).encode()
    header += b' ' * (-len(header) % 4)
    packed = struct.pack('<4sIII4s', b'glTF', 2, 28 + len(header) + len(data), len(header), b'JSON')
    dest = out / (name + '.glb')
    tmp = dest.with_suffix('.glb.tmp')
    tmp.write_bytes(packed + header + struct.pack('<I4s', len(data), b'BIN\0') + data)
    tmp.replace(dest)
    print(name, len(joints), 'vertices,', len(bone_ids), 'bones,', len(doc['animations']), 'actions')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('models', nargs='*')
    parser.add_argument('--out', type=Path, default=MODELS)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    for stem in args.models or NAMES:
        if stem not in NAMES:
            parser.error('Unknown model ' + stem)
        generate(stem, args.out)
