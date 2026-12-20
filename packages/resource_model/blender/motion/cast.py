"""Standing monster motion. Pivots are in each source mesh's glTF space."""
from math import pi, sin

import numpy as np


def _smooth(lo, hi, value):
    u = np.clip((value - lo) / (hi - lo), 0., 1.)
    return u * u * (3 - 2 * u)


FLIGHT_SECONDS = 8.4


def _flight(seconds):
    """Bank into the lap, raise the wand, sweep outward and absorb the landing."""
    def ease(a, b):
        u = min(1., max(0., (seconds-a)/(b-a)))
        return u*u*(3-2*u)

    cruise = ease(0, .65) - ease(4.85, 6.0)
    float_pose = ease(0, .52) - ease(7.32, 8.18)
    windup = ease(6., 6.48) - ease(6.48, 6.93)
    sweep = ease(6.48, 6.96) - ease(6.96, 7.62)
    settle = ease(8., 8.21) - ease(8.21, FLIGHT_SECONDS)
    wave = sin(seconds * 4.2)
    return {
        'Spine': (.16*cruise + .16*sweep + .12*settle,
                  .12*cruise - .22*windup + .30*sweep, .10*windup - .12*sweep),
        'Head': (-.40*cruise - .13*sweep - .06*settle,
                 .13*cruise - .20*sweep, .10*cruise - .07*windup),
        'Locks': ((.40+.065*wave)*cruise + .11*settle, .08*wave*float_pose, -.1*cruise),
        'TrailLeg': ((.32+.08*wave)*float_pose, 0., -.07*float_pose),
        'BentLeg': ((.14-.07*wave)*float_pose, .07*float_pose, .10*float_pose),
        'Cast': (-.28*cruise - .32*windup + .58*sweep, -.28*sweep,
                 .17*cruise - .38*windup + .58*sweep),
        'Wrist': (.16*cruise - .18*windup + .22*sweep, -.10*sweep,
                  -.17*cruise - .27*windup + .43*sweep),
    }


def rig(r, name):
    # Classify whole connected components so that a gem, hilt or finger
    # doesn't acquire several influences from crossing a spatial boundary.
    x, y, z = r.xyz.T
    count = np.bincount(r.parts)[r.parts]
    cx, cy, cz = (np.bincount(r.parts, weights=a)[r.parts] / count for a in (x, y, z))
    mat = r.material
    limbs = {}
    if name == 'dark_magician':
        waist, neck = (0., 3.8, 0.), (-.07, 6.1, .2)
        spine = _smooth(3.4, 4.1, y)
        spine[(cy > 3.8) & (cz > .6)] = 1.
        head = (cy > 6.17) & (abs(cx) < 1.2)
        head |= (mat == 'Rose enamel') & (abs(cx) < .55) & (cy > 5.96)
        staff = np.isin(mat, ['Focus', 'Ivory', 'Staff'])
        cape = (cz < -.85) & (cy < 6.)
        cape |= (mat == 'Rose enamel') & (cz < -.70) & (cy > 3.) & (cy < 4.)
        limbs['Staff'] = ('Spine', (.745, 4.028, .905), staff)
        limbs['Cape'] = ('Spine', (0., 5.58, -.5), cape)
    elif name == 'dark_magician_girl':
        waist, neck = (0., 4.25, 0.), (.08, 6.12, .12)
        spine = _smooth(3.65, 4.8, y)
        # Keep the wand and grip locked to the gauntlet through the cast.
        wand = (cx < -.48) & (cy > 4.45) & (cz > .93)
        wand |= (mat == 'Antique gold') & (cx < -1.8)
        cuff = (cx < -1.15) & (cy > 4.5) & (cy < 5.8) & (cz > .30)
        head = ((cy > 6.3) | np.isin(mat, ['Hair', 'Hair sheen'])) & ~wand
        arm = (wand | cuff).astype(float)
        # The bare skin spans both arm segments. Blend it at the elbow,
        # leaving the shoulder attached and the palm rigid in the glove.
        skin = (mat == 'Skin') & (cx < -.99) & (cy > 5.) & (cy < 5.4)
        arm[skin] = _smooth(.18, .60, z[skin])
        spine[skin] = 1.
        # Rotate the fingers and the full wand together about the wrist.
        grip = (mat == 'Skin') & (cx < -1.) & (cy > 5.35) & (cz > .7)
        rod = (mat == 'Staff') | ((mat == 'Highlights') & wand)
        rod |= (mat == 'Antique gold') & (cx < -1.8)
        rod |= (mat == 'Focus') & (cx < -1.8)
        rod |= (mat == 'Lapis enamel') & (cx > -.7) & wand
        wrist = grip | rod
        limbs['Cast'] = ('Spine', (-1.20, 4.68, .35), arm * ~wrist)
        limbs['Wrist'] = ('Cast', (-1.26, 5.41, .95), wrist)
        locks = head & np.isin(mat, ['Hair', 'Hair sheen']) & (cz < .2) & (cy < 6.6)
        strands = locks * (1. - _smooth(5.7, 7., y))
        limbs['Locks'] = ('Head', (.06, 6.75, -.23), strands)
        head = head.astype(float) - strands
        for bone, side in [('TrailLeg', -1), ('BentLeg', 1)]:
            leg = (cy < 2.55) & (side * cx > 0)
            limbs[bone] = ('Root', (side * .34, 3.55, .01), leg * (1 - _smooth(3.1, 3.7, y)))
    elif name == 'elemental_hero_avian':
        waist, neck = (0., -.04, 0.), (0., .57, 0.)
        spine = _smooth(-.24, .18, y)
        # The primary feathers curl back toward the legs. On one side the
        # last feather crosses the midline, including its three end caps.
        wing = (abs(cx) > .58) | ((cz < -.2) & (cy > -.1))
        wing |= (cy < .01) & ((cx > .47) | ((cx < -.47) & (cz < 0)))
        wing |= (cy < -.65) & (cz > .165) & ((abs(cx) > .3) | (cz > .495))
        wing |= (abs(cx) < .15) & (cz < -.17) & (cy > .42) & (cy < .46)
        right = (cx > 0) | (cz > .495)
        # The upraised fist sits beside the visor.
        head = (cy > .62) & (abs(cx) < .19) & (cz < .10) & ~wing
        spine[wing] = 0.
        tip = _smooth(.08, .81, .61 - y)
        for side, sign, mask in (('L', -1, wing & ~right), ('R', 1, wing & right)):
            root = 'Wing' + side
            limbs[root] = ('Spine', (sign * .075, .43, -.175), mask * (1 - tip))
            limbs['Feathers' + side] = (root, (sign * .53, .56, -.30), mask * tip)
    elif name == 'elemental_hero_clayman':
        waist, neck = (0., -.07, 0.), (-.13, .39, -.05)
        spine = _smooth(-.25, .09, y)
        head = (cy > .44) & (cx > -.34) & (cx < .04) & (cz > -.10)
        arm = (cx > .20) & (cy > -.09) & (cy < .54)
        arm &= ~((mat == 'Slate') & (cy > .48))
        gauntlet = (cz > .13) & (cx > .4)
        limbs['Hammer'] = ('Spine', (.21, .53, .06), arm & ~gauntlet)
        limbs['StoneFist'] = ('Hammer', (.44, .27, .09), arm & gauntlet)
        guard = (cx < -.37) & (cy > -.1) & (cy < .43)
        guard |= (cx < -.37) & (cy < .50) & (cy > .43) & np.isin(mat, ['Basalt', 'Pyrite'])
        limbs['OffHand'] = ('Spine', (-.40, .48, -.14), guard)
    elif name == 'elemental_hero_neos_blender':
        waist, neck = (-.02, .04, -.1), (-.02, .61, -.08)
        spine = _smooth(-.1, .24, y)
        head = (cy > .609) & (abs(cx + .022) < .15)
        # The pauldrons stay on the chest while the arms swing under them.
        arm = (abs(cx + .022) > .30) & (cy > 0) & ((cy < .39) | (cz > .10))
        arm |= (abs(cx + .022) > .215) & (cz > .13) & (cy > .20)
        forearm = (cz > .0) | (cy < .23) | ((cy < .28) & (cz > -.01))
        for side, mask, shoulder, elbow in (
            ('Lead', arm & (cx < 0), (-.327, .447, -.11), (-.45, .17, -.08)),
            ('Guard', arm & (cx > 0), (.284, .447, -.11), (.43, .18, -.06)),
        ):
            limbs[side] = ('Spine', shoulder, mask & ~forearm)
            limbs[side + 'Forearm'] = (side, elbow, mask & forearm)
    else:
        low, height = float(y.min()), float(np.ptp(y))
        waist = (0., low + .47 * height, 0.)
        neck = (0., low + .82 * height, 0.)
        relative_y = (y - low) / height
        spine = _smooth(.38, .61, relative_y)
        chest = _smooth(.60, .78, relative_y)
        head = _smooth(.81, .89, relative_y)
        head *= 1. - _smooth(.095, .18, abs(x) / height)
    r.bone('Spine', 'Root', waist)
    if limbs:
        r.bone('Head', 'Spine', neck)
    else:
        r.bone('Chest', 'Spine', (0., low + .65 * height, 0.))
        r.weight('Chest', chest * (1. - head))
        spine *= 1. - chest
        r.bone('Head', 'Chest', neck)
    for bone, (parent, pivot, mask) in limbs.items():
        r.bone(bone, parent, pivot)
        r.weight(bone, mask.astype(float))
        spine *= 1. - mask
    if name == 'dark_magician_girl':
        # Socket at the ruby, used by CardLive's world-space spark trail.
        r.bone('WandTip', 'Wrist', (-2.18, 6.84, 1.32))
        spine[locks] = 0
    r.weight('Head', head.astype(float))
    r.weight('Spine', spine * (1. - head))


def pose(name, clip, t):
    if clip == 'Flight':
        return _flight(t * FLIGHT_SECONDS)

    def pulse(a, b):
        return sin(pi * (t - a) / (b - a)) ** 2 if a < t < b else 0.

    breath = pulse(0, 1) if clip == 'Idle' else 0.
    sway = sin(2 * pi * t) * breath
    rise = pulse(.08, .98) if clip == 'Summon' else 0.
    wind = pulse(0., .46) if clip == 'Attack' else 0.
    strike = pulse(.28, .87) if clip == 'Attack' else 0.
    follow = pulse(.40, 1.) if clip == 'Attack' else 0.
    tilt = -.035 * breath - .09 * rise - .08 * wind + .16 * strike
    turn = .035 * sway - .10 * rise - .13 * wind + .18 * strike
    roll = .018 * sway + .04 * wind - .045 * strike
    result = {}
    if name == 'dark_magician':
        turn *= -.8
        result['Staff'] = (.04 * strike, -.09 * strike, .04 * breath + .12 * rise - .1 * strike)
        result['Cape'] = (.05 * breath + .18 * rise + .15 * follow, .07 * sway, .04 * follow)
    elif name == 'dark_magician_girl':
        result['Cast'] = (.105 * breath - .22 * rise - .2 * wind + .6 * strike,
                          .08 * sway + .14 * strike, .1 * rise + .13 * strike)
        roll *= 1.6
    elif name == 'elemental_hero_avian':
        # Two slow beats at rest. The long feathers lag the shoulder sweep.
        beat = sin(2 * pi * t) ** 2 if clip == 'Idle' and 0 < t < 1 else 0.
        trail = beat * sin(4 * pi * t)
        open_wing = .22 * beat + .35 * rise + .33 * wind - .09 * strike
        sweep = .12 * beat + .29 * rise + .34 * wind - .22 * strike
        fan = .31 * beat - .10 * trail + .55 * rise + .42 * wind + .18 * follow
        for side, sign in (('L', -1), ('R', 1)):
            result['Wing' + side] = (.22 * sweep, sign * sweep, sign * open_wing)
            result['Feathers' + side] = (.12 * fan, sign * .21 * fan, sign * fan)
        tilt -= .034 * beat
    elif name == 'elemental_hero_clayman':
        turn *= -1.32
        result['Hammer'] = (.24 * wind - .81 * strike, -.26 * strike, .12 * rise)
        result['StoneFist'] = (-.06 * breath - .29 * rise + .58 * strike, -.14 * strike, 0.)
        result['OffHand'] = (-.15 * rise - .15 * wind + .30 * strike, 0., -.08 * rise)
    elif name == 'elemental_hero_neos_blender':
        turn *= 1.7
        result['Lead'] = (.13 * wind - 1.30 * strike, .05 * strike, -.14 * rise + .1 * strike)
        result['LeadForearm'] = (-.1 * breath - .29 * rise - .19 * wind + 1.64 * strike, 0., 0.)
        result['Guard'] = (.25 * strike - .12 * wind, 0., .14 * rise)
        result['GuardForearm'] = (-.09 * breath - .23 * rise - .44 * strike, 0., 0.)
    else:
        result['Chest'] = (-.028 * breath - .04 * rise + .025 * follow, .2 * turn, 0.)
    result['Spine'] = (tilt, turn, roll)
    result['Head'] = (-.58 * tilt - .045 * rise, -.69 * turn + .08 * sway, -.5 * roll)
    return result
