"""Skin the coiled dragons in bind-space glTF coordinates (+Y up)."""

from math import cos, sin, tau

import numpy as np

from .winged import breach_pose, sky_tail

SKY = 'slifer_the_sky_dragon'
RA = 'the_winged_dragon_of_ra'
RAIN = 'rainbow_dragon'

# Consecutive vertex groups in each sculpt material. Spatial masks alone would
# pick up overlapping coils, teeth on the opposing jaw and the wing membranes.
# The two sets of teeth alternate in the original loft order.
_WING_L, _WING_R = 'WingL', 'WingR'
_ARM_L, _ARM_R = 'ArmL', 'ArmR'
_B, _S, _H, _J, _N = 'Body', 'Spine', 'Head', 'Jaw', 'Neck'
_UPPER = 'UpperJaw'
_LAYOUT = {
    SKY: {
        'Oxblood': [(_S, 3380), (_ARM_L, 182), (_ARM_R, 182), (_H, 420)],
        'Scarlet': [(_B, 11400), (_WING_L, 264), (_ARM_L, 252),
                    (_WING_R, 264), (_ARM_R, 252), (_UPPER, 264), (_J, 264), (_H, 780)],
        'Vermilion': [(_B, 31668), (_WING_L, 1952), (_ARM_L, 692),
                      (_WING_R, 1952), (_ARM_R, 692), (_UPPER, 306), (_J, 306), (_H, 1576)],
        'Enamel': [(_ARM_L, 396), (_ARM_R, 396)] +
                  [(_UPPER, 60), (_H, 60)] * 22 + [(_J, 60), (_H, 60)] * 22 + [(_H, 264)],
        'Gums': [(_UPPER, 182), (_J, 182)],
        'Throat': [(_B, 15600), (_J, 126)],
        'Shadow': [(_B, 7800)],
        'Wing': [(_WING_L, 3150), (_WING_R, 3150)],
    },
    RAIN: {
        'Pale sapphire': [(_S, 3380), (_H, 420)],
        'Cloud': [(_WING_L, 2818), (_WING_R, 2818)],
        'Primaries': [(_WING_L, 2340), (_WING_R, 2340)],
        'Opal': [(_B, 19500), (_WING_L, 176), (_WING_R, 176), (_J, 306), (_H, 520)],
        'Pearl': [(_B, 9600), (_WING_L, 4814), (_B, 600),
                  (_WING_R, 4814), (_B, 600), (_J, 264), (_H, 516)],
        'Electrum': [(_B, 21626), (_H, 872)],
        'Indigo crystal': [(_B, 8724), (_H, 1056)],
        'Enamel': [(_J, 60), (_H, 60)] * 22,
        'Gums': [(_J, 182)],
        'Throat': [(_J, 126)],
        'Prism 0': [(_B, 160), (_H, 80)],
        **{f'Prism {i}': [(_B, 160)] for i in range(1, 7)},
    },
    RA: {
        'Deep amber': [(_S, 2212), (_B, 2080), (_WING_L, 2338),
                       (_B, 112), (_WING_R, 2338), (_J, 224)],
        'Gilded edge': [(_B, 1084), (_WING_L, 520), (_ARM_L, 280), (_N, 660),
                        (_B, 292), (_WING_R, 520), (_ARM_R, 280), (_N, 660), (_H, 1092)],
        'Feather gold': [('Tail', 2904), (_B, 1374), (_WING_L, 3368), (_ARM_L, 492),
                         (_N, 312), (_B, 654), (_WING_R, 3368), (_ARM_R, 492),
                         (_N, 312), (_J, 256), (_H, 520)],
        'Sun gold': [('Tail', 3520), (_B, 2080), (_WING_L, 1548), (_ARM_L, 996),
                     (_N, 468), (_B, 1360), (_WING_R, 1548), (_ARM_R, 996),
                     (_N, 468), (_H, 1304)],
        'Inlaid bronze': [(_ARM_L, 176), (_ARM_R, 176), (_H, 312)],
        'Pale gold': [(_B, 396), (_ARM_L, 396), (_B, 396), (_ARM_R, 396)] +
                     [(_H, 60), (_J, 60)] * 16,
        'Wing bronze': [(_WING_L, 10100), (_WING_R, 10100)],
    },
}


def _smooth(x):
    x = np.clip(x, 0, 1)
    return x*x*(3 - 2*x)


def rig(r, name):
    group = np.full(len(r.xyz), _H, dtype='U8')
    for material, ranges in _LAYOUT[name].items():
        ids = np.flatnonzero(r.material == material)
        if len(ids) != sum(count for _, count in ranges):
            raise ValueError(f'{name} needs updated skin groups for {material}')
        group[ids] = np.repeat(*zip(*ranges))

    # The innermost tube uses uniform rings along the original Catmull-Rom
    # path. Assign rigid scales and spikes by component centre, never by tip.
    ra = name == RA
    width, step = (28, 6) if ra else (20, 8)
    spine = group == _S
    path = r.xyz[spine].reshape(-1, width, 3).mean(1)
    u = np.full(len(group), 5.)
    u[spine] = np.repeat(np.arange(len(path)), width)/step
    plates = group == ('Tail' if ra else _B)
    _, ids = np.unique(r.parts[plates], return_inverse=True)
    centers = np.stack([np.bincount(ids, v) for v in r.xyz[plates].T], axis=1)
    centers /= np.bincount(ids)[:, None]
    dist = ((centers[:, None] - path)**2).sum(2)
    u[plates] = dist.argmin(1)[ids]/step
    if ra:
        fan = group == _N
        u[fan] = np.clip((4.91-r.xyz[fan, 1])/.5, .4, 3)
    u[group == _H] = 0
    neck = 3
    tail = 7 if ra else 15
    end = tail + (4 if name == SKY else 3)
    for bone, parent, index in [('Neck', 'Root', neck), ('Head', 'Neck', 0),
                                ('Jaw', 'Head', 0), ('Tail', 'Root', tail)]:
        r.bone(bone, parent, tuple(path[index*step]))
    if name == SKY:
        r.bone('TailMid', 'Tail', tuple(path[(tail+2)*step]))
    r.bone('TailTip', 'TailMid' if name == SKY else 'Tail', tuple(path[end*step]))
    head = _smooth((1.15-u)/1.15)
    tip = _smooth((u-end+1.1)/2.2)
    r.weight('Head', head)
    r.weight('Neck', _smooth((neck+.45-u)/1.7)-head)
    r.weight('Jaw', (group == _J).astype(float))
    mid = _smooth((u-tail-1)/2) if name == SKY else tip
    r.weight('Tail', _smooth((u-tail+1.15)/2.3)-mid)
    if name == SKY:
        r.weight('TailMid', mid-tip)
    r.weight('TailTip', tip)
    if name == SKY:
        r.bone(_UPPER, 'Head', tuple(path[0] + np.array([0, .32, 0])))
        r.weight(_UPPER, (group == _UPPER).astype(float))
        # Unweighted sockets near the tips of the two open mouths.
        az, el = .782, .189
        forward = np.array([-sin(az)*cos(el), -sin(el), cos(az)*cos(el)])
        up = np.array([-sin(az)*sin(el), cos(el), cos(az)*sin(el)])
        muzzle = path[0] + 1.62*forward
        r.bone('UpperMouth', 'Head', muzzle + .035*up)
        r.bone('Mouth', 'Head', muzzle - .54*up)

    for side, s in [('L', -1), ('R', 1)]:
        base, wrist = {
            SKY: ((0, 3.187, -.55), (1.671*s, 3.55, -.442)),
            RAIN: ((1.259, 4.164, -.076), (1.566*s, 5.173, -.954)),
            RA: ((.772*s, 3.45, -.481), (1.697*s, 4.271, -.731)),
        }[name]
        wing = 'Wing'+side
        r.bone(wing, 'Root', base)
        r.bone('Tip'+side, wing, wrist)
        mask = group == wing
        flex = _smooth((s*r.xyz[:, 0]-abs(wrist[0])+.42)/1.12)
        r.weight(wing, mask*(1-flex))
        r.weight('Tip'+side, mask*flex)
        if name != RAIN:
            arm = 'Arm'+side
            pivot = (.833*s, 3.475, .154) if ra else (.514*s, 2.52, .41)
            r.bone(arm, 'Root', pivot)
            r.weight(arm, (group == arm).astype(float))


def pose(name, clip, t):
    if clip == 'Breach':
        return breach_pose(t, sky=True)

    # Wind up, strike and settle. All rotations are relative to the bind pose.
    def pulse(start, peak, stop):
        if not start < t < stop:
            return 0.
        v = (t-start)/(peak-start) if t < peak else (stop-t)/(stop-peak)
        return .5-.5*cos(v*tau/2)

    a = tau*t
    idle = clip == 'Idle'
    roar = clip == 'Roar'
    strike = clip == 'Attack'
    prep = pulse(0, .24, .45) if not idle else 0
    thrust = pulse(.29, .49, .78) if strike else 0
    lift = pulse(.15, .49, .98) if not idle and not strike else 0
    shake = lift*sin(a*8) if roar else 0
    beat = (3 if name == RAIN else 2) if idle else (2 if roar else 1)
    flap = (.14 if idle else .32)*sin(a*beat) + .16*lift
    bend = (.055 if idle else .11)*(cos(a*beat)-1)
    yaw = {RAIN: -.847, SKY: -.782, RA: -.862}[name]

    def pitch(theta, turn=0):
        return (theta*cos(yaw), turn, -theta*sin(yaw))

    jaw = (.32 if name == RA else .15) * (lift + thrust) - .15*prep
    if idle:
        jaw = -.035*(1-cos(a*2))
    out = {
        'Neck': pitch(.044*sin(a)+.21*thrust-.13*lift-.13*prep, .058*sin(a)),
        'Head': pitch(.055*sin(2*a)-.22*lift+.12*thrust+.022*shake, .044*sin(2*a)),
        'Jaw': pitch(jaw+.036*shake),
        'Tail': (.016*sin(a), .085*sin(a), 0),
        'TailTip': (.027*sin(a), .13*sin(a)-.075*(1-cos(a)), .027*sin(2*a)),
    }
    if name == RA:
        # Ra's tail rests directly in front of its claws. Sweep away from
        # the foot and raise the end slightly instead of crossing the floor.
        sweep = 1-cos(a)
        out['Tail'] = (-.003*sweep, .055*sweep, 0)
        out['TailTip'] = (0, .115*sweep, -.022*sweep)
    if name == SKY:
        out[_UPPER] = pitch(.12*lift+.08*thrust+.017*shake)
        if idle:
            out.update(sky_tail(a, .8, .74*(1-cos(a)), idle=True))
        else:
            weight = pulse(0, .48, 1)
            out.update(sky_tail(a*1.25, 1.35*weight, .85*weight, .05*thrust))
    for side, s in [('L', -1), ('R', 1)]:
        out['Wing'+side] = (0, s*flap, s*(.45*flap+.095*lift))
        out['Tip'+side] = (.42*bend, s*bend, -.5*s*bend)
        if name != RAIN:
            out['Arm'+side] = (-.047*sin(a)-.28*thrust-.12*lift, s*.085*prep, s*.09*lift)
    return out
