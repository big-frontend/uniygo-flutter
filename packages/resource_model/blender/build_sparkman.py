"""Rebuild the articulated HERO from parametric meshes.

Run python3 build_sparkman.py with NumPy, SciPy and Pillow installed. To update the showcase,
run Blender in background on elemental_heroes.blend with --python build_sparkman.py.
The Blender branch replaces only the sparkman mesh, atlas, rig and palm lights.
"""

import json
from math import cos, pi, sin
from pathlib import Path
import struct
import sys
from collections import defaultdict
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
NAME = "elemental_hero_sparkman"
MODELS = HERE.parent / "assets/models"


def sync_showcase():
    import bpy
    import sync_motion as sync

    path = HERE / "elemental_heroes.blend"
    if Path(bpy.data.filepath).resolve() != path:
        raise RuntimeError("Run with elemental_heroes.blend open")
    scene = bpy.data.scenes[sync.HERO_SCENE]
    bpy.context.window.scene = scene
    obj = scene.objects["sparkman"]
    layer = bpy.context.view_layer
    motion = sync.Motion(MODELS / (NAME + ".glb"))
    old = obj.data
    mat = old.materials[0]
    tex = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE")
    mesh = bpy.data.meshes.new("Sparkman")
    parts = motion.doc["meshes"][0]["primitives"]
    xyz = []
    uv = []
    faces = []
    for p in parts:

        def read(k, fmt, width):
            a = motion.doc["accessors"][k]
            v = motion.doc["bufferViews"][a["bufferView"]]
            return np.frombuffer(
                motion.buffer, fmt, count=a["count"] * width, offset=v["byteOffset"]
            ).reshape(-1, width)

        faces.extend((read(p["indices"], "<u2", 1).astype(int).reshape(-1, 3) + len(xyz)).tolist())
        xyz.extend(motion.read(p["attributes"]["POSITION"])[:, [0, 2, 1]] * [1, -1, 1])
        uv.extend(read(p["attributes"]["TEXCOORD_0"], "<f4", 2))
    mesh.from_pydata(xyz, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    attr = mesh.uv_layers.new()
    ids = np.empty(len(mesh.loops), "i")
    mesh.loops.foreach_get("vertex_index", ids)
    coords = np.asarray(uv, dtype="f")[ids]
    coords[:, 1] = 1 - coords[:, 1]
    attr.data.foreach_set("uv", coords.ravel())
    import tempfile

    view = motion.doc["bufferViews"][motion.doc["images"][0]["bufferView"]]
    start = view["byteOffset"]
    with tempfile.TemporaryDirectory() as directory:
        png = Path(directory) / "Sparkman.png"
        png.write_bytes(motion.buffer[start : start + view["byteLength"]])
        image = bpy.data.images.load(str(png))
        image.pack()
        image.filepath_raw = "//Sparkman.png"
    old_image = tex.image
    tex.image = image
    if old_image and not old_image.users:
        bpy.data.images.remove(old_image)
    sync.remove_previous(scene, NAME)
    obj.data = mesh
    if not old.users:
        bpy.data.meshes.remove(old)
    _, joints, weights = next(motion.meshes(scene, True))
    rig = sync.make_rig(obj.parent, motion)
    sync.bind(rig, obj, joints, weights, motion.names)
    sync.animate(rig, motion, scene.render.fps / scene.render.fps_base)
    for node in motion.nodes:
        if node["name"].startswith("SparkLight."):
            x, y, z = node["translation"]
            scene.objects[node["name"]].location = (x, -z, y)
    rig.hide_set(True)
    layer.objects.active = obj
    scene.frame_set(0)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=True)


def generate():
    from PIL import Image
    from io import BytesIO
    import build_motion
    from motion.sparkman import SIDES, JOINTS, SCALE, OFFSET

    V = lambda *v: np.array(v, float)
    A = lambda x: np.array(x, float)

    def unit(v):
        return v / np.linalg.norm(v)

    X, Y, Z = np.eye(3)

    def rot(axis, t):
        a, b, c = unit(axis)
        K = A([[0, -c, b], [c, 0, -a], [-b, a, 0]])
        return np.eye(3) + K * sin(t) + K @ K * (1 - cos(t))

    def basis(axis, up=Z):
        y = unit(A(axis))
        if abs(up @ y) > 0.98:
            up = Y
        x = unit(np.cross(y, up))
        return np.array([x, y, np.cross(x, y)]).T

    # Each ramp holds an ink, shadow, light and glint swatch, in sRGB.
    palette = {
        "Midnight": ("090b1b", "101327", "191d38", "353954"),
        "Indigo": ("0d1024", "191d3e", "272d58", "474e86"),
        "Cobalt": ("121632", "2a315d", "3c4985", "677ac7"),
        "Glass": ("122049", "2c4787", "476dc1", "9fc4ff"),
        "Champagne": ("392e21", "786747", "beaa78", "f2dda7"),
        "Gold": ("482f1e", "84622f", "d4aa57", "ffdf86"),
        "Bevel": ("1b1621", "352c26", "63533d", "a99261"),
        "Ivory": ("756342", "c3ad77", "e2d4a3", "fff3c2"),
        "Amber": ("713009", "c86b0f", "ffab20", "fff2ac"),
    }
    D, B, C, I, P, G, R, W, O = palette
    parts = defaultdict(list)
    M = np.eye(3)
    T = V(0, 0, 0)

    def add(m, v, f):
        v = A(v) @ M.T + T
        f = np.array(f, int)
        if np.linalg.det(M) < 0:
            f = f[:, ::-1]
        n = np.zeros_like(v)
        a, b, c = v[f].transpose(1, 0, 2)
        fn = np.cross(b - a, c - a)
        fn /= np.maximum(1e-12, np.linalg.norm(fn, axis=1)[:, None])
        for j in f.T:
            np.add.at(n, j, fn)
        n /= np.maximum(1e-12, np.linalg.norm(n, axis=1)[:, None])
        assert np.min(np.linalg.norm(n, axis=1)) > 0.98, m
        parts[owner].append((v, n, f, m))

    def loft(m, rings, caps=True):
        k = len(rings[0])
        f = []
        for j in range(len(rings) - 1):
            for i in range(k):
                a = j * k + i
                b = j * k + (i + 1) % k
                f.extend([[a, a + k, b], [b, a + k, b + k]])
        add(m, np.vstack(rings), np.array(f)[:, ::-1])
        if caps:
            for j in [0, -1]:
                add(m, rings[j][:: -1 if j == 0 else 1], [[0, i, i + 1] for i in range(1, k - 1)])

    def ring(y, x, z, k=24, ofs=(0, 0, 0)):
        return A([V(x * sin(a), y, z * cos(a)) + ofs for a in np.arange(k) * 2 * pi / k])

    # ring travels from front to right; forward tangent +X, Y cross X points -Z
    def profile(m, p, q, rows, k=20, up=Z):
        p = A(p)
        d = A(q) - p
        L = basis(d, up)
        rings = []
        for t, x, *r in rows:
            z = r[0] if r else x
            move = (r + [0, 0, 0])[1:3]
            rings.append(ring(0, x, z, k, (move[0], 0, move[1])) @ L.T + p + t * d)
        loft(m, rings)

    def tube(m, a, b, r, s=None, k=12):
        profile(m, a, b, [(0, r), (1, r if s is None else s)], k)

    def orb(m, c, xyz, mat=np.eye(3), k=20, h=12):
        xyz = np.broadcast_to(xyz, (3,))
        rings = [
            ring(sin(t), cos(t), cos(t), k) * xyz @ mat.T + c
            for t in np.linspace(-pi / 2 + 0.035, pi / 2 - 0.035, h + 1)
        ]
        loft(m, rings)

    def muscle(m, a, b, r, z=None):
        a = A(a)
        b = A(b)
        orb(m, (a + b) / 2, (r, np.linalg.norm(b - a) / 2, z or r), basis(b - a))

    def line(m, pts, r, k=8):
        for i, (a, b) in enumerate(zip(pts, pts[1:])):
            tube(m, a, b, r[i] if type(r) == list else r, r[i + 1] if type(r) == list else r, k)

    def panel(m, pts, bulge, depth=0.055, trim=None):
        pts = A(pts)
        c = pts.mean(0)
        n = unit(A(bulge))
        if np.cross(pts[1] - pts[0], c - pts[0]) @ n < 0:
            pts = pts[::-1]
        # order CCW viewed from outside
        for i, a in enumerate(pts):
            b = pts[(i + 1) % len(pts)]
            add(m, [a, b, c + bulge], [[0, 1, 2]])
            add(trim or m, [a, a - depth * n, b - depth * n, b], [[0, 1, 2], [0, 2, 3]])
            add(m, [a - depth * n, c - depth * n, b - depth * n], [[0, 1, 2]])

    def badge(c, n, r, gem=O):
        c = A(c)
        n = unit(A(n))
        for a, b, u, v, m in [
            (-0.34, 0.06, 1, 1, D),
            (0.06, 0.21, 1, 0.93, G),
            (0.21, 0.27, 0.93, 0.82, W),
            (0.27, 0.3, 0.82, 0.68, R),
        ]:
            tube(m, c + n * a * r, c + n * b * r, u * r, v * r, 24)
        orb(gem, c + n * 0.27 * r, (0.68 * r, 0.35 * r, 0.68 * r), basis(n), 20, 8)

    def blade(m, a, b, w, deep, up=Z):
        profile(
            m,
            a,
            b,
            [(0, w * 0.68, deep * 0.72), (0.2, w, deep), (0.82, w * 0.24, deep * 0.3), (1, 0.003, 0.003)],
            4,
            up,
        )

    def point(joint):
        return A(JOINTS[joint][1])

    # Layered, downward-pointing breastplate over a dark bodysuit.
    owner = "Spine"
    loft(
        B,
        [
            ring(y, x, z, 32)
            for y, x, z in [
                (0.04, 0.53, 0.4),
                (0.42, 0.56, 0.37),
                (0.89, 0.67, 0.44),
                (1.35, 0.86, 0.52),
                (1.78, 1.04, 0.55),
                (2.03, 0.89, 0.47),
                (2.22, 0.39, 0.3),
            ]
        ],
    )
    profile(D, (0, 1.93, 0), (0, 2.67, 0.135), [(0, 0.36), (0.64, 0.30), (1, 0.265)])
    for i, (y, w, z) in enumerate(
        [(0.53, 0.61, 0.445), (0.89, 0.72, 0.52), (1.23, 0.89, 0.58), (1.57, 1.03, 0.64)]
    ):
        for s in (-1, 1):
            M = np.diag([s, 1.0, 1.0])
            badge((w * 0.96, y + 0.08, z * 0.38), (0.82, 0, 0.57), 0.132 if i < 3 else 0.156)
            pts = A(
                [
                    (0, y - 0.42, z + 0.05),
                    (0.59 * w, y - 0.12, z * 0.85),
                    (0.93 * w, y + 0.17, z * 0.47),
                    (w, y + 0.49, z * 0.20),
                    (0.65 * w, y + 0.32, z * 0.79),
                    (0, y + 0.11, z + 0.05),
                ]
            )
            panel(R, pts + [0, -0.058, -0.02], (0.012, 0.012, 0.032), 0.075, D)
            panel(P, pts, (0.025, 0.008, 0.064), 0.065, R)
            line(W, pts[:3] + [0, 0.01, 0.016], [0.025, 0.021, 0.008])
    M = np.eye(3)
    for s in (-1, 1):
        M = np.diag([s, 1.0, 1.0])
        panel(
            P,
            [
                (0.02, 1.83, 0.61),
                (0.4, 2.17, 0.35),
                (0.82, 2.14, 0.31),
                (1.02, 1.92, 0.33),
                (0.54, 1.94, 0.55),
            ],
            (0.025, 0.015, 0.042),
            0.10,
            R,
        )
        panel(
            D, [(0, 1.92, 0.64), (0.34, 2.09, 0.47), (0.29, 2.32, 0.22), (0, 2.2, 0.39)], (0.011, 0.012, 0.04)
        )
        # Twin tall capacitor rails behind the shoulders.
        tube(R, (0.34, 0.48, -0.24), (1.25, 0.78, -0.57), 0.074)
        panel(
            B,
            [(1.17, 0.68, -0.65), (1.44, 0.83, -0.65), (1.53, 3.51, -0.64), (1.23, 4.14, -0.56)],
            (0.06, 0.03, 0.11),
            0.12,
            D,
        )
        panel(
            C,
            [(1.24, 2.41, -0.54), (1.48, 2.63, -0.55), (1.51, 3.49, -0.54), (1.24, 4.03, -0.5)],
            (0.02, 0.02, 0.049),
            0.08,
            D,
        )
        line(P, [(0.34, 0.51, -0.24), (1.20, 0.75, -0.54), (1.25, 4.1, -0.47)], [0.034, 0.036, 0.014])
        for y in (3.13, 3.31):
            panel(
                G,
                [
                    (1.25, y, -0.461),
                    (1.52, y + 0.27, -0.501),
                    (1.52, y + 0.385, -0.501),
                    (1.25, y + 0.121, -0.461),
                ],
                (0, 0, 0.016),
                0.055,
                R,
            )
        tube(G, (1.28, 0.84, -0.63), (1.28, 0.90, -0.63), 0.16)
        # Blended shoulder domes interrupt the rails.
        orb(B, (1.064, 1.82, 0), (0.431, 0.462, 0.415))
        panel(
            P,
            [
                (0.79, 2.12, 0.235),
                (1.10, 2.22, 0.34),
                (1.48, 2.006, 0.17),
                (1.62, 1.72, 0.09),
                (1.43, 1.636, 0.29),
                (1.076, 1.751, 0.41),
                (0.91, 1.88, 0.4),
            ],
            (0.068, 0.074, 0.044),
            0.18,
            R,
        )
        badge((1.194, 1.987, 0.377), (0.46, 0.43, 0.8), 0.252)
        line(W, [(0.904, 1.89, 0.414), (1.08, 1.78, 0.435), (1.41, 1.67, 0.312), (1.57, 1.76, 0.155)], 0.022)
        # Upper back.
        panel(
            P,
            [(0.05, 1.29, -0.56), (0.05, 2.09, -0.49), (0.78, 2.11, -0.31), (0.94, 1.55, -0.34)],
            (0, 0, -0.08),
            0.06,
            R,
        )
        line(R, [(0.21, 1.34, -0.601), (0.536, 1.69, -0.614), (0.725, 2.084, -0.44)], 0.03)
    M = np.eye(3)
    owner = "Pelvis"
    orb(B, (0, -0.10, 0), (0.63, 0.46, 0.43))
    for s in (-1, 1):
        M = np.diag([s, 1.0, 1.0])
        panel(
            P,
            [(0, -0.08, 0.47), (0.53, 0.13, 0.31), (0.62, 0.27, 0.14), (0.56, 0.38, 0.20), (0, 0.096, 0.454)],
            (0.018, 0.01, 0.035),
            0.105,
            R,
        )
    M = np.eye(3)
    # The helmet has a single reflective face shield, no exposed eyes.
    owner = "Head"
    T = V(0, 2.831, 0.151)
    loft(
        D,
        [
            ring(y, x, z, 32, (0, 0, o))
            for y, x, z, o in [
                (-0.512, 0.082, 0.124, 0.195),
                (-0.402, 0.248, 0.32, 0.108),
                (-0.135, 0.407, 0.439, 0.003),
                (0.15, 0.416, 0.473, -0.013),
                (0.382, 0.338, 0.399, -0.055),
                (0.56, 0.166, 0.245, -0.1),
                (0.626, 0.046, 0.092, -0.117),
            ]
        ],
    )
    for s in (-1, 1):
        M = np.diag([s, 1.0, 1.0])
        panel(
            G,
            [(0.31, -0.24, 0.36), (0.422, -0.01, 0.23), (0.418, 0.139, 0.199), (0.301, -0.165, 0.365)],
            (0.023, 0.007, 0.01),
            0.055,
            R,
        )
        badge((0.405, -0.058, 0.039), X, 0.127)
        blade(G, (0.357, 0.141, -0.04), (0.656, 1.017, -0.18), 0.083, 0.113)
        blade(W, (0.394, 0.167, 0.018), (0.655, 1.01, -0.177), 0.047, 0.077)
        line(R, [(0.365, 0.25, 0.025), (0.552, 0.65, -0.061), (0.649, 0.984, -0.169)], [0.014, 0.01, 0.004])
    M = np.eye(3)

    # Continuous visor with a pronounced ridge and a bright top edge.
    def glass(u, v):
        a = abs(u)
        width = np.interp(v, [0, 0.31, 0.55, 0.75, 1], [0.39, 0.448, 0.424, 0.282, 0.012])
        height = (1 - v) * (-0.474 + 0.39 * a) + v * (0.69 - 0.05 * a)
        depth = np.interp(v, [0, 0.21, 0.45, 0.70, 1], [0.497, 0.571, 0.582, 0.51, 0.07])
        return V(u * width, height, depth - 0.214 * a**1.4 * (1 - v**4))

    screen = []
    for v in np.linspace(0, 1, 13):
        screen.extend(glass(u, v) for u in np.linspace(-1, 1, 15))
    quads = [(i, i + 1, i + 16, i + 15) for i in range(15 * 12) if i % 15 != 14]
    add(I, screen, [(a, b, c) for a, b, c, d in quads] + [(a, c, d) for a, b, c, d in quads])
    for sign in (-1, 1):
        line(B, [glass(sign, v) for v in np.linspace(0, 1, 13)], 0.021)
        line(G, [glass(sign * u, 0) for u in np.linspace(0.08, 1, 11)], 0.013)
    line(I, [glass(0, v) + V(0, 0, 0.002) for v in np.linspace(0.04, 0.99, 11)], 0.012)
    T = V(0, 0, 0)
    palms = []
    for side, s in SIDES:
        owner = "Hip." + side
        a = point(owner)
        b = point("Knee." + side)
        c = point("Ankle." + side)
        axis = unit(b - a)
        mat = basis(axis)
        profile(B, a, b, [(0, 0.291), (0.18, 0.376), (0.36, 0.393), (0.71, 0.323), (0.94, 0.229), (1, 0.226)])
        muscle(C, a + 0.129 * axis + mat[:, 2] * 0.135, b + mat[:, 2] * 0.133, 0.262, 0.277)
        muscle(B, a + 0.176 * axis - mat[:, 2] * 0.138, b - 0.096 * axis - mat[:, 2] * 0.151, 0.278, 0.207)
        T = a
        M = np.diag([s, 1.0, 1.0])
        line(
            P,
            [
                (0.074, 0.201, 0.35),
                (0.217, -0.444, 0.355),
                (0.285, -0.79, 0.326),
                (0.364, -1.338, 0.173),
                (0.12, -1.612, 0.34),
                (0.02, -1.69, 0.349),
            ],
            [0.035, 0.039, 0.039, 0.044, 0.036, 0.026],
        )
        panel(
            B,
            [
                (0.09, 0.174, 0.351),
                (0.252, -0.441, 0.342),
                (0.35, -1.312, 0.171),
                (0.435, -0.706, 0.102),
                (0.373, -0.156, 0.066),
            ],
            (0.027, 0.006, 0.032),
        )
        M = np.eye(3)
        T = V(0, 0, 0)
        orb(D, b, 0.263)
        owner = "Knee." + side
        M = basis(b - c)
        T = c
        L = np.linalg.norm(b - c)
        profile(
            B,
            (0, 0, 0),
            (0, L, 0),
            [(0, 0.176), (0.23, 0.239), (0.56, 0.302), (0.73, 0.331), (0.93, 0.265), (1, 0.221)],
        )
        muscle(C, (0, 0.245, -0.114), (0, L - 0.156, -0.144), 0.204, 0.193)
        for t, r in [(0.03, 0.209), (0.136, 0.209)]:
            tube(P, (0, t * L, 0), (0, t * L + 0.046, 0), r, r + 0.008, 24)
        for sign in (-1, 1):
            M = basis(b - c) @ np.diag([sign, 1.0, 1.0])
            line(
                G,
                [(0.032, 0.06, 0.199), (0.162, 0.402, 0.16), (0.249, 1.071, 0.154), (0.209, L - 0.06, 0.153)],
                0.027,
            )
            panel(
                P,
                [
                    (0, L - 0.45, 0.331),
                    (0.218, L - 0.21, 0.263),
                    (0.29, L + 0.08, 0.172),
                    (0, L + 0.427, 0.196),
                ],
                (0.032, 0, 0.093),
                0.092,
                R,
            )
            blade(P, (0.202, L - 0.21, 0.03), (0.314, L + 0.156, -0.539), 0.093, 0.13)
        M = basis(b - c)
        badge((0, L - 0.052, 0.379), Z, 0.154, O)
        owner = "Ankle." + side
        M = rot(Y, s * 0.087)
        profile(
            B,
            (0, -0.125, -0.21),
            (0, -0.18, 0.747),
            [
                (0, 0.151, 0.139),
                (0.141, 0.218, 0.214),
                (0.37, 0.241, 0.221),
                (0.654, 0.241, 0.172),
                (0.855, 0.169, 0.123),
                (1, 0.067, 0.071),
            ],
        )
        profile(
            D,
            (0, -0.312, -0.21),
            (0, -0.316, 0.749),
            [(0, 0.123, 0.046), (0.25, 0.233, 0.056), (0.735, 0.243, 0.052), (1, 0.069, 0.037)],
        )
        line(
            P,
            [
                (-0.206, -0.155, 0.251),
                (-0.139, -0.111, 0.536),
                (0, -0.123, 0.736),
                (0.139, -0.111, 0.536),
                (0.206, -0.155, 0.251),
            ],
            0.034,
        )
        M = np.eye(3)
        T = V(0, 0, 0)
        owner = "Shoulder." + side
        a = point(owner)
        b = point("Elbow." + side)
        grip = V(1.56 * s, -1.01, 0.19)
        c = grip + V(0, 0.291, -0.042)
        profile(B, a, b, [(0, 0.31), (0.32, 0.325), (0.64, 0.274), (1, 0.187)])
        muscle(C, a + 0.102 * Z, b + 0.118 * Z, 0.222, 0.197)
        muscle(B, a - 0.145 * Z, b - 0.092 * Z, 0.221, 0.206)
        orb(D, b, 0.221)
        owner = "Elbow." + side
        M = basis(b - c)
        T = c
        L = np.linalg.norm(b - c)
        profile(B, (0, 0, 0), (0, L, 0), [(0, 0.189), (0.35, 0.245), (0.64, 0.305), (0.88, 0.246), (1, 0.19)])
        muscle(C, (0, 0.177, 0.11), (0, L - 0.084, 0.089), 0.21, 0.209)
        profile(P, (0, 0, 0), (0, L, 0), [(0.028, 0.243), (0.08, 0.264), (0.245, 0.279), (0.30, 0.268)])
        M = M @ np.diag([s, 1, 1])
        panel(
            P,
            [
                (0.034, 0.061, 0.244),
                (0.229, 0.061, 0.117),
                (0.377, 0.651, -0.294),
                (0.131, 0.41, 0.143),
                (-0.046, 0.328, 0.291),
            ],
            (0.045, 0.029, 0.062),
            0.075,
            R,
        )
        blade(P, (0.183, 0.235, -0.099), (0.316, 0.754, -0.377), 0.115, 0.141)
        line(P, [(0.177, 0.31, 0.183), (0.275, 0.56, 0.153), (0.265, 0.886, 0.032)], [0.036, 0.025, 0.006])
        M = np.eye(3)
        T = V(0, 0, 0)
        tube(D, c, grip + V(0, 0.117, -0.088), 0.178, 0.142)
        if side == "R":
            owner = "GunGrip"
        # The fingers close around a separate, 0.07-unit cylindrical grip.
        T = grip
        M = rot(X, pi / 2) @ np.diag([s, 1.0, 1.0])
        orb(B, (0.169, 0, -0.071), (0.124, 0.274, 0.197))
        orb(C, (0.204, 0.036, -0.089), (0.112, 0.233, 0.134))
        orb(B, (0.045, 0, -0.19), (0.175, 0.204, 0.069))
        for j in range(4):
            y = 0.178 - j * 0.122
            path = [
                V(0.204, y, 0.018),
                V(0.152, y, 0.147),
                V(0.018, y, 0.184),
                V(-0.117, y, 0.128),
                V(-0.14, y, 0.018),
            ]
            if not j:
                path[2:] = [
                    V(0.018, y + 0.028, 0.212),
                    V(-0.111, y + 0.03, 0.152),
                    V(-0.13, y + 0.015, 0.028),
                ]
            for k, (u, v) in enumerate(zip(path, path[1:])):
                orb(B, u, 0.070, k=10, h=6)
                tube(C if k < 3 else B, u, v, 0.067, 0.062, 12)
            orb(B, path[-1], 0.063, k=10, h=6)
            orb(P, path[1] + V(0.035, 0.021, 0.035), 0.037, k=10, h=6)
        line(
            C,
            [(-0.024, 0.151, -0.184), (-0.188, 0.154, -0.114), (-0.199, 0.053, 0.01)],
            [0.108, 0.092, 0.081],
        )
        orb(B, (-0.19, 0.15, -0.112), 0.10, k=12, h=8)
        orb(C, (-0.199, 0.053, 0.01), 0.081, k=12, h=8)
        palms.append((T + M @ V(0.26, 0, 0.07) + OFFSET) * SCALE)
        M = np.eye(3)
        T = V(0, 0, 0)
    # Shared ramp atlas. Each rigid primitive has its joint name on the
    # material so the motion compiler can reproduce weights after a rebuild.
    data = bytearray()
    views = []
    accessors = []
    prims = []
    materials = []

    def view(blob, target=None):
        data.extend(bytes(-len(data) % 4))
        v = dict(buffer=0, byteOffset=len(data), byteLength=len(blob))
        if target:
            v["target"] = target
        views.append(v)
        data.extend(blob)
        return len(views) - 1

    def acc(arr, kind, bounds=False):
        indices = kind == "SCALAR"
        arr = np.array(arr, "<u2" if indices else "<f4")
        a = dict(
            bufferView=view(arr.tobytes(), 34963 if indices else 34962),
            type=kind,
            componentType=5123 if indices else 5126,
            count=len(arr),
        )
        if bounds:
            a.update(min=arr.min(0).tolist(), max=arr.max(0).tolist())
        accessors.append(a)
        return len(accessors) - 1

    atlas = np.zeros((256, 256, 3), np.uint8)
    for i, colors in enumerate(palette.values()):
        rgb = [[int(c[j : j + 2], 16) for j in (0, 2, 4)] for c in colors]
        for j, ch in enumerate(zip(*rgb)):
            atlas[:, i * 16 : i * 16 + 16, j] = np.interp(
                np.arange(256),
                [0, 52, 97, 113, 157, 217, 232, 255],
                [ch[0], ch[0], ch[1], ch[1], ch[2], ch[2], ch[3], ch[3]],
            )[:, None]
    png = BytesIO()
    Image.fromarray(atlas).save(png, format="PNG")
    image_view = view(png.getvalue())
    for owner, items in parts.items():
        materials.append(
            dict(
                name=owner,
                pbrMetallicRoughness=dict(
                    baseColorTexture=dict(index=0), metallicFactor=0, roughnessFactor=1
                ),
                extensions=dict(KHR_materials_unlit={}),
            )
        )
        pos = []
        normal = []
        uv = []
        faces = []
        offset = 0
        for v, n, f, m in items:
            pos.append((v + OFFSET) * SCALE)
            normal.append(n)
            faces.append(f + offset)
            light = n @ unit(V(-0.45, 0.665, 0.615))
            light += 0.24 * (n @ unit(V(-0.29, 0.33, 0.89))).clip(0, 1) ** 22
            u = np.full(len(v), (list(palette).index(m) + 0.5) / 16)
            uv.append(np.stack([u, (0.543 + 0.43 * light).clip(0.003, 0.997)], axis=1))
            offset += len(v)
        assert offset < 65536
        attrs = dict(
            POSITION=acc(np.vstack(pos), "VEC3", True),
            NORMAL=acc(np.vstack(normal), "VEC3"),
            TEXCOORD_0=acc(np.vstack(uv), "VEC2"),
        )
        prims.append(
            dict(
                attributes=attrs, indices=acc(np.vstack(faces).ravel(), "SCALAR"), material=len(materials) - 1
            )
        )
    nodes = [dict(name="sparkman", mesh=0)]
    lights = []
    for side, position in zip(["R", "L"], palms):
        nodes.append(
            dict(
                name="SparkLight." + side,
                translation=position.tolist(),
                extensions=dict(KHR_lights_punctual=dict(light=len(lights))),
            )
        )
        lights.append(dict(name="Knuckles " + side, type="point", color=[0.4, 0.965, 1.0], intensity=0.0095))
    doc = dict(
        asset=dict(version="2.0", generator="CardLive / build_sparkman.py"),
        scene=0,
        scenes=[dict(nodes=[0, 1, 2])],
        nodes=nodes,
        meshes=[dict(name="Sparkman", primitives=prims)],
        materials=materials,
        textures=[dict(source=0, sampler=0)],
        samplers=[dict(magFilter=9729, minFilter=9729, wrapS=33071, wrapT=33071)],
        images=[dict(mimeType="image/png", bufferView=image_view)],
        extensionsUsed=["KHR_materials_unlit", "KHR_lights_punctual"],
        extensions=dict(KHR_lights_punctual=dict(lights=lights)),
        buffers=[dict(byteLength=len(data))],
        bufferViews=views,
        accessors=accessors,
    )
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    data.extend(bytes(-len(data) % 4))
    packed = struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(data), len(header), b"JSON")
    import tempfile

    # Write an intermediate source in isolation, only publish the complete skin.
    with tempfile.TemporaryDirectory() as directory:
        file = Path(directory) / (NAME + ".glb")
        file.write_bytes(packed + header + struct.pack("<I4s", len(data), b"BIN\0") + data)
        previous = build_motion.MODELS
        try:
            build_motion.MODELS = Path(directory)
            build_motion.generate(NAME, MODELS)
        finally:
            build_motion.MODELS = previous


if __name__ == "__main__":
    if "bpy" in sys.modules:
        sync_showcase()
    else:
        generate()
