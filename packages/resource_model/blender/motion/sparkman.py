"""Sparkman's joint layout, walk cycle and right-handed blaster poses."""

from math import cos, pi, sin
import numpy as np
from scipy.spatial.transform import Rotation

# Bind coordinates in the modelling units used by build_sparkman.py.
SCALE = 0.235
OFFSET = np.array([0.0, 0.125, 0.0])
SIDES = (("R", -1), ("L", 1))
JOINTS = {
    "Spine": ("Root", (0.0, 0.12, 0.0)),
    "Head": ("Spine", (0.0, 2.39, 0.10)),
}
for side, sign in SIDES:
    JOINTS["Shoulder." + side] = ("Spine", (1.04 * sign, 1.83, 0.0))
    JOINTS["Elbow." + side] = ("Shoulder." + side, (1.47 * sign, 0.51, 0.0))
    JOINTS["Hip." + side] = ("Root", (0.39 * sign, -0.15, 0.0))
    JOINTS["Knee." + side] = ("Hip." + side, (0.48 * sign, -2.075, 0.10))
    JOINTS["Ankle." + side] = ("Knee." + side, (0.56 * sign, -3.985, 0.02))
JOINTS["GunGrip"] = ("Elbow.R", (-1.56, -1.010, 0.19))


def rig(r, name):
    # Pairs of counter-rotating pivots lower the hips slightly at contact.
    # This keeps a rotation-only rig compatible with the other models.
    r.bone("Stride", "Root", (0.0, 0.0, -2.0))
    r.bone("Pelvis", "Stride", (0.0, 0.0, 0.0))
    for joint, (parent, pivot) in JOINTS.items():
        r.bone(joint, "Pelvis" if parent == "Root" else parent, (np.array(pivot) + OFFSET) * SCALE)
    for joint in ("Pelvis", *JOINTS):
        weight = (r.material == joint).astype(float)
        if not weight.any():
            raise ValueError(f"{name} needs build_sparkman.py before rigging ({joint})")
        r.weight(joint, weight)


def _ease(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def _walk(t):
    phase = 2 * pi * t
    # The stance foot travels 0.55 m in half a second. Both legs start
    # centered, so switching to the idle action on a loop boundary is safe.
    step = sin(phase)
    dip = 0.020 * step**2
    out = {
        "Stride": (dip, 0.0, 0.0),
        "Pelvis": (-dip, 0.0, -0.022 * sin(2 * phase)),
        "Spine": (0.028 * step**2, -0.11 * step, 0.038 * sin(2 * phase)),
        "Head": (-0.022 * step**2, 0.085 * step, -0.022 * sin(2 * phase)),
    }
    for side, s in SIDES:
        swing = -s * step
        passing = max(0.0, -s * cos(phase))
        bend = 0.58 * passing**2 * _ease(min(t, 1 - t) / 0.10)
        thigh = -0.309 * swing - bend * 0.52
        out["Hip." + side] = (thigh, 0.0, 0.022 * sin(2 * phase))
        out["Knee." + side] = (bend, 0.0, 0.0)
        out["Ankle." + side] = (-thigh - bend + 0.20 * bend, 0.0, 0.0)
        out["Shoulder." + side] = (0.34 * swing, 0.0, s * 0.034 * step**2)
        out["Elbow." + side] = (-0.21 * max(0.0, -swing), 0.0, 0.0)
    return out


def _aim(seconds):
    lift = _ease(seconds / 1.1) * _ease((3.0 - seconds) / 0.85)
    cock = sin(pi * lift)
    kick = _ease((seconds - 1.55) / 0.065) * _ease((1.86 - seconds) / 0.245)
    spine = (0.044 * lift - 0.061 * kick, 0.18 * lift, 0.015 * lift)
    shoulder = (-1.34 * lift + 0.23 * cock + 0.055 * kick, -0.065 * lift, -0.12 * cock)
    elbow = (-0.31 * lift - 1.05 * cock - 0.31 * kick, -0.055 * lift, 0.0)
    # The barrel is authored pointing down at rest. Cancel body and arm
    # rotation at the palm so the muzzle points exactly along +Z on release.
    world = Rotation.identity()
    for angles in (spine, shoulder, elbow):
        world = world * Rotation.from_euler("xyz", angles)
    target = Rotation.from_rotvec([-pi / 2 * lift - 0.72 * cock - 0.105 * kick, 0.0, 0.0])
    return {
        "Spine": spine,
        "Head": (-0.07 * lift, -0.18 * lift, -0.02 * lift),
        "Shoulder.R": shoulder,
        "Elbow.R": elbow,
        "GunGrip": tuple((world.inv() * target).as_euler("xyz")),
        "Shoulder.L": (0.36 * lift, 0.05 * lift, 0.13 * lift),
        "Elbow.L": (-0.91 * lift, -0.19 * lift, 0.13 * lift),
    }


def pose(name, clip, t):
    if clip == "Walk":
        return _walk(t)
    if clip == "Raise":
        return _aim(t * 3)
    peak = sin(pi * t) ** 2
    wind = sin(2 * pi * t) * peak
    out = {}
    if clip == "Idle":
        out["Spine"] = (-0.036 * peak, 0.032 * wind, 0.009 * wind)
        out["Head"] = (0.017 * peak, -0.093 * wind, -0.023 * wind)
        for side, s in SIDES:
            out["Shoulder." + side] = (0.038 * peak, 0.014 * wind, s * 0.04 * peak)
            out["Elbow." + side] = (-0.103 * peak, 0.0, 0.0)
    elif clip == "Summon":
        out["Spine"] = (-0.12 * peak, 0.11 * wind, 0.0)
        out["Head"] = (-0.065 * peak, -0.11 * wind, 0.0)
        for side, s in SIDES:
            out["Shoulder." + side] = (0.04 * peak, -0.11 * s * peak, 0.58 * s * peak)
            out["Elbow." + side] = (-1.68 * peak, 0.54 * s * peak, 0.17 * s * peak)
    elif clip == "Attack":
        strike = _ease((t - 0.21) / 0.31) * _ease((0.96 - t) / 0.44)
        load = _ease(t / 0.2) * _ease((0.47 - t) / 0.27)
        out["Spine"] = (0.15 * strike - 0.08 * load, 0.32 * strike - 0.21 * load, 0.0)
        out["Head"] = (-0.12 * strike, -0.29 * strike + 0.16 * load, 0.0)
        out["Shoulder.R"] = (-1.61 * strike + 0.32 * load, 0.04 * strike, -0.25 * load)
        out["Elbow.R"] = (-0.14 * strike - 1.24 * load, 0.0, 0.0)
        out["Shoulder.L"] = (0.42 * strike - 0.24 * load, 0.0, 0.12 * strike)
        out["Elbow.L"] = (-0.78 * strike - 1.26 * load, 0.0, 0.0)
    return out
