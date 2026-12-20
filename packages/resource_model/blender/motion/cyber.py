"""Cyber Dragon. Follow the coil centreline and hinge the mandible in head space."""
from math import pi, sin, tau

import numpy as np
from scipy.interpolate import CubicSpline
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation

PATH = np.array([
    (-.43,4.12,.86), (.14,4.46,.56), (.83,4.33,.23), (1.24,3.73,-.08),
    (1.14,2.91,-.23), (.49,2.35,-.19), (-.45,1.9,-.02), (-1.257,1.482,-.07),
    (-1.61,.92,-.38), (-1.35,.56,-1.09), (-.423,.46,-1.5), (.67,.45,-1.37),
    (1.68,.433,-.794), (1.93,.38,.18), (1.47,.33,1.029), (.63,.27,1.46),
    (-.43,.226,1.506), (-1.379,.166,1.34), (-2.265,.148,.796), (-2.78,.51,.102),
])
HEAD = Rotation.from_euler('YX', [-.716, .137])  # head tilt and yaw
HINGE = np.array([np.cos(.716), 0, np.sin(.716)])


def rig(r, name):
    along = np.linspace(0, len(PATH) - 1, 1901)
    curve = CubicSpline(np.arange(len(PATH)), PATH)(along)
    u = along[cKDTree(curve).query(r.xyz)[1]]
    count = np.bincount(r.parts)
    def mean(values):
        return np.bincount(r.parts, weights=values) / count
    # The continuous inner hose bends smoothly, small mechanical parts stay rigid.
    arc = np.where(count[r.parts] > 1000, u, mean(u)[r.parts])
    local = HEAD.inv().apply(r.xyz - PATH[0])
    height, front = mean(local[:, 1]), mean(local[:, 2])
    head = (front > .025) & (mean(u) < 1.4)
    head |= (mean(u) < 1.2) & (height > .40)
    arc[head[r.parts]] = -.5
    jaw = (head & (front > .42) & (height < -.19 - .27 * (front - .42)))[r.parts]
    for bone, parent, pivot, start, end in [
        ('Neck', 'Root', 7, 7.5, 5.5), ('Arch', 'Neck', 5, 5.5, 3.5),
        ('Crest', 'Arch', 3, 3.5, 1.5), ('Head', 'Crest', 1, 1.5, -.5),
        ('Tail', 'Root', 14, 13.5, 16), ('Tip', 'Tail', 16, 16, 18.5),
    ]:
        r.bone(bone, parent, PATH[pivot])
        distance = (arc - start) / (end - start)
        if bone in ('Head', 'Tip'):
            distance = np.minimum(distance, 1)
        r.weight(bone, np.clip(1 - abs(distance - 1), 0, 1) * ~jaw)
    r.bone('Jaw', 'Head', PATH[0] + HEAD.apply([0, -.10, .05]))
    r.weight('Jaw', jaw)


def pose(name, clip, t):
    p = tau * t
    def pulse(a, b):
        return sin(pi * (t-a)/(b-a))**2 if a < t < b else 0.
    sway = sin(p)
    lift = .045 * sway
    strike = 0
    jaw = .045 * pulse(0, 1)
    if clip == 'Summon':
        lift += .35 * pulse(.08, .9)
        jaw += .19 * pulse(.2, .81)
    if clip == 'Roar':
        lift += .48 * pulse(.17, .97) - .17 * pulse(0, .29)
        jaw += (.40 + .038 * sin(7*p)) * pulse(.21, .95)
    if clip == 'Attack':
        strike = pulse(.27, .87) - .58 * pulse(0, .41)
        lift += .21 * pulse(.02, .44) - .21 * strike
        jaw += .26 * pulse(.1, .59) - .12 * pulse(.46, .76)
    return {
        'Neck': (.19*strike - .1*lift, .045*sway, .09*lift),
        'Arch': (.12*strike, -.07*sway, .21*lift),
        'Crest': (-.22*lift, .14*strike, -.35*lift),
        'Head': Rotation.from_rotvec(-HINGE * (.74*lift+.13*strike)).as_euler('xyz'),
        'Jaw': Rotation.from_rotvec(HINGE * jaw).as_euler('xyz'),
        'Tail': (0, .055*sway - .09*strike, 0),
        'Tip': (0, .12*(sin(p-.7)+sin(.7)), -.15*pulse(0, 1)),
    }
