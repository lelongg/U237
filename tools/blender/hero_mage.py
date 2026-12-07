import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import hero  # noqa: E402
from hero import box, draped_skirt, fabric, finish, folds, legs, make_part, ragged_hem, ring, rod, shell, solidify  # noqa: E402
from hero_villageois import smooth_skin  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

ELF = {**hero.LEAN, "DEF-spine.002": 0.92, "DEF-spine.003": 0.94}


def sigil_image(path, size=256):
    from PIL import Image, ImageDraw

    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    gold = (206, 158, 72, 255)
    c = size / 2
    for i in range(16):
        a = math.tau * i / 16
        r0, r1 = size * 0.2, size * (0.47 if i % 2 == 0 else 0.36)
        w = 0.05 if i % 2 == 0 else 0.035
        d.polygon([(c + math.cos(a - w) * r0, c + math.sin(a - w) * r0), (c + math.cos(a) * r1, c + math.sin(a) * r1), (c + math.cos(a + w) * r0, c + math.sin(a + w) * r0)], fill=gold)
    d.ellipse([c - size * 0.2, c - size * 0.2, c + size * 0.2, c + size * 0.2], outline=gold, width=max(2, size // 40))
    d.ellipse([c - size * 0.13, c - size * 0.13, c + size * 0.13, c + size * 0.13], outline=gold, width=max(2, size // 60))
    d.ellipse([c - size * 0.04, c - size * 0.04, c + size * 0.04, c + size * 0.04], fill=gold)
    img.save(path)
    return path


def fit_hair(body, hairs, gap=0.012, grow=1.06):
    top = max(v.co.z for v in body.data.vertices)
    for h in hairs:
        zs = [v.co.z for v in h.data.vertices]
        xs = [v.co.x for v in h.data.vertices]
        ys = [v.co.y for v in h.data.vertices]
        c = Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, max(zs)))
        lift = top + gap - max(zs)
        for v in h.data.vertices:
            r = v.co - c
            v.co = c + Vector((r.x * grow, r.y * grow, r.z * grow)) + Vector((0, 0, lift))


def grimoire(center, cover_m, page_m, gold_m, angle=0.0):
    parts = []
    w, h, t = 0.05, 0.16, 0.21
    parts.append((box("GrimoireCover", center, (w, h, t), bevel=0.008), cover_m))
    parts.append((box("GrimoirePages", center + Vector((0.0, 0.006, 0.0)), (w - 0.012, h - 0.004, t - 0.016), bevel=0.002), page_m))
    for dy in (-1, 1):
        for dz in (-1, 1):
            parts.append((box("GrimoireCorner", center + Vector((0.0, dy * (h / 2 - 0.012), dz * (t / 2 - 0.012))), (w + 0.006, 0.03, 0.03), bevel=0.004), gold_m))
    parts.append((rod("GrimoireBoss", center + Vector((-w / 2 - 0.004, 0, 0)), center + Vector((-w / 2 - 0.014, 0, 0)), 0.03, 0.022, verts=12), gold_m))
    parts.append((box("GrimoireClasp", center + Vector((0.0, -h / 2 - 0.004, 0.0)), (w + 0.008, 0.012, 0.04), bevel=0.003), gold_m))
    turn = Matrix.Rotation(angle, 4, "Z")
    for p, _ in parts:
        hero.apply_mods(p)
        for v in p.data.vertices:
            v.co = center + turn @ (p.matrix_world @ v.co - center)
        p.matrix_world = Matrix()
    return parts


def mage():
    hero.skin_outfit = smooth_skin
    rig = hero.start()
    b = hero.base(rig, "Male", "Hair_Long", "Eyebrows_Regular", slim=ELF, skin=(0.98, 0.88, 0.8), hair_rgb=(0.78, 0.66, 0.42))
    body = b["body"]
    fit_hair(body, [h for h in b["hair"] if h.name.startswith("Hair_Long")])
    hero.pointed_ears(body, rig, 0.075)
    hero.face_shape([body] + b["hair"], rig, nose=0.006, nose_width=-0.004, cheekbones=0.008, hollow=-0.006, jaw=-0.006, chin=0.004, brow=0.003)
    sigil = sigil_image(Path(bpy.app.tempdir or "/tmp") / "sigil_mage.png")
    navy = (0.17, 0.2, 0.42)
    robe_m = fabric("Robe", navy, "caban", tile=0.35, dirt=0.4, cloth=1.0, decal=(sigil, (0.0, 0.74), 0.5))
    mantle_m = fabric("Mantle", (0.12, 0.13, 0.28), "caban", tile=0.35, dirt=0.35, cloth=1.0)
    sash_m = fabric("Sash", (0.62, 0.45, 0.2), "rough_linen", tile=0.2, dirt=0.3, cloth=0.8)
    trouser_m = fabric("Trousers", (0.2, 0.19, 0.22), "caban", tile=0.3, dirt=0.5, cloth=1.0)
    leather_m = fabric("Leather", (0.26, 0.17, 0.11), "brown_leather", tile=0.3, roughness=0.58, dirt=0.3, wear=0.25, cloth=0.5)
    cover_m = fabric("Cover", (0.32, 0.1, 0.07), "brown_leather", tile=0.25, roughness=0.55, dirt=0.25, wear=0.35, cloth=0.4)
    page_m = fabric("Pages", (0.78, 0.7, 0.52), "rough_linen", tile=0.05, dirt=0.4, cloth=0.3)
    gold_m = fabric("Gold", (0.85, 0.62, 0.28), None, roughness=0.35, metallic=0.95, dirt=0.25, wear=0.5)
    lows = []

    legs(body, lows, trouser_m, leather_m)
    lows[0]["smooth"] = True

    def robe_off(co):
        return 0.024 + 0.05 * max(0.0, abs(co.x) - 0.42) / 0.18

    robe = shell(body, "Robe", lambda c: 0.92 < c.z < 1.56 and abs(c.x) < 0.6, robe_off, cuts=(((0.59, 0, 0), (-1, 0, 0)), ((-0.59, 0, 0), (1, 0, 0)), ((0, 0, 1.5), (0, 0, -1))), smooth_iter=20)
    ragged_hem_x(robe, 0.52, depth=0.07, seed=3.0)
    lows.append(make_part(robe, lambda o: folds(o, 0.012, 9, 0.4, seed=5.0), robe_m, decimate=0.3))
    lows[-1]["smooth"] = True
    skirt = draped_skirt("RobeSkirt", [(0, 0.012, 1.0, 0.19, 0.15), (0, 0.02, 0.8, 0.25, 0.2), (0, 0.025, 0.55, 0.3, 0.24), (0, 0.03, 0.3, 0.33, 0.27), (0, 0.03, 0.1, 0.35, 0.29)], 0.24, [body], seed=23.0, slit=0.035, split=0.6)
    lows.append(make_part(skirt, lambda o: folds(o, 0.013, 8, 0.3, seed=23.0), robe_m, decimate=0.18, subdiv=0))
    lows[-1]["skirt"] = True

    mantle = shell(body, "Mantle", lambda c: 1.26 < c.z < 1.53 and abs(c.x) < 0.3 and not (c.z > 1.45 and abs(c.x) < 0.085 and c.y < 0.0), lambda co: 0.032 + 0.02 * max(0.0, co.y) / 0.1 + 0.012 * max(0.0, co.z - 1.45) / 0.08, smooth_iter=12)
    ragged_hem(mantle, 1.36, depth=0.1, amount=0.45, seed=8.0, freq=10.0)
    solidify(mantle, 0.01)
    lows.append(make_part(mantle, lambda o: folds(o, 0.01, 11, 0.6, seed=29.0), mantle_m, decimate=0.3))
    lows[-1]["smooth"] = True

    lows.append(make_part(ring("Sash", 1.0, 0.205, 0.168, 0.06), lambda o: folds(o, 0.004, 20, 1.0, seed=31.0), sash_m, subdiv=1))
    amulet = Vector((0.0, -0.16, 1.3))
    lows.append(make_part(rod("Amulet", amulet, amulet + Vector((0, -0.012, 0)), 0.035, 0.03, verts=14), None, gold_m, subdiv=1, bone="DEF-spine.003"))
    lows.append(make_part(rod("AmuletGem", amulet + Vector((0, -0.012, 0)), amulet + Vector((0, -0.02, 0)), 0.012, 0.006, verts=10), None, cover_m, subdiv=1, bone="DEF-spine.003"))
    for p, m in grimoire(Vector((-0.12, 0.19, 0.86)), cover_m, page_m, gold_m, math.radians(-75)):
        lows.append(make_part(p, None, m, subdiv=0, bone="DEF-hips"))
    lows.append(make_part(rod("GrimoireStrap", Vector((-0.1, 0.16, 0.99)), Vector((-0.12, 0.18, 0.95)), 0.008, verts=6), None, leather_m, subdiv=0, bone="DEF-hips"))
    finish("mage", "Mage", rig, b, lows, lambda c: c.z > 1.5 or abs(c.x) > 0.58, 1.0)


def ragged_hem_x(obj, beyond, depth=0.07, seed=1.0):
    import bmesh
    from mathutils import noise

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    drop = []
    for f in bm.faces:
        c = f.calc_center_median()
        k = (abs(c.x) - beyond) / depth
        if k <= 0:
            continue
        n = noise.noise(Vector((c.y * 14 + seed, c.z * 14, 0.7))) * 0.5 + 0.5
        if n < 0.55 * min(1.0, k):
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


if __name__ == "__main__":
    mage()
