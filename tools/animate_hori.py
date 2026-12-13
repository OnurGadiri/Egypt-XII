"""Rebuild just the Walk and Run actions on the existing Hori armature in Blender."""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Quaternion as Q, Vector as V

X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
FPS = 30
rig = bpy.data.objects["Hori"]
bones = rig.data.bones
rest = {bone.name: bone.matrix_local.to_quaternion() for bone in bones}


def curve(phase, keys):
    """Cubic Hermite interpolation. Slopes are per full gait cycle."""
    for (a, y0, v0), (b, y1, v1) in zip(keys, keys[1:]):
        if phase <= b:
            t = (phase - a) / (b - a)
            s = t * t * (3 - 2 * t)
            return y0 + (y1 - y0) * s + (b - a) * t * (1 - t) * (v0 * (1 - t) - v1 * t)
    return keys[-1][1]


def foot_curve(phase, running):
    # Blender's +Y points backwards. During stance the contact point moves
    # exactly one stride per cycle relative to the character's moving root.
    if running:
        # A shorter support fraction keeps the foot under the hips as speed rises.
        length, strike, release, width = 3.12, -.235, .265, .053
        angles = [(0, -.051, .52), (.063, 0, 0), (.13, 0, 0),
                  (.18, .21, 7.6), (release, .97, 8.1), (.43, 1.38, 0), (.63, 1.015, -3.1),
                  (.805, .345, -4.6), (.941, -.085, 0), (1, -.051, .52)]
    else:
        length, strike, release, width = 1.4, -.322, .60, .071
        angles = [(0, -.209, 1.75), (.115, 0, 0), (.365, 0, 0),
                  (.47, .157, 2.9), (release, .691, 4.1), (.657, .796, 0),
                  (.793, .123, -3.3), (.94, -.242, 0), (1, -.209, 1.75)]
    yaw = .045 if running else .079

    def support(t):
        # Rock the sandal about its heel on landing and the tip on push-off.
        # The last 6 mm of the sole curve up at the toe.
        alpha = curve(t, angles)
        c, s = math.cos(alpha), math.sin(alpha)
        pivot, depth = (.074, .087) if alpha < 0 else (-.228, .081)
        roll = pivot * (1 - c) - depth * s
        h = max(.087 * c - .074 * s, .087 * c + .173 * s, .081 * c + .228 * s)
        return strike + t * length + roll * math.cos(yaw), h + .002, width - roll * math.sin(yaw)

    if phase <= release:
        y, z, x = support(phase)
    else:
        start, end = support(release), support(0)
        if running:
            back = [(.378, .534, 0), (.53, .387, -1.91), (.7, .011, -2.34),
                    (.848, -.27, -1.44), (.93, -.33, 0)]
            high = [(.399, .446, 1.51), (.518, .536, 0), (.70, .384, -1.09),
                    (.865, .209, -1.04), (.955, .13, -.99)]
        else:
            back = [(.632, .431, 0), (.744, .196, -3.43), (.843, -.176, -3.29),
                    (.948, -.354, 0)]
            high = [(.663, .238, 0), (.758, .161, -.98), (.834, .118, 0),
                    (.932, .132, 0)]
        y = curve(phase, [(release, start[0], 1.09 if running else .58), *back, (1, end[0], length - .05)])
        z = curve(phase, [(release, start[1], .74 if running else .58), *high, (1, end[1], -.57 if running else -.20)])
        x = curve(phase, [(release, start[2], .026), (release + (1-release)*.34, width+.021, 0), (1, end[2], 0)])
    return x, y, z, curve(phase, angles), yaw


def aim(name, direction):
    bone = bones[name]
    return (bone.tail_local - bone.head_local).rotation_difference(direction.normalized())


def legs(pose, offset, side, prefix, phase, running):
    x, y, z, alpha, yaw = foot_curve(phase, running)
    thigh, calf = prefix + "UpLeg", prefix + "Leg"
    hips = bones["Hips"].head_local
    socket = hips + offset + pose["Hips"] @ (bones[thigh].head_local - hips)
    delta = V((side*x, y, z)) - socket
    axis = delta.normalized()
    a, b = bones[thigh].length, bones[calf].length
    distance = min(delta.length, a + b - .0018)
    projected = (distance**2 + a*a - b*b) / (2*distance)
    pole = V((side*.094, -1, 0))
    pole = (pole - axis * pole.dot(axis)).normalized()
    knee = axis * projected + pole * math.sqrt(max(0, a*a - projected**2))
    pose[thigh] = aim(thigh, knee)
    pose[calf] = aim(calf, axis*distance - knee)
    pose[prefix+"Foot"] = Q(Z, side*yaw) @ Q(X, alpha)
    pose[prefix+"ToeBase"] = pose[prefix+"Foot"]
    return delta.length - distance


def arms(pose, side, prefix, t, running, chest):
    # The elbow leads the wrist. Wrist height and arm spacing vary during swing.
    phase = math.tau * t
    swing = math.cos(phase + (.52 if running else .13))
    if running:
        upper = .224 + .716*swing + .036*math.sin(2*phase)
        flex = 1.39 - .18*math.cos(phase+.08) + .084*math.sin(2*phase+.32)
        lateral = .225 - .045*swing
        inward = -.166 + .113*swing
    else:
        upper = .067 + .333*swing + .022*math.sin(2*phase)
        flex = .338 - .131*math.cos(phase-.37) + .042*math.sin(2*phase-.94)
        lateral = .214 - .015*swing
        inward = .037 + .054*swing
    pose[prefix+"Shoulder"] = chest @ Q(Y, side*(.041+.025*swing))
    pose[prefix+"Arm"] = aim(prefix+"Arm", V((side*lateral, math.sin(upper), -math.cos(upper))))
    lower = upper - flex
    fore = V((side*inward, math.sin(lower), -math.cos(lower))).normalized()
    pose[prefix+"ForeArm"] = aim(prefix+"ForeArm", fore)
    hand = prefix+"Hand"
    direction = Q(X, (.034 if running else .079)*math.sin(phase-.24)) @ fore
    base = aim(hand, direction)
    across = base @ (bones[hand+"Index1"].head_local - bones[hand+"Pinky1"].head_local)
    across = (across - direction*direction.dot(across)).normalized()
    edge = direction.cross(X).normalized()
    twist = math.atan2(direction.dot(across.cross(edge)), across.dot(edge))
    twist += side * (-.23 + .072*swing)
    pose[hand] = Q(direction, twist) @ base
    hinge = Q(direction, twist) @ across
    for digit, amount in (("Index", .81), ("Middle", .95), ("Ring", 1.), ("Pinky", 1.09)):
        for i, bend in enumerate((.61, 1.42, 2.1) if running else (.395, .912, 1.22), 1):
            pose[hand+digit+str(i)] = Q(hinge, -side * amount * bend) @ pose[hand]
    for i in range(1, 4):
        pose[hand+"Thumb"+str(i)] = Q(direction, side*(.26 if running else .105)) @ pose[hand]


def frame(t, running):
    p = math.tau*t
    weight = math.sin(p + (.39 if running else -.11))
    bob = (-.051 - .037*math.cos(2*p-1.64) if running
           else -.036 - .021*math.cos(2*p-.72))
    offset = V(((.015 if running else .031)*weight, 0, bob))
    turn = -(.128 if running else .095) * math.cos(p + (.46 if running else .09))
    lean = (.214 if running else .054) + (.018 if running else .008)*math.sin(2*p-.48)
    counter = (.15 if running else .108) * math.cos(p + (.38 if running else .02))
    pose = {"Hips": Q(Z, turn) @ Q(Y, -.042*weight)}
    pose["Spine"] = Q(Z, turn*.41) @ Q(X, .32*lean) @ Q(Y, -.012*weight)
    pose["Spine1"] = Q(Z, .43*counter) @ Q(X, .72*lean) @ Q(Y, .018*weight)
    pose["Spine2"] = Q(Z, counter) @ Q(X, lean) @ Q(Y, .032*weight)
    pose["Neck"] = Q(Z, counter*.39) @ Q(X, lean*.47)
    pose["Head"] = Q(Z, counter*.14) @ Q(X, .018+.008*math.cos(2*p)) @ Q(Y, .009*weight)
    pose["Eyelids"] = pose["Head"]
    pose["Scarf"] = pose["Spine2"] @ Q(X, (.296 if running else .117)+.041*math.sin(2*p-.5)) @ Q(Y, .068*math.sin(p-.37))
    error = 0
    for side, label, phase in [(1,"Left",t),(-1,"Right",(t+.5)%1)]:
        error = max(error, legs(pose, offset, side, label, phase, running))
        arms(pose, side, label, phase, running, pose["Spine2"])
    return offset, pose, error


def bake(name, count):
    old = bpy.data.actions.get(name)
    if old:
        bpy.data.actions.remove(old)
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    rig.animation_data.action = action
    previous = {}
    peak = 0.
    # glTF time starts at frame zero. Repeat the initial pose only at the loop end.
    for index in range(count+1):
        offset, pose, error = frame((index % count) / count, name == "Run")
        peak = max(error, peak)
        for key, rotation in pose.items():
            bone = rig.pose.bones[key]
            rel = pose[bone.parent.name].inverted() @ rotation if bone.parent else rotation
            value = rest[key].inverted() @ rel @ rest[key]
            if key in previous:
                value.make_compatible(previous[key])
            previous[key] = value
            bone.rotation_mode = "QUATERNION"
            bone.rotation_quaternion = value
            bone.keyframe_insert(data_path="rotation_quaternion", frame=index, group=key)
            if key == "Hips":
                bone.location = rest[key].inverted() @ offset
                bone.keyframe_insert(data_path="location", frame=index, group=key)
    print(name, "maximum reach correction in mm:", round(1000*peak, 2))


if __name__ == "__main__":
    scene = bpy.context.scene
    assert scene.render.fps == FPS
    rig.animation_data.action = bpy.data.actions["Idle"]
    bake("Walk", 30)
    bake("Run", 18)
    rig.animation_data.action = bpy.data.actions["Idle"]
    scene.frame_set(1)
    if "--" in sys.argv:
        out = Path(sys.argv[sys.argv.index("--")+1]).resolve()
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(out), compress=True)
