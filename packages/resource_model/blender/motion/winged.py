"""Skin the two winged dragon sculpts in their original glTF bind space."""

from math import asin, atan2, cos, pi, sin, tau

import numpy as np


# The spine is a single curved tube from skull to tail. World height alone
# cannot distinguish the raised tail from the neck or the coils near the feet.
_RED = [
    (-.02, 3.13, 1.75), (.27, 3.47, 1.29), (.45, 3.43, .8),
    (.46, 3.12, .42), (.18, 2.58, .22), (0, 2.27, -.1),
    (0, 1.84, -.79), (.19, 1.56, -1.49), (.95, 1.23, -1.96),
    (1.75, 1.04, -1.87), (2.15, 1.33, -1.4), (2.38, 2.12, -.7),
    (2.16, 2.97, .24),
]
_BLUE = [
    (-.23, 3.84, 1.15), (.16, 3.97, .73), (.62, 3.77, .43),
    (.79, 3.34, .38), (.69, 2.87, .44), (.33, 2.38, .44),
    (0, 2.02, .08), (-.09, 1.64, -.61), (.14, 1.24, -1.31),
    (.86, .8, -1.64), (1.66, .44, -1.38), (2.01, .266, -.71),
    (1.94, .19, .17), (1.66, .136, 1.04), (1.26, .09, 1.69),
    (.4, .05, 2.12),
]


def _smooth(low, high, x):
    a = np.clip((x - low) / (high - low), 0, 1)
    return a * a * (3 - 2 * a)


def _station(vertices, path):
    """Project onto the nearest segment, interpolating between spine knots."""
    best = np.full(len(vertices), np.inf)
    station = np.zeros(len(vertices))
    # Sections of the original sculpt are normal to its tangent. Interpolate
    # signed distances to adjacent sections to avoid jumps on the inner bend.
    tangent = np.gradient(path, axis=0)
    tangent /= np.linalg.norm(tangent, axis=1)[:, None]
    start = (vertices - path[0]) @ tangent[0]
    for i, (a, b) in enumerate(zip(path, path[1:])):
        d = b - a
        delta = vertices - a
        end = (vertices - b) @ tangent[i + 1]
        u = np.clip(start / np.maximum(start - end, 1e-6), 0, 1)
        start = end
        dist = np.sum((delta - u[:, None] * d) ** 2, axis=1)
        closer = dist < best
        station[closer] = i + u[closer]
        best[closer] = dist[closer]
    return station, best


def rig(r, name):
    red = name == 'red_eyes_black_dragon'
    path = np.array(_RED if red else _BLUE)
    neck, tail = (4, 7) if red else (5, 8)
    az, el = (.84, .19) if red else (.88, .065)
    up = np.array([-sin(az) * sin(el), cos(el), cos(az) * sin(el)])
    forward = np.array([-sin(az) * cos(el), -sin(el), cos(az) * cos(el)])

    # Each sweep has a fixed ring count. Classify whole connected pieces by
    # material and topology so that overlapping horns, claws and teeth stay
    # with their respective bones even where the surfaces touch.
    _, part, counts = np.unique(r.parts, return_inverse=True, return_counts=True)
    part = part.ravel()
    size = counts[part]
    center = np.column_stack([np.bincount(part, weights=v) / counts
                              for v in r.xyz.T])[part]
    x, y, _ = r.xyz.T
    _, cy, cz = center.T
    mat = r.material
    plate = mat == 'Carapace'
    bevel = mat == 'Plate bevels'
    skin = mat == 'Scale joints'
    horn = mat == 'Horns'
    body = ((skin & (size > 2000)) | (horn & (size == 100))
            | (mat == 'Ventral scutes') | (size == 63))
    skull = (np.isin(mat, ['Iris', 'Catchlight', 'Obsidian', 'Ivory',
                          'Gullet', 'Tongue'])
             | (plate & np.isin(size, [520, 500, 204, 224]))
             | (skin & np.isin(size, [600, 108]))
             | (bevel & np.isin(size, [132, 252, 266]))
             | (horn & (size == 132)))
    wing = ((mat == 'Wing sail') | (horn & (size == 108))
            | (skin & (size == 168))
            | (plate & np.isin(size, [272, 228, 132, 168]))
            | (plate & (size == 108) & (cy > 4))
            | (bevel & np.isin(size, [110, 180])))
    arm = ((skin & np.isin(size, [208, 144])) | ((mat == 'Talons') & (size == 90))
           | (plate & np.isin(size, [220, 70]))
           | (plate & np.isin(size, [108, 208]) & (cz > .43))
           | (bevel & (size == 108)))

    # Both rows of fangs curve backward. Their height/depth covariance
    # distinguishes opposing rows without relying on glTF vertex order.
    offset = r.xyz - center
    slope = np.bincount(part, weights=(offset @ up) * (offset @ forward))
    jaw = ((mat == 'Tongue') | (plate & (size == 500))
           | ((mat == 'Ivory') & (slope[part] < 0))).astype(float)
    cheek = ((mat == 'Gullet') & (size == 132)) | (skin & (size == 108))
    jaw[cheek] = _smooth(.16, .38, (path[0] - r.xyz[cheek]) @ up)

    r.bone('Neck', 'Root', path[neck])
    r.bone('UpperNeck', 'Neck', path[3])
    r.bone('Head', 'UpperNeck', path[0])
    r.bone('Jaw', 'Head', path[0] - .15 * up + .05 * forward)
    if not red:
        # Unweighted launch socket in the open bite, just beyond the teeth.
        r.bone('Mouth', 'Head', path[0] + 1.40 * forward - .51 * up)
    u = np.zeros(len(x))
    u[body], distance = _station(r.xyz[body], path)
    # Leave the spine flexible, but stiffen the individual plates. A tall
    # dorsal spike follows its base even where the tip reaches the next bend.
    plates = body & ~skin
    mean = np.bincount(part, weights=u) / counts
    u[plates] = .35 * u[plates] + .65 * mean[part[plates]]
    inner = np.full(len(counts), np.inf)
    np.minimum.at(inner, part[body], distance)
    spike = horn & body
    base_vertices = np.flatnonzero(body)[distance == inner[part[body]]]
    mean[part[base_vertices]] = u[base_vertices]
    u[spike] = mean[part[spike]]
    head = 1 - _smooth(.1, 1.45, u)
    upper = 1 - _smooth(1.85, 3.65, u)
    base = 1 - _smooth(neck - .35, neck + 1.15, u)
    r.weight('Neck', body * (base - upper))
    r.weight('UpperNeck', body * (upper - head))
    r.weight('Head', body * head + skull - jaw)
    r.weight('Jaw', jaw)
    parent = 'Root'
    for i, pivot in enumerate(range(tail, len(path) - 1, 2)):
        bone = f'Tail{i + 1}'
        r.bone(bone, parent, path[pivot])
        w = _smooth(pivot - .85, pivot + .85, u)
        if pivot + 2 < len(path) - 1:
            w -= _smooth(pivot + 1.15, pivot + 2.85, u)
        r.weight(bone, body * w)
        parent = bone

    # Apply one continuous falloff to the spars and the membrane alike.
    spread = np.maximum(abs(x), .55 * (y - 1.55))
    attached = _smooth(.38, 1.03, spread)
    wrist = _smooth(.95, 2.07, spread)
    for s, side in [(-1, 'L'), (1, 'R')]:
        r.bone('Wing' + side, 'Root', (.415 * s, 2.33 if red else 2.15, -.23))
        r.bone('Fan' + side, 'Wing' + side, (1.12 * s, 3.62 if red else 2.98, -.93))
        r.bone('Arm' + side, 'Root', (.53 * s, 2.37 if red else 2.04, .43))
        side_mask = center[:, 0] * s > 0
        r.weight('Wing' + side, wing * side_mask * attached * (1 - wrist))
        r.weight('Fan' + side, wing * side_mask * attached * wrist)
        r.weight('Arm' + side, (arm & side_mask).astype(float))


def _pitch(az, angle):
    """XYZ Euler form of a rotation around the skull's tilted right axis."""
    x, z = cos(az), sin(az)
    a, b = cos(angle), sin(angle)
    return (atan2(x * b, a), -asin(x * z * (1 - a)), atan2(z * b, a + x*x*(1-a)))


def sky_tail(phase, strength, lift, curl=0., *, idle=False):
    # The last coil runs along -X. Swing around Y and curl around
    # Z, with the tip following the bend instead of swinging as one rod.
    out = {}
    for bone, lag, yaw, roll in [('Tail', -.88, .105, .028),
                                 ('TailMid', 0., .18, .052),
                                 ('TailTip', .88, .26, .105)]:
        sweep = sin(phase-lag)
        if idle:
            # Meet the neutral pose with matching velocity across the loop.
            sweep += sin(lag)*(.5 + .5*cos(phase))
        rise = lift * (1 + .72*cos(phase-lag))
        out[bone] = (0., yaw*strength*sweep - curl, -roll*rise)
    return out


def breach_pose(t, *, sky):
    """Wall entrance, roar, discharge and flight. The stage moves the root."""
    duration = 11. if sky else 8.
    sec = t * duration
    az, el = (.782, .189) if sky else (.88, .065)

    def ramp(start, end):
        x = min(1., max(0., (sec-start)/(end-start)))
        return x*x*(3-2*x)

    def hold(start, rise, fall, end):
        return ramp(start, rise) * (1-ramp(fall, end))

    through = hold(.12, .88, 1.25, 1.93)
    roar = hold(1.25, 1.97, 2.57, 3.3)
    tremor = roar * sin(tau * 4.3 * sec)
    draw = hold(3.07, 3.39, 3.45, 3.79)
    fire = hold(3.37, 3.81, 4.22 if sky else 3.93, 4.59)
    kick = hold(3.85, 3.94, 3.97, 4.13 if sky else 4.48)
    if sky:
        kick += hold(4.15, 4.25, 4.27, 4.59)
    air = hold(4.42, 4.94, duration-.9, duration-.16)
    brake = hold(duration-.94, duration-.49, duration-.44, duration)
    # A slower upstroke follows the first forceful downstroke. The distal
    # joint trails the shoulder and settles after the final braking stroke.
    phase = tau * (sec-4.63) * (1.27 if sky else 1.58)
    sweep = sin(phase) + .15*sin(phase*2)
    lag = sin(phase-.78)
    reach = through + .94*fire - .53*draw - .45*kick + .5*air - .38*brake
    turn = .085*sin(sec*3.2)*through + .11*sin(sec*3.7)*roar
    turn += .075*sin(phase*.43)*air
    # Turn at the base of the neck, counter-rotate the head to aim level.
    neck = (.28 if sky else .35)*reach - .09*roar
    tilt = -.42*roar - el*fire + .12*through - .16*kick - .09*draw
    tilt += .024*tremor - .08*air + .04*sweep*air + .075*brake
    head = _pitch(az, tilt-neck)
    orient = hold(.1, .8, duration-.75, duration)
    socket = (el*orient, -az*orient, 0.)
    result = {
        'Neck': _pitch(az, neck if sky else .61*neck),
        'Head': (head[0], head[1]+turn, head[2]),
        'Mouth': socket,
    }
    if sky:
        result['UpperMouth'] = socket
        result['UpperJaw'] = _pitch(az, .16*roar + .021*tremor +
                                    .18*hold(3.27, 3.76, 3.91, 4.25))
        result['Jaw'] = _pitch(az, .18*roar + .034*tremor - .12*through -
                               .13*air + .17*hold(3.58, 4.03, 4.23, 4.56))
        # Let the coil trail below the claws in flight, then curl up as we brake.
        result.update(sky_tail(phase*.46, .42*roar + 1.14*air,
                               .46*roar - 1.12*air + .38*brake, .055*reach - .052*air))
    else:
        result['UpperNeck'] = _pitch(az, .39*neck)
        result['Jaw'] = _pitch(az, .36*roar+.048*tremor+.29*fire-.12*air-.1*through)
        for i in range(4):
            swing = .12*sin(phase*.53-i*.68)*air - .045*reach
            result[f'Tail{i+1}'] = (.065*air*cos(phase*.5-i*.45), swing, 0.)

    folded = hold(0., .53, 1.34, 2.15) + .44*draw
    flap = .62*air*sweep + .48*folded - .32*roar - .22*fire - .62*brake
    flex = .37*air*lag + .31*folded - .18*roar - .34*brake
    for s, side in [(-1, 'L'), (1, 'R')]:
        if sky:
            result['Wing'+side] = (.1*flap, .74*s*flap, -.55*s*flap)
            result['Tip'+side] = (.27*flex, .51*s*flex, -.6*s*flex)
        else:
            result['Wing'+side] = (.43*flap, -.61*s*flap, -.43*s*flap)
            result['Fan'+side] = (.25*flex, -.62*s*flex, -.64*s*flex)
        result['Arm'+side] = (.31*air-.18*reach-.24*brake,
                              .13*s*reach, s*(.21*roar+.14*air))
    return result


def pose(name, clip, t):
    if clip == 'Breach':
        return breach_pose(t, sky=False)
    red = name == 'red_eyes_black_dragon'
    az = .84 if red else .88
    phase = tau * t
    breath = sin(phase)
    envelope = sin(pi * t) ** 2

    def pulse(start, stop):
        return sin(pi * (t - start) / (stop - start)) ** 2 if start < t < stop else 0.

    lift = .035 * breath
    turn = .055 * envelope
    jaw = .035 * envelope
    reach = 0.
    flap = .38 * sin(phase * (3 if red else 2))
    fan = .22 * (sin(phase * (3 if red else 2) - .6) + sin(.6))
    if clip == 'Summon':
        lift += .42 * pulse(.07, .88)
        jaw += .21 * pulse(.19, .78)
        flap = -.68 * sin(phase * 2) * envelope
        fan = -.40 * sin(phase * 2 - .75) * envelope
        reach = .55 * envelope
    elif clip == 'Roar':
        shake = sin(phase * 7) * pulse(.33, .85)
        lift += -.18 * pulse(0, .29) + .66 * pulse(.16, .97) + .037 * shake
        jaw += .35 * pulse(.21, .94) + .047 * shake
        turn += .13 * breath * envelope
        flap = -.46 * envelope + .12 * sin(phase * 3) * envelope
        fan = -.26 * pulse(.12, 1.)
        reach = .64 * envelope
    elif clip == 'Attack':
        windup = pulse(0, .42)
        strike = pulse(.27, .84)
        lift += .33 * windup - .31 * strike
        reach = strike - .42 * windup
        turn += .19 * strike
        jaw += .26 * pulse(.09, .59) - .13 * pulse(.46, .76)
        flap = .38 * windup - .58 * strike
        fan = .28 * pulse(.09, .5) - .43 * pulse(.35, .93)

    result = {
        'Neck': (.17 * reach - .14 * lift, .45 * turn, .13 * reach - .12 * lift),
        'UpperNeck': _pitch(az, .13 * reach - .36 * lift),
        'Head': _pitch(az, -.48 * lift - .22 * reach),
        'Jaw': _pitch(az, jaw),
    }
    hx, hy, hz = result['Head']
    result['Head'] = (hx, hy + .55 * turn, hz)
    for s, side in [(-1, 'L'), (1, 'R')]:
        result['Wing' + side] = (.43 * flap, -.61 * s * flap, -.43 * s * flap)
        result['Fan' + side] = (.25 * fan, -.62 * s * fan, -.64 * s * fan)
        result['Arm' + side] = (-.055 * breath - .21 * reach, .09 * s * reach,
                                s * (.05 * breath + .15 * reach))
    for i in range(3 if red else 4):
        delay = i * .79
        wave = sin(phase - delay) + sin(delay)
        swing = (.08 if red else .052) * wave - .085 * reach
        result[f'Tail{i+1}'] = (.35 * swing if red else 0., swing, 0.)
    return result
