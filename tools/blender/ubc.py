from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parent / "third_party" / "quaternius_ubc"
SIDES = {"l": "L", "r": "R"}
SPINE = {
    "root": "root",
    "pelvis": "DEF-hips",
    "spine_01": "DEF-spine.001",
    "spine_02": "DEF-spine.002",
    "spine_03": "DEF-spine.003",
    "neck_01": "DEF-neck",
    "Head": "DEF-head",
}
LIMBS = {
    "clavicle": "DEF-shoulder",
    "upperarm": "DEF-upper_arm",
    "lowerarm": "DEF-forearm",
    "hand": "DEF-hand",
    "thigh": "DEF-thigh",
    "calf": "DEF-shin",
    "foot": "DEF-foot",
    "ball": "DEF-toe",
    "ball_leaf": "DEF-toe",
}
FINGERS = {"index": "f_index", "middle": "f_middle", "ring": "f_ring", "pinky": "f_pinky", "thumb": "thumb"}


def ual_name(name):
    if name in SPINE:
        return SPINE[name]
    stem, side = name.rsplit("_", 1)
    side = SIDES[side]
    if stem in LIMBS:
        return f"{LIMBS[stem]}.{side}"
    finger, joint = stem.split("_", 1)
    joint = min(int(joint.split("_")[0]), 3)
    return f"DEF-{FINGERS[finger]}.0{joint}.{side}"


def _import(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    heads = {b.name: arm.matrix_world @ b.head_local for b in arm.data.bones}
    meshes = []
    for o in new:
        if o.type != "MESH" or not o.vertex_groups:
            continue
        o.modifiers.clear()
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
        meshes.append(o)
    for o in new:
        if o not in meshes:
            bpy.data.objects.remove(o)
    for o in meshes:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return meshes, heads


def conform(obj, ue_heads, rig):
    ual = {b.name: rig.matrix_world @ b.head_local for b in rig.data.bones}
    names = {g.index: g.name for g in obj.vertex_groups}
    offsets = {}
    for i, name in names.items():
        target = ual_name(name)
        src = ue_heads[name]
        if name.endswith("leaf_l") or name.endswith("leaf_r") or "_04_" in name:
            parent = name.replace("_04_leaf", "_03").replace("ball_leaf", "ball")
            src = ue_heads[parent]
            target = ual_name(parent)
        offsets[i] = ual[target] - src
    for v in obj.data.vertices:
        total = sum(g.weight for g in v.groups)
        if total <= 0:
            continue
        d = Vector()
        for g in v.groups:
            d += offsets[g.group] * (g.weight / total)
        v.co += d
    merged = {}
    for v in obj.data.vertices:
        acc = {}
        for g in v.groups:
            target = ual_name(names[g.group])
            acc[target] = acc.get(target, 0.0) + g.weight
        merged[v.index] = acc
    obj.vertex_groups.clear()
    groups = {b.name: obj.vertex_groups.new(name=b.name) for b in rig.data.bones}
    for idx, acc in merged.items():
        for name, w in acc.items():
            if w > 0:
                groups[name].add([idx], min(1.0, w), "REPLACE")


def load(rig, sex="Male", extras=()):
    meshes, heads = _import(ROOT / f"Superhero_{sex}_FullBody.gltf")
    for name in extras:
        more, _ = _import(ROOT / "hair" / f"{name}.gltf")
        meshes += more
    for o in meshes:
        conform(o, heads, rig)
    return meshes


def segment_point(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return a + ab * t


def reshape(obj, rig, factors):
    segs = {}
    for b in rig.data.bones:
        segs[b.name] = (rig.matrix_world @ b.head_local, rig.matrix_world @ b.tail_local)
    names = {g.index: g.name for g in obj.vertex_groups}
    for v in obj.data.vertices:
        total = 0.0
        d = Vector()
        for g in v.groups:
            name = names[g.group]
            f = factors.get(name)
            if f is None or g.weight <= 0:
                continue
            a, b = segs[name]
            axis = segment_point(v.co, a, b)
            d += (axis + (v.co - axis) * f - v.co) * g.weight
            total += g.weight
        if total > 0:
            v.co += d
