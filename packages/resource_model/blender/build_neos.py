"""Elemental HERO Neos • Blender 3.6+ • 无外部资源或第三方库。

在 Blender 文本编辑器中打开此文件并运行，或执行 blender --python build_neos.py。
注意：运行时会清空当前场景的物体，请先保存原工程。不会覆盖磁盘上的文件。
姿态为微 A-Pose。保留可编辑的镜像和细分修改器，未绑定骨骼。
"""

import math
from itertools import pairwise
from math import cos, exp, pi, sin, sqrt

import bpy
from mathutils import Vector

HEIGHT = 2.0  # 含头冠，单位为米
COLLECTION = "Elemental_HERO_Neos"
PREFIX = "Neos_"
RENDER_SUBDIV = 2
scene = bpy.context.scene


def reset():
    if bpy.context.object and bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    for obj in list(scene.objects):
        if len(obj.users_scene) == 1:
            bpy.data.objects.remove(obj, do_unlink=True)
        else:
            for col in list(obj.users_collection):
                if col == scene.collection or (
                    col in scene.collection.children_recursive and col.users == 1
                ):
                    col.objects.unlink(obj)
    old = bpy.data.collections.get(COLLECTION)
    if old and old in list(scene.collection.children) and not old.all_objects and not old.children:
        bpy.data.collections.remove(old)
    for blocks in (bpy.data.meshes, bpy.data.cameras, bpy.data.lights, bpy.data.materials, bpy.data.worlds):
        for item in list(blocks):
            if not item.users and item.name.startswith(PREFIX):
                blocks.remove(item)
    col = bpy.data.collections.new(COLLECTION)
    scene.collection.children.link(col)
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    return col


def rgba(hex_code):
    def linear(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return tuple(linear(int(hex_code[i : i + 2], 16) / 255.0) for i in (0, 2, 4)) + (1.0,)


def material(name, color, metal, roughness, glow=0):
    mat = bpy.data.materials.new(PREFIX + name)
    if not mat.node_tree:
        mat.use_nodes = True
    shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    mat.diffuse_color = rgba(color)
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = roughness
    if glow:
        # Blender 4.0 更改了自发光输入端的名称。
        key = "Emission Color" if "Emission Color" in shader.inputs else "Emission"
        shader.inputs[key].default_value = rgba(color)
        shader.inputs["Emission Strength"].default_value = glow
    return mat


def mix(a, b, t):
    return a + (b - a) * t


def profile(points, h):
    """分段 Hermite 插值，每行是高度及该截面的各个形状参数。"""
    if h <= points[0][0]:
        return points[0][1:]
    if h >= points[-1][0]:
        return points[-1][1:]
    i = next(j for j in range(len(points) - 1) if h <= points[j + 1][0])
    a, b = points[i], points[i + 1]
    p, q = points[max(i - 1, 0)], points[min(i + 2, len(points) - 1)]
    span = b[0] - a[0]
    t = (h - a[0]) / span
    values = []
    for k in range(1, len(a)):
        da = span * (b[k] - p[k]) / (b[0] - p[0])
        db = span * (q[k] - a[k]) / (q[0] - a[0])
        values.append(mix(a[k], b[k], t * t * (3 - 2 * t)) + t * (1 - t) * ((1 - t) * da - t * db))
    return values


def steps(n):
    return [i / n for i in range(n + 1)]


# 造型坐标按 (左右, 高度, 向前) 排列。转换到 Blender 后 Z 向上，正面朝 -Y。
def xyz(p):
    return Vector((p[0], -p[2], p[1]))


def surface(name, mat, rows, side=0, wrap=True, caps=True, mirror=False, sub=1, wall=0.0, flip=False):
    """由有序截面或开放曲面构建四边形网格。左右部件的原点各自居中。"""
    n = len(rows[0])
    vertices = [xyz(((side or 1) * x, h, z)) for row in rows for x, h, z in row]
    origin = sum(vertices, Vector((0, 0, 0))) / len(vertices)
    if mirror:
        origin.x = 0
    faces = []
    for j in range(len(rows) - 1):
        for i in range(n if wrap else n - 1):
            a = j * n + i
            b = j * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
    if caps:
        faces += [tuple(reversed(range(n))), tuple(range(len(vertices) - n, len(vertices)))]
    if (side < 0) != flip:
        faces = [tuple(reversed(f)) for f in faces]
    label = PREFIX + name + {1: "_L", -1: "_R", 0: ""}[side]
    data = bpy.data.meshes.new(label)
    data.from_pydata([v - origin for v in vertices], [], faces)
    data.materials.append(mat)
    data.update()
    for f in data.polygons:
        f.use_smooth = True
    obj = bpy.data.objects.new(label, data)
    collection.objects.link(obj)
    obj.location = origin
    if mirror:
        m = obj.modifiers.new("Bilateral symmetry", "MIRROR")
        m.use_axis = (True, False, False)
        m.use_clip = True
        m.use_mirror_merge = True
        m.merge_threshold = 0.00001
    if sub:
        m = obj.modifiers.new("Armour smoothing", "SUBSURF")
        m.levels = sub
        m.render_levels = max(sub, RENDER_SUBDIV)
    if wall:
        m = obj.modifiers.new("Inlay depth", "SOLIDIFY")
        m.thickness = wall
        m.offset = -1
    return obj


def section(x, h, z, width, depth, count=24, power=1):
    def shp(t):
        return math.copysign(abs(t) ** power, t)

    return [
        (x + width * shp(sin(a)), h, z + depth * shp(cos(a)))
        for a in (2 * pi * i / count for i in range(count))
    ]


def shell(name, mat, rings, side=0, power=1, count=24, sub=2):
    # 每行依次为高度、半宽、半深、前移、横移。
    rows = []
    for h, w, d, *offset in rings:
        z, x = (offset + [0, 0])[:2]
        rows.append(section(x, h, z, w, d, count, power))
    return surface(name, mat, rows, side, sub=sub)


def ellipsoid(name, mat, center, radii, side=0, tilt=0):
    rows = []
    for t in steps(12):
        a = (t - 0.5) * 3.03
        row = section(0, radii[1] * sin(a), 0, radii[0] * cos(a), radii[2] * cos(a), 20)
        rows.append(
            [
                (
                    center[0] + x * cos(tilt) - h * sin(tilt),
                    center[1] + x * sin(tilt) + h * cos(tilt),
                    center[2] + z,
                )
                for x, h, z in row
            ]
        )
    return surface(name, mat, rows, side)


def stroke(name, mat, path, side=0, depth=1, sub=2, count=12):
    """以沿曲线平行移动的局部标架生成有体积的变宽线条。"""
    pts = [xyz(p) for p in path]
    up = Vector((0, -1, 0))
    rows = []
    for i, point in enumerate(pts):
        tangent = (pts[min(len(pts) - 1, i + 1)] - pts[max(i - 1, 0)]).normalized()
        if abs(tangent.dot(up)) > 0.98:
            up = Vector((0, 0, 1)) if abs(tangent.z) < 0.95 else Vector((1, 0, 0))
        across = tangent.cross(up).normalized()
        up = across.cross(tangent).normalized()
        row = []
        for j in range(count):
            a = 2 * pi * j / count
            v = point + (across * sin(a) + up * (depth * cos(a))) * path[i][3]
            row.append((v.x, v.z, -v.y))
        rows.append(row)
    return surface(name, mat, rows, side, sub=sub)


def shield(name, mat, outline, side=0, crown=0.035, thickness=0.045, sub=1):
    """凸起的窄倒角甲片。"""
    pts = [Vector(p) for p in outline]
    center = sum(pts, Vector((0, 0, 0))) / len(pts)
    if (pts[1] - pts[0]).cross(center - pts[0]).z < 0:
        pts.reverse()
    rings = [
        [center + (p - center) * scale + Vector((0, 0, d)) for p in pts]
        for scale, d in ((0.92, -thickness), (1, -0.012), (1, 0), (0.83, 0.65 * crown), (0.32, crown))
    ]
    return surface(name, mat, rings, side, sub=sub)


def disk(name, mat, center, profile_rz, count=56):
    x, h, z = center
    return surface(
        name,
        mat,
        [
            [
                (x + r * cos(2 * pi * i / count), h + r * sin(2 * pi * i / count), z + d)
                for i in range(count)
            ]
            for r, d in profile_rz
        ],
    )


def ring(name, mat, center, radius, gauge):
    x, h, z = center
    rows = []
    for t in steps(16):
        r = radius + gauge * cos(2 * pi * t)
        rows.append(
            [
                (x + r * cos(a), h + r * sin(a), z + gauge * sin(2 * pi * t))
                for a in (2 * pi * i / 56 for i in range(56))
            ]
        )
    return surface(name, mat, rows, caps=False)


def torso():
    # 半身的前后轮廓共用一张连续表面。将肌肉隆起写入截面，避免球体间的接缝。
    body = [
        (-0.53, 0.075, 0.112, 0.096),
        (-0.43, 0.344, 0.288, 0.09),
        (-0.19, 0.66, 0.445, 0.038),
        (0.14, 0.756, 0.491, 0),
        (0.477, 0.64, 0.415, 0),
        (0.737, 0.634, 0.423, 0),
        (1.082, 0.743, 0.466, 0),
        (1.44, 0.978, 0.547, 0),
        (1.755, 1.185, 0.605, 0),
        (2.071, 1.262, 0.56, 0),
        (2.256, 1.118, 0.502, 0),
        (2.403, 0.736, 0.399, 0),
        (2.562, 0.391, 0.338, 0),
        (2.772, 0.331, 0.314, 0.033),
        (2.903, 0.345, 0.312, 0.068),
    ]

    def depth(x, h, front=True):
        w, d, c = profile(body, h)
        u = min(1, abs(x) / w)
        arc = sqrt(max(0, 1 - u * u))
        if not front:
            back = 0.147 * exp(-(((h - 1.982) / 0.422) ** 2) - ((u - 0.53) / 0.32) ** 2)
            back += 0.151 * exp(-(((h + 0.103) / 0.359) ** 2) - ((u - 0.51) / 0.38) ** 2)
            back -= 0.046 * exp(-((u / 0.083) ** 2) - ((h - 1.411) / 0.849) ** 2)
            back += 0.08 * exp(-(((u - 0.607) / 0.283) ** 2) - ((h - 1.415) / 0.307) ** 2)
            return c - arc * (d + back)
        x = abs(x)
        pec = ((x - 0.537) / 0.683) ** 4 + ((h - 1.937 - 0.142 * x) / 0.412) ** 4
        relief = 0.257 * exp(-pec) * (1 - 0.64 * exp(-((x / 0.067) ** 2)))
        for j in range(3):
            ah = 0.638 + 0.323 * j
            relief += (0.135 + 0.008 * j) * exp(
                -(((h - ah + 0.081 * x) / 0.169) ** 2)
                - ((x - 0.188 - 0.014 * j) / (0.178 + 0.012 * j)) ** 4
            )
            relief += 0.074 * exp(
                -(((h - 0.839 - j * 0.209 - 0.51 * x) / 0.109) ** 2) - ((u - 0.773) / 0.209) ** 2
            )
        relief += 0.097 * exp(-(((h - 0.034) / 0.456) ** 2) - (x / 0.307) ** 2)
        relief += 0.066 * exp(-(((h - 2.304 + 0.013 * x) / 0.078) ** 2) - ((x - 0.531) / 0.399) ** 2)
        return c + arc * (d + relief)

    rows = []
    for t in steps(94):
        h = mix(body[0][0], body[-1][0], t)
        width = profile(body, h)[0]
        row = []
        for j in range(57):
            x = width * sin(pi * j / 56)
            row.append((x, h, depth(x, h, j <= 28)))
        rows.append(row)
    surface("Torso", pearl, rows, wrap=False, mirror=True, sub=1)

    def marking(name, path, side, color, offset=0.014, front=True):
        rows = []
        for i, (h, x, w) in enumerate(path):
            row = []
            # 在之字形折返点旋转带宽方向，保持表面法线连续。
            dx, dh = 1.0, 0.0
            if name.startswith("Flank"):
                lo, hi = path[max(0, i - 1)], path[min(i + 1, len(path) - 1)]
                v = Vector((hi[0] - lo[0], lo[1] - hi[1])).normalized()
                dx, dh = v
            for a in steps(8):
                px = x + (2 * a - 1) * w * dx
                ph = h + (2 * a - 1) * w * dh
                row.append((px, ph, depth(px, ph, front) + (offset if front else -offset)))
            rows.append(row)
        surface(name, color, rows, side, False, False, sub=1, wall=0.012, flip=not front)

    # 线条在其下方的胸腹曲面上采样；每条折线保留转角附近的支撑环。
    for s in [-1, 1]:
        stripe = [
            (-0.105, 0.673, 0.038),
            (0.037, 0.677, 0.048),
            (0.215, 0.602, 0.059),
            (0.439, 0.533, 0.046),
            (0.518, 0.514, 0.016),
            (0.293, 0.399, 0.037),
            (0.188, 0.351, 0.029),
            (0.343, 0.362, 0.041),
            (0.685, 0.395, 0.043),
            (0.934, 0.397, 0.052),
            (1.154, 0.452, 0.072),
            (1.393, 0.572, 0.085),
            (1.602, 0.704, 0.071),
            (1.692, 0.794, 0.033),
            (1.786, 0.924, 0.003),
        ]
        dense = []
        for a, b in pairwise(stripe):
            for t in steps(6)[:-1]:
                dense.append(tuple(mix(x, y, t) for x, y in zip(a, b)))
        marking("FlankGroove", [(h, x, w + 0.016) for h, x, w in dense], s, wine, 0.012)
        marking("FlankScarlet", dense, s, scarlet, 0.022)
        marking(
            "CollarFlash",
            [
                (1.943, 0.282, 0.003),
                (1.971, 0.342, 0.071),
                (2.023, 0.438, 0.169),
                (2.091, 0.529, 0.215),
                (2.155, 0.657, 0.152),
                (2.232, 0.853, 0.004),
            ],
            s,
            scarlet,
            0.024,
        )
        marking(
            "NeckStripe",
            [
                (2.269, 0.261, 0.002),
                (2.307, 0.275, 0.035),
                (2.366, 0.269, 0.058),
                (2.401, 0.253, 0.055),
                (2.45, 0.234, 0.056),
                (2.486, 0.221, 0.053),
                (2.523, 0.228, 0.052),
                (2.63, 0.228, 0.049),
                (2.835, 0.239, 0.033),
            ],
            s,
            scarlet,
            0.015,
        )
        marking(
            "BackStripe",
            [
                (0.1, 0.476, 0.011),
                (0.61, 0.421, 0.04),
                (0.994, 0.489, 0.048),
                (1.18, 0.544, 0.049),
                (1.38, 0.686, 0.061),
                (1.57, 0.781, 0.067),
                (1.719, 0.838, 0.062),
                (1.865, 0.953, 0.048),
                (2.077, 1.12, 0.004),
            ],
            s,
            scarlet,
            0.017,
            False,
        )
        stroke(
            "ClavicleRidge",
            ice,
            [
                (0.198, 2.313, 0.457, 0.019),
                (0.54, 2.373, 0.423, 0.058),
                (0.835, 2.391, 0.327, 0.056),
                (1.197, 2.252, 0.201, 0.007),
            ],
            s,
            0.61,
        )
        stroke(
            "ScapulaSeam",
            alloy,
            [
                (x, h, depth(x, h, False) - 0.008, w)
                for x, h, w in [
                    (0.054, 2.077, 0.008),
                    (0.168, 1.956, 0.022),
                    (0.348, 1.898, 0.02),
                    (0.582, 1.879, 0.024),
                    (0.973, 1.97, 0.008),
                ]
            ],
            s,
            0.577,
        )
        stroke(
            "ChestSeam",
            alloy,
            [
                (x, h, depth(x, h) + 0.003, w)
                for x, h, w in [
                    (0.09, 1.658, 0.009),
                    (0.269, 1.623, 0.022),
                    (0.567, 1.607, 0.023),
                    (0.858, 1.657, 0.018),
                    (1.085, 1.791, 0.004),
                ]
            ],
            s,
            0.52,
        )
    marking(
        "Sternum",
        [
            (1.103, 0, 0.003),
            (1.314, 0, 0.065),
            (1.498, 0, 0.122),
            (1.629, 0, 0.156),
            (1.727, 0, 0.157),
            (1.793, 0, 0.077),
        ],
        0,
        scarlet,
        0.029,
    )
    center = (0, 1.985, 0.768)
    disk("CoreSocket", navy, center, [(0.23, -0.161), (0.288, -0.062), (0.291, 0.018), (0.264, 0.071)])
    ring("CoreBezel", chrome, (0, 1.985, 0.835), 0.239, 0.039)
    ring("CoreGasket", navy, (0, 1.985, 0.849), 0.208, 0.014)
    disk(
        "EnergyCore",
        core,
        center,
        [(0.211, 0.036), (0.213, 0.082), (0.19, 0.134), (0.128, 0.173), (0.034, 0.192)],
    )
    ring("CoreHalo", azure, (0, 1.985, 0.879), 0.192, 0.008)


def helmet():
    shell(
        "Head",
        pearl,
        [
            (2.586, 0.062, 0.105, 0.309),
            (2.636, 0.194, 0.213, 0.203),
            (2.78, 0.331, 0.365, 0.102),
            (3.006, 0.407, 0.461, 0.052),
            (3.249, 0.418, 0.455, 0.005),
            (3.426, 0.344, 0.402, -0.069),
            (3.564, 0.217, 0.351, -0.152),
            (3.607, 0.089, 0.195, -0.18),
        ],
        power=0.816,
        count=32,
    )
    shell(
        "CrescentFin",
        ice,
        [
            (3.052, 0.087, 0.137, 0.366),
            (3.237, 0.16, 0.318, 0.217),
            (3.439, 0.192, 0.393, 0.053),
            (3.634, 0.171, 0.391, -0.111),
            (3.876, 0.136, 0.312, -0.306),
            (4.122, 0.102, 0.235, -0.602),
            (4.334, 0.061, 0.164, -0.991),
            (4.462, 0.028, 0.089, -1.374),
            (4.518, 0.003, 0.007, -1.681),
        ],
        power=0.785,
        count=28,
    )
    stroke(
        "FinEdge",
        pearl,
        [
            (0, 3.289, 0.503, 0.045),
            (0, 3.589, 0.321, 0.053),
            (0, 3.893, 0.011, 0.046),
            (0, 4.239, -0.541, 0.031),
            (0, 4.466, -1.29, 0.017),
            (0, 4.517, -1.68, 0.003),
        ],
        depth=0.78,
    )
    for s in [-1, 1]:
        stroke(
            "FinChannel",
            alloy,
            [
                (0.142, 3.35, 0.242, 0.009),
                (0.19, 3.53, 0.04, 0.026),
                (0.156, 3.799, -0.201, 0.022),
                (0.102, 4.12, -0.595, 0.017),
                (0.046, 4.391, -1.194, 0.011),
                (0.006, 4.515, -1.665, 0.001),
            ],
            s,
            0.83,
        )
        shield(
            "EyeSocket",
            navy,
            [
                (0.028, 2.952, 0.554),
                (0.102, 3.05, 0.543),
                (0.268, 3.135, 0.458),
                (0.398, 3.262, 0.271),
                (0.344, 3.024, 0.409),
                (0.217, 2.908, 0.495),
                (0.068, 2.878, 0.521),
            ],
            s,
            0.025,
            0.068,
        )
        shield(
            "Eye",
            light,
            [
                (0.067, 2.955, 0.583),
                (0.132, 3.006, 0.562),
                (0.268, 3.095, 0.487),
                (0.345, 3.169, 0.398),
                (0.316, 3.058, 0.466),
                (0.218, 2.966, 0.549),
                (0.112, 2.928, 0.569),
            ],
            s,
            0.013,
            0.029,
            0,
        )
        stroke(
            "Brow",
            ice,
            [
                (0.033, 2.989, 0.579, 0.014),
                (0.136, 3.066, 0.552, 0.035),
                (0.262, 3.16, 0.474, 0.047),
                (0.386, 3.31, 0.259, 0.025),
                (0.351, 3.425, 0.054, 0.003),
            ],
            s,
            0.76,
        )
        shield(
            "Cheek",
            ice,
            [
                (0.003, 2.927, 0.541),
                (0.148, 2.86, 0.496),
                (0.338, 2.95, 0.383),
                (0.277, 2.743, 0.361),
                (0.152, 2.611, 0.391),
                (0.002, 2.574, 0.438),
            ],
            s,
            0.036,
            0.084,
            2,
        )
        stroke(
            "TempleScarlet",
            scarlet,
            [
                (0.238, 2.619, 0.275, 0.027),
                (0.288, 2.763, 0.357, 0.038),
                (0.392, 2.983, 0.276, 0.055),
                (0.423, 3.161, 0.086, 0.064),
                (0.376, 3.36, -0.127, 0.052),
                (0.269, 3.553, -0.216, 0.007),
            ],
            s,
            0.77,
        )
        ellipsoid("EarRim", chrome, (0.399, 3.05, 0.002), (0.064, 0.163, 0.154), s)
        ellipsoid("Ear", sapphire, (0.432, 3.05, 0.002), (0.065, 0.126, 0.127), s)
        ellipsoid("EarCenter", azure, (0.489, 3.05, 0.006), (0.012, 0.051, 0.05), s)
    shell(
        "ForeheadSetting",
        chrome,
        [
            (3.041, 0.022, 0.023, 0.547),
            (3.078, 0.099, 0.047, 0.538),
            (3.161, 0.12, 0.059, 0.512),
            (3.251, 0.088, 0.055, 0.493),
            (3.373, 0.022, 0.027, 0.434),
            (3.421, 0.003, 0.005, 0.412),
        ],
        power=0.84,
    )
    shell(
        "ForeheadGem",
        sapphire,
        [
            (3.067, 0.021, 0.021, 0.57),
            (3.1, 0.078, 0.039, 0.569),
            (3.171, 0.094, 0.057, 0.549),
            (3.239, 0.066, 0.046, 0.531),
            (3.336, 0.018, 0.025, 0.47),
            (3.376, 0.004, 0.009, 0.446),
        ],
        power=0.85,
    )


def shoulder(s):
    # 各条截面沿外侧上挑，护肩上下缘沿同一条弧线闭合。
    for label, mat, levels in [
        (
            "ShoulderUndersuit",
            navy,
            [(-0.19, 0.47, 0.504), (-0.129, 0.626, 0.645), (0.05, 0.637, 0.665), (0.247, 0.525, 0.525)],
        ),
        (
            "ShoulderTrim",
            scarlet,
            [(-0.079, 0.641, 0.676), (-0.061, 0.679, 0.705), (0.008, 0.684, 0.708), (0.038, 0.64, 0.681)],
        ),
        (
            "Pauldron",
            ice,
            [
                (-0.007, 0.679, 0.71),
                (0.029, 0.699, 0.716),
                (0.054, 0.697, 0.71),
                (0.138, 0.679, 0.689),
                (0.301, 0.567, 0.536),
                (0.417, 0.394, 0.369),
                (0.46, 0.173, 0.166),
                (0.468, 0.043, 0.046),
            ],
        ),
    ]:
        rows = []
        for h, w, d in levels:
            row = []
            for i in range(64):
                a = i * 2 * pi / 64
                k = max(0, sin(a)) ** 8
                lift = (0.495 if label == "Pauldron" else 0.461) * k * min(1, w / 0.635)
                tip = k**5 * exp(-(((h - 0.035) / 0.118) ** 2)) * min(1, w / 0.69)
                row.append(
                    (
                        1.311 + w * sin(a) + 0.127 * k * w + 0.146 * tip,
                        2.019 + h + lift + 0.058 * sin(a) + 0.239 * tip,
                        d * cos(a),
                    )
                )
            rows.append(row)
        surface(label, mat, rows, s, sub=2)


def gauntlet(s, wrist):
    """手背朝外，拇指压在弯曲的食指与中指上。"""
    x, h, z = wrist

    def pt(u, v, w):
        return (x + w + 0.152 * v, h - v, z + u + 0.084 * v)

    rows = []
    for v, ru, rw in [
        (-0.091, 0.173, 0.143),
        (0.046, 0.243, 0.184),
        (0.201, 0.33, 0.216),
        (0.393, 0.354, 0.186),
        (0.465, 0.303, 0.154),
    ]:
        rows.append([pt(ru * sin(i * pi / 8), v, rw * cos(i * pi / 8)) for i in range(16)])
    surface("Glove", carbon, rows, s, sub=2)
    for j in range(4):
        u = 0.252 - 0.168 * j
        v = 0.458 - 0.03 * abs(j - 1.18)
        finger = [
            (u, 0.232, 0.132, 0.072),
            (u, v - 0.075, 0.151, 0.099),
            (u, v + 0.05, 0.113, 0.103),
            (u, v + 0.104, -0.016, 0.102),
            (u, v + 0.086, -0.149, 0.096),
            (u, 0.349, -0.212, 0.092),
            (u, 0.262, -0.167, 0.067),
        ]
        stroke(f"Finger{j + 1}", carbon, [(*pt(a, b, c), r) for a, b, c, r in finger], s, 1.01)
        stroke(
            f"Knuckle{j + 1}",
            graphite,
            [
                (*pt(u * 0.69, 0.086, 0.166), 0.012),
                (*pt(u, 0.21, 0.228), 0.024),
                (*pt(u, v - 0.01, 0.243), 0.013),
            ],
            s,
            0.71,
        )
    thumb = [
        (0.158, 0.069, -0.066, 0.103),
        (0.315, 0.161, -0.102, 0.156),
        (0.338, 0.278, -0.218, 0.13),
        (0.221, 0.335, -0.292, 0.114),
        (0.08, 0.331, -0.286, 0.069),
    ]
    stroke("Thumb", carbon, [(*pt(a, b, c), r) for a, b, c, r in thumb], s)


def arm(s):
    shoulder(s)
    # 向两侧轻微展开的手臂。肩、肘、腕三处保留独立的活动空间。
    shell(
        "UpperArm",
        pearl,
        [
            (0.724, 0.23, 0.244, 0.008, 1.912),
            (0.841, 0.315, 0.317, 0.004, 1.855),
            (1.098, 0.412, 0.405, 0.003, 1.737),
            (1.415, 0.455, 0.421, 0, 1.579),
            (1.785, 0.478, 0.45, 0, 1.399),
            (2.066, 0.417, 0.403, 0, 1.278),
            (2.241, 0.232, 0.247, 0, 1.219),
        ],
        s,
    )
    ellipsoid("Biceps", ice, (1.639, 1.403, 0.277), (0.311, 0.625, 0.264), s, 0.461)
    ellipsoid("Triceps", pearl, (1.709, 1.438, -0.244), (0.336, 0.704, 0.273), s, 0.44)
    ellipsoid("Deltoid", pearl, (1.448, 1.838, 0), (0.539, 0.501, 0.525), s)
    ellipsoid("Elbow", graphite, (1.891, 0.819, 0), (0.356, 0.36, 0.359), s)
    shell(
        "ElbowCollar",
        alloy,
        [
            (0.764, 0.348, 0.343, 0, 1.89),
            (0.826, 0.378, 0.374, 0, 1.882),
            (0.939, 0.382, 0.38, 0, 1.821),
            (0.957, 0.36, 0.357, 0, 1.808),
        ],
        s,
    )
    shell(
        "Forearm",
        pearl,
        [
            (-0.536, 0.209, 0.205, 0.218, 2.287),
            (-0.457, 0.304, 0.285, 0.205, 2.277),
            (-0.341, 0.262, 0.267, 0.192, 2.263),
            (-0.061, 0.315, 0.332, 0.157, 2.204),
            (0.231, 0.413, 0.417, 0.122, 2.129),
            (0.529, 0.46, 0.451, 0.083, 2.051),
            (0.748, 0.431, 0.437, 0.057, 1.955),
            (0.839, 0.328, 0.336, 0.036, 1.917),
        ],
        s,
        0.848,
        28,
    )
    ellipsoid("ForearmPlate", ice, (1.979, 0.298, 0.388), (0.251, 0.55, 0.201), s, 0.27)
    stroke(
        "ForearmSeam",
        alloy,
        [
            (2.238, -0.356, 0.453, 0.006),
            (2.344, -0.036, 0.467, 0.023),
            (2.351, 0.283, 0.478, 0.028),
            (2.217, 0.601, 0.495, 0.021),
            (2.052, 0.804, 0.416, 0.004),
        ],
        s,
        0.58,
    )
    shell(
        "ElbowBlade",
        ice,
        [
            (-0.317, 0.043, 0.102, 0.103, 2.477),
            (-0.031, 0.149, 0.202, 0.074, 2.464),
            (0.413, 0.243, 0.329, -0.047, 2.431),
            (0.776, 0.218, 0.326, -0.146, 2.496),
            (1.129, 0.148, 0.247, -0.314, 2.598),
            (1.426, 0.097, 0.171, -0.501, 2.609),
            (1.686, 0.057, 0.098, -0.697, 2.553),
            (1.916, 0.006, 0.016, -0.924, 2.464),
        ],
        s,
        0.703,
        20,
    )
    stroke(
        "BladeSpine",
        pearl,
        [
            (2.494, -0.26, 0.19, 0.009),
            (2.53, 0.216, 0.27, 0.038),
            (2.593, 0.724, 0.166, 0.057),
            (2.681, 1.094, -0.092, 0.043),
            (2.656, 1.541, -0.463, 0.021),
            (2.461, 1.915, -0.913, 0.002),
        ],
        s,
        0.763,
    )
    shell(
        "WristSeal",
        alloy,
        [
            (-0.564, 0.238, 0.233, 0.211, 2.296),
            (-0.509, 0.292, 0.285, 0.21, 2.289),
            (-0.452, 0.279, 0.265, 0.203, 2.276),
        ],
        s,
    )
    shell(
        "WristGuard",
        ice,
        [
            (-0.508, 0.312, 0.313, 0.215, 2.29),
            (-0.476, 0.335, 0.33, 0.209, 2.281),
            (-0.421, 0.314, 0.312, 0.204, 2.275),
            (-0.366, 0.265, 0.27, 0.196, 2.261),
        ],
        s,
    )
    gauntlet(s, (2.301, -0.528, 0.219))


def leg(s):
    # 半径、前后厚度、向前偏移和腿轴线。膝盖略向前，脚尖微外展。
    thigh = [
        (-2.148, 0.265, 0.264, 0.052, 0.765),
        (-1.957, 0.329, 0.326, 0.04, 0.742),
        (-1.631, 0.391, 0.387, 0.018, 0.699),
        (-1.165, 0.473, 0.482, -0.021, 0.628),
        (-0.687, 0.518, 0.512, -0.038, 0.543),
        (-0.308, 0.492, 0.458, -0.043, 0.443),
        (-0.012, 0.389, 0.371, -0.046, 0.368),
        (0.192, 0.195, 0.181, 0, 0.371),
    ]
    shin = [
        (-4.161, 0.204, 0.265, -0.128, 0.964),
        (-3.882, 0.252, 0.264, -0.128, 0.943),
        (-3.593, 0.256, 0.262, -0.11, 0.921),
        (-3.174, 0.342, 0.356, -0.126, 0.881),
        (-2.819, 0.418, 0.436, -0.1, 0.849),
        (-2.504, 0.397, 0.367, -0.02, 0.812),
        (-2.202, 0.28, 0.291, 0.042, 0.768),
        (-2.08, 0.219, 0.208, 0.051, 0.756),
    ]

    def point(desc, h, a):
        w, d, c, x = profile(desc, h)
        sa, ca = sin(a), cos(a)
        if desc is thigh:
            quad = 0.109 * exp(-(((h + 1.061) / 0.704) ** 2) - ((sa + 0.153) / 0.543) ** 2)
            teardrop = 0.129 * exp(-(((h + 1.643) / 0.388) ** 2) - ((sa + 0.639) / 0.295) ** 2)
            d += quad + teardrop if ca > 0 else 0.079 * exp(-(((h + 1.037) / 0.648) ** 2))
        elif ca > 0:
            d += 0.072 * exp(-(((h + 3.008) / 0.764) ** 2) - (sa / 0.4) ** 2)
        else:
            d += 0.095 * exp(-(((h + 2.731) / 0.475) ** 2))
        return (x + w * sa, h, c + d * ca)

    for name, desc in (("Thigh", thigh), ("Greave", shin)):
        rows = [
            [point(desc, mix(desc[0][0], desc[-1][0], t), 2 * pi * j / 48) for j in range(48)]
            for t in steps(46)
        ]
        surface(name, pearl, rows, s, sub=1)
        for suffix, mat, padding, lift in (("Groove", wine, 0.027, 0.01), ("Scarlet", scarlet, 0, 0.02)):
            rows = []
            for t in steps(38):
                if desc is thigh:
                    h = mix(-2.045, 0.071, t)
                    a = 1.012 - 0.196 * sin(t * pi) - 0.134 * t**8
                else:
                    h = mix(-3.89, -2.206, t)
                    a = 0.663 + 0.471 * t
                width = 0.052 + 0.139 * sin(pi * t) + padding + (0.091 * t**10 if desc is thigh else 0)
                row = []
                for f in steps(6):
                    angle = a + width * (2 * f - 1)
                    x, y, z = point(desc, h, angle)
                    row.append((x + lift * sin(angle), y, z + lift * cos(angle)))
                rows.append(row)
            surface(name + suffix, mat, rows, s, False, False, sub=1, wall=0.012)
    ellipsoid("KneeJoint", alloy, (0.766, -2.119, 0.052), (0.331, 0.326, 0.329), s)
    shield(
        "Knee",
        ice,
        [
            (0.751, -1.678, 0.352),
            (1.056, -1.93, 0.231),
            (1.082, -2.231, 0.258),
            (0.811, -2.568, 0.372),
            (0.501, -2.247, 0.308),
            (0.454, -1.996, 0.286),
        ],
        s,
        0.169,
        0.143,
        2,
    )
    stroke(
        "TibiaPlate",
        ice,
        [
            (0.921, -3.992, 0.131, 0.069),
            (0.911, -3.678, 0.181, 0.13),
            (0.876, -3.097, 0.334, 0.191),
            (0.842, -2.726, 0.419, 0.223),
            (0.814, -2.413, 0.409, 0.127),
            (0.79, -2.273, 0.366, 0.039),
        ],
        s,
        0.383,
    )
    shell(
        "Boot",
        ice,
        [
            (-4.471, 0.298, 0.561, 0.233, 1.032),
            (-4.42, 0.344, 0.634, 0.237, 1.034),
            (-4.296, 0.352, 0.679, 0.251, 1.039),
            (-4.184, 0.331, 0.571, 0.187, 1.023),
            (-4.034, 0.298, 0.402, 0.045, 0.986),
            (-3.937, 0.27, 0.311, -0.066, 0.965),
            (-3.76, 0.246, 0.26, -0.109, 0.943),
        ],
        s,
        0.755,
    )
    shell(
        "Sole",
        navy,
        [
            (-4.532, 0.284, 0.566, 0.226, 1.033),
            (-4.521, 0.321, 0.64, 0.229, 1.034),
            (-4.469, 0.339, 0.651, 0.229, 1.033),
            (-4.404, 0.329, 0.641, 0.235, 1.031),
        ],
        s,
        0.686,
    )
    stroke(
        "Instep",
        pearl,
        [
            (1.032, -4.324, 0.895, 0.072),
            (1.017, -4.177, 0.792, 0.211),
            (0.993, -4.064, 0.463, 0.243),
            (0.969, -3.909, 0.156, 0.193),
            (0.947, -3.772, 0.139, 0.072),
        ],
        s,
        0.308,
    )


def fit_height():
    # 使用求值后的表面，而非控制笼。原点停留在对应部位，脚底置于 Z=0。
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    bounds = []
    for obj in collection.objects:
        evaluated = obj.evaluated_get(depsgraph)
        bounds.extend((evaluated.matrix_world @ Vector(v)).z for v in evaluated.bound_box)
    base = min(bounds)
    scale = HEIGHT / (max(bounds) - base)
    for obj in collection.objects:
        obj.location.z -= base
        obj.location *= scale
        for v in obj.data.vertices:
            v.co *= scale
        obj.data.update()
        for mod in obj.modifiers:
            if mod.type == "SOLIDIFY":
                mod.thickness *= scale
    bpy.context.view_layer.update()


def studio():
    world = bpy.data.worlds.new(PREFIX + "World")
    scene.world = world
    if not world.node_tree:
        world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.018, 0.032, 0.068, 1)
    bg.inputs[1].default_value = 0.65

    def aim(name, data, loc, target):
        ob = bpy.data.objects.new(PREFIX + name, data)
        collection.objects.link(ob)
        ob.location = loc
        ob.rotation_euler = (Vector(target) - ob.location).to_track_quat("-Z", "Y").to_euler()
        return ob

    for name, loc, color, power, size in [
        ("Key", (-1.51, -1.92, 3.18), (1, 0.935, 0.846), 125, 1.5),
        ("Fill", (1.73, -1.39, 1.23), (0.61, 0.787, 1), 67, 1.29),
        ("Rim", (0.49, 1.14, 2.82), (0.596, 0.806, 1), 183, 1.07),
    ]:
        data = bpy.data.lights.new(PREFIX + name, "AREA")
        data.shape = "DISK"
        data.size = size
        data.energy = power
        data.color = color
        aim(name, data, loc, (0, 0, 1.063))
    camera = bpy.data.cameras.new(PREFIX + "Camera")
    camera.type = "ORTHO"
    camera.ortho_scale = 2.245
    scene.camera = aim("Camera", camera, (-2.491, -5.38, 1.456), (0, 0, 0.995))
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 960
    scene.render.resolution_y = 1200
    scene.render.resolution_percentage = 100
    scene.render.pixel_aspect_x = scene.render.pixel_aspect_y = 1
    scene.render.film_transparent = False
    scene.render.image_settings.file_format = "PNG"
    scene.frame_set(1)
    if bpy.context.screen:
        for area in bpy.context.screen.areas:
            if area.type == "VIEW_3D":
                view = area.spaces.active
                view.shading.type = "SOLID"
                view.shading.color_type = "MATERIAL"
                view.overlay.show_overlays = False
                view.region_3d.view_distance = 3.4
                view.region_3d.view_location = (0, 0, 1)
                view.region_3d.view_rotation = scene.camera.rotation_euler.to_quaternion()
                view.region_3d.view_perspective = "ORTHO"


if __name__ == "__main__":
    collection = reset()
    pearl = material("Silver", "C6D5E3", 0.30, 0.25)
    ice = material("PearlWhite", "EFF6FF", 0.30, 0.25)
    alloy = material("Recess", "778BA0", 0.42, 0.34)
    chrome = material("Platinum", "D1E3F6", 0.84, 0.19)
    scarlet = material("Scarlet", "CA123A", 0.20, 0.30)
    wine = material("StripeShadow", "770B29", 0.20, 0.30)
    carbon = material("Carbon", "222222", 0, 0.70)
    graphite = material("Graphite", "373F4F", 0.22, 0.46)
    navy = material("Midnight", "142342", 0.34, 0.27)
    sapphire = material("Sapphire", "12378B", 0.34, 0.135)
    azure = material("Azure", "339BE9", 0.31, 0.16, 0.22)
    core = material("Reactor", "103DAD", 0.28, 0.145, 0.59)
    light = material("Eyes", "FFDB43", 0.08, 0.18, 1.22)
    torso()
    helmet()
    for side in (1, -1):
        arm(side)
        leg(side)
    fit_height()
    studio()
    print(f"{collection.name} | {len(collection.objects)} objects | {HEIGHT:.3f} m")
