import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import hero  # noqa: E402
from hero import box, draped_skirt, fabric, finish, folds, legs, make_part, ragged_hem, ring, rod, shell, solidify, twist  # noqa: E402
from mathutils import Vector  # noqa: E402

GAUNT = {**hero.LEAN, "DEF-spine.002": 0.88, "DEF-spine.003": 0.9}
_skin_outfit = hero.skin_outfit


def smooth_skin(low, lows, body, rig, repeat=12):
    ids, offset = [], 0
    for o in lows:
        n = len(o.data.vertices)
        if o.get("smooth"):
            ids.extend(range(offset, offset + n))
        offset += n
    _skin_outfit(low, lows, body, rig)
    if not ids:
        return
    bpy.ops.object.select_all(action="DESELECT")
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    for v in low.data.vertices:
        v.select = False
    for i in ids:
        low.data.vertices[i].select = True
    low.data.use_paint_mask_vertex = True
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.5, repeat=repeat)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    low.data.use_paint_mask_vertex = False



def bowl(name, center, radius=0.07, depth=0.045):
    rings = []
    for i in range(7):
        t = i / 6
        r = radius * math.sin(0.25 + t * (math.pi / 2 - 0.25))
        rings.append((center.x, center.y, center.z - depth * math.cos(t * math.pi / 2), r, r))
    body = hero.loft(name, [(center.x, center.y, center.z - depth - 0.002, 0.001, 0.001)] + rings, seg=20)
    solidify(body, 0.006)
    for v in body.data.vertices:
        r = v.co - center
        v.co = center + Vector((-r.z, r.y, r.x))
    return body


def villageois():
    hero.skin_outfit = smooth_skin
    rig = hero.start()
    b = hero.base(rig, "Male", "Hair_SimpleParted", "Eyebrows_Regular", beard="Hair_Beard", slim=GAUNT, skin=(0.9, 0.74, 0.63), hair_rgb=(0.17, 0.12, 0.08))
    body = b["body"]
    hero.face_shape([body] + b["hair"], rig, nose=0.01, brow=0.006, hollow=-0.01, cheekbones=0.006, jaw=0.003)
    tunic_m = fabric("Tunic", (0.56, 0.45, 0.3), "rough_linen", tile=0.25, dirt=0.5, cloth=1.0)
    hood_m = fabric("Hood", (0.4, 0.3, 0.29), "caban", tile=0.35, dirt=0.45, cloth=1.0)
    trouser_m = fabric("Trousers", (0.28, 0.24, 0.2), "caban", tile=0.3, dirt=0.6, cloth=1.0)
    wrap_m = fabric("Wraps", (0.58, 0.52, 0.42), "rough_linen", tile=0.15, dirt=0.65, cloth=1.0)
    leather_m = fabric("Leather", (0.36, 0.23, 0.12), "brown_leather", tile=0.3, roughness=0.62, dirt=0.35, wear=0.3, cloth=0.5)
    rope_m = fabric("Rope", (0.55, 0.45, 0.3), "rough_linen", tile=0.08, dirt=0.4, cloth=0.6)
    wood_m = fabric("Wood", (0.36, 0.24, 0.13), "brown_leather", tile=0.6, roughness=0.65, wear=0.25)
    lows = []

    legs(body, lows, trouser_m, leather_m)
    lows[0]["smooth"] = True
    for s in (-1, 1):
        shin = shell(body, "ShinWraps", lambda c, s=s: 0.2 < c.z < 0.5 and c.x * s > 0, lambda co: 0.03 + 0.012 * max(0.0, co.z - 0.3) / 0.16, cuts=(((0, 0, 0.49), (0, 0, -1)), ((0, 0, 0.22), (0, 0, 1))))
        lows.append(make_part(shin, lambda o: folds(o, 0.004, 30, 4.0, seed=2.0 + s, ridged=False), wrap_m, decimate=0.4))

    tunic = shell(body, "Tunic", lambda c: 0.92 < c.z < 1.56 and abs(c.x) < 0.5, lambda co: 0.024, cuts=(((0.49, 0, 0), (-1, 0, 0)), ((-0.49, 0, 0), (1, 0, 0)), ((0, 0, 1.49), (0, 0, -1))), smooth_iter=20)
    lows.append(make_part(tunic, lambda o: folds(o, 0.015, 9, 0.4, seed=7.0), tunic_m, decimate=0.3))
    lows[-1]["smooth"] = True
    skirt = draped_skirt("TunicSkirt", [(0, 0.012, 1.0, 0.19, 0.15), (0, 0.02, 0.86, 0.235, 0.185), (0, 0.025, 0.66, 0.27, 0.21), (0, 0.025, 0.5, 0.285, 0.22)], 0.62, [body], seed=17.0, slit=0.04)
    lows.append(make_part(skirt, lambda o: folds(o, 0.013, 8, 0.3, seed=17.0), tunic_m, decimate=0.18, subdiv=0))
    lows[-1]["skirt"] = True

    hood = shell(body, "Hood", lambda c: 1.3 < c.z < 1.53 and abs(c.x) < 0.3 and not (c.z > 1.45 and abs(c.x) < 0.09 and c.y < 0.0), lambda co: 0.035 + 0.025 * max(0.0, co.y) / 0.1 + 0.015 * max(0.0, co.z - 1.45) / 0.08, smooth_iter=12)
    ragged_hem(hood, 1.4, depth=0.1, amount=0.55, seed=5.0, freq=13.0)
    solidify(hood, 0.01)
    lows.append(make_part(hood, lambda o: folds(o, 0.012, 11, 0.6, seed=19.0), hood_m, decimate=0.3))
    lows[-1]["smooth"] = True
    cowl = hero.loft("HoodBack", [(0, 0.1, 1.48, 0.11, 0.06), (0, 0.15, 1.45, 0.13, 0.07), (0, 0.17, 1.38, 0.11, 0.06), (0, 0.155, 1.33, 0.05, 0.03)], seg=20)
    lows.append(make_part(cowl, lambda o: folds(o, 0.01, 12, 0.8, seed=21.0), hood_m, decimate=0.6, subdiv=2))

    belt = ring("RopeBelt", 1.0, 0.205, 0.168, 0.022)
    lows.append(make_part(belt, lambda o: twist(o, 200.0, 0.003), rope_m, subdiv=1))
    knot = Vector((0.08, -0.17, 0.99))
    for i, (dx, length) in enumerate(((0.0, 0.12), (0.025, 0.09))):
        lows.append(make_part(rod("RopeEnd", knot + Vector((dx, 0, 0)), knot + Vector((dx + 0.02, -0.03, -length)), 0.009, 0.007, verts=6), lambda o, i=i: twist(o, 260.0, 0.002), rope_m, subdiv=1, bone="DEF-hips"))
    pouch = box("Pouch", (0.21, 0.04, 0.92), (0.07, 0.1, 0.11), bevel=0.02)
    lows.append(make_part(pouch, lambda o: folds(o, 0.004, 22, 1.0, seed=3.0), leather_m, subdiv=1, bone="DEF-hips"))
    cup = bowl("Bowl", Vector((-0.24, 0.1, 0.93)))
    lows.append(make_part(cup, None, wood_m, subdiv=1, bone="DEF-hips"))
    for s in (-1, 1):
        wrap = shell(body, "Wraps", lambda c, s=s: 0.46 < c.x * s < 0.64 and c.z > 1.3, lambda co: 0.012, cuts=(((s * 0.46, 0, 0), (s, 0, 0)), ((s * 0.63, 0, 0), (-s, 0, 0))))
        lows.append(make_part(wrap, lambda o: folds(o, 0.004, 30, 4.0, seed=6.0, ridged=False), wrap_m, decimate=0.5))
    hero.bend_actions({"DEF-spine.003": ((1, 0, 0), 6.0), "DEF-neck": ((1, 0, 0), -4.0)})
    finish("villageois", "Villageois", rig, b, lows, lambda c: (c.z > 1.47 and not (c.z < 1.53 and abs(c.x) > 0.09)) or abs(c.x) > 0.62, 1.74 / 1.83)


if __name__ == "__main__":
    villageois()
