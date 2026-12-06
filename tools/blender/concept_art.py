import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))

import bpy
from mathutils import Vector

import lookdev_models as lm

args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = Path(args[0] if args else "out/concept_art")
BOARDS = Path("docs/concept_art")
ONLY = set(args[1:])
SAMPLES = 40
RES = (1280, 720)

lm.MATERIALS.update(
    {
        "rock": (0.13, 0.12, 0.11),
        "bronze": (0.42, 0.30, 0.15),
        "bone": (0.72, 0.68, 0.58),
        "veil": (0.70, 0.67, 0.60),
        "mustard": (0.55, 0.42, 0.14),
        "ochre": (0.52, 0.36, 0.18),
        "apron": (0.33, 0.35, 0.28),
        "straw": (0.50, 0.42, 0.25),
        "ash": (0.08, 0.075, 0.07),
        "backdrop": (0.30, 0.29, 0.27),
    }
)
lm.MATERIALS["flame"] = (1.0, 0.32, 0.05)
EMISSIVE = {"window_lit", "flame", "lueur"}


def build(builder, loc=(0, 0, 0), rot_z=0.0, scale=1.0):
    before = set(bpy.data.objects)
    builder()
    created = set(bpy.data.objects) - before
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.collection.objects.link(pivot)
    for obj in created:
        if obj.parent is None:
            obj.parent = pivot
    pivot.location = loc
    pivot.rotation_euler = (0, 0, math.radians(rot_z))
    pivot.scale = (scale, scale, scale)
    return pivot


def grime_materials():
    for mat in bpy.data.materials:
        if mat.name in EMISSIVE or mat.name == "fog" or not mat.use_nodes:
            continue
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        bsdf = nodes["Principled BSDF"]
        base = tuple(bsdf.inputs["Base Color"].default_value)
        coord = nodes.new("ShaderNodeTexCoord")
        noise = nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 3.0
        noise.inputs["Detail"].default_value = 8.0
        links.new(coord.outputs["Object"], noise.inputs["Vector"])
        ramp = nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.35
        ramp.color_ramp.elements[0].color = tuple(c * 0.55 for c in base[:3]) + (1,)
        ramp.color_ramp.elements[1].position = 0.75
        ramp.color_ramp.elements[1].color = base
        links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
        links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
        bump = nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.25
        fine = nodes.new("ShaderNodeTexNoise")
        fine.inputs["Scale"].default_value = 40.0
        links.new(coord.outputs["Object"], fine.inputs["Vector"])
        links.new(fine.outputs["Fac"], bump.inputs["Height"])
        links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])


def world(color, strength, fog_density, fog_color=(0.6, 0.62, 0.65), anisotropy=0.3):
    w = bpy.data.worlds.new("world")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes["Background"].inputs[0].default_value = (*color, 1)
    nt.nodes["Background"].inputs[1].default_value = strength
    if fog_density > 0:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 4, 11))
        box = bpy.context.active_object
        box.scale = (70, 70, 24)
        mat = bpy.data.materials.new("fog")
        nodes = mat.node_tree.nodes
        nodes.remove(nodes["Principled BSDF"])
        vol = nodes.new("ShaderNodeVolumePrincipled")
        vol.inputs["Density"].default_value = fog_density
        vol.inputs["Color"].default_value = (*fog_color, 1)
        vol.inputs["Anisotropy"].default_value = anisotropy
        mat.node_tree.links.new(vol.outputs[0], nodes["Material Output"].inputs["Volume"])
        box.data.materials.append(mat)


def light(kind, loc, energy, color, size=0.2, target=None, angle=None):
    data = bpy.data.lights.new("light", kind)
    data.energy = energy
    data.color = color
    if kind == "SUN":
        data.angle = math.radians(angle or 3)
    elif kind == "AREA":
        data.size = size
    else:
        data.shadow_soft_size = size
    obj = bpy.data.objects.new("light", data)
    bpy.context.collection.objects.link(obj)
    obj.location = loc
    if target is not None:
        obj.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    return obj


def camera(loc, target, lens=28):
    cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    bpy.context.collection.objects.link(cam)
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    bpy.context.scene.camera = cam


def render(name, exposure=0.0, res=None):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.cycles.volume_step_rate = 4.0
    scene.cycles.max_bounces = 4
    scene.render.resolution_x, scene.render.resolution_y = res or RES
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = exposure
    scene.render.filepath = str(OUT / f"{name}.png")
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.render.render(write_still=True)


def flame_light(loc, energy=120.0, scale=1.0):
    lm.ball(loc, (0.08 * scale, 0.08 * scale, 0.16 * scale), "flame", segments=6, rings=4)
    light("POINT", (loc[0], loc[1], loc[2] + 0.1), energy, (1.0, 0.5, 0.18), size=0.08 * scale)


def lueur_light(loc, energy=60.0, size=0.2):
    light("POINT", loc, energy, (0.45, 0.72, 1.0), size=size)


# Characters: built at the origin, facing +Y (Godot -Z), feet at z=0.


def robe(height, r_bottom, r_top, mat):
    lm.segment((0, 0, 0), (0, 0, height), r_bottom, mat, r1=r_top, verts=12)


def arm(shoulder, hand, mat, r=0.055):
    lm.segment(shoulder, hand, r, mat, r1=r * 0.8)


def head(z, mat="skin", s=1.0):
    lm.ball((0, 0.01, z), (0.11 * s, 0.12 * s, 0.13 * s), mat)


def brim_hat(z, radius, crown, mat):
    lm.segment((0, 0, z), (0, 0, z + 0.02), radius, mat, verts=14)
    lm.segment((0, 0, z), (0, 0, z + crown), 0.13, mat, r1=0.11, verts=10)


def legs(height, mat, boots="leather", spread=0.11):
    for dx in (-spread, spread):
        lm.segment((dx, 0, 0), (dx, 0, height), 0.075, mat, r1=0.095)
        lm.box((dx, 0.04, 0.07), (0.13, 0.27, 0.14), boots)


def voyante():
    robe(1.45, 0.38, 0.17, "cloth_dark")
    lm.ball((0, 0, 1.38), (0.22, 0.16, 0.1), "cloth_dark")
    head(1.58)
    lm.segment((0, -0.02, 1.78), (0, -0.05, 0.7), 0.15, "veil", r1=0.36, verts=12)
    lm.ball((0, 0.0, 1.62), (0.16, 0.17, 0.2), "veil")
    arm((0.18, 0, 1.36), (0.12, 0.28, 1.12), "cloth_dark")
    arm((-0.18, 0, 1.36), (-0.1, 0.28, 1.12), "cloth_dark")
    lm.segment((0.01, 0.3, 1.1), (0.01, 0.3, 1.24), 0.025, "bone", verts=8)
    flame_light((0.01, 0.3, 1.28), energy=6, scale=0.5)


def chasseur():
    legs(0.85, "cloth_dark")
    lm.segment((0, 0, 0.45), (0, 0, 1.45), 0.3, "leather", r1=0.22, verts=10)
    lm.ball((0, 0, 1.38), (0.27, 0.17, 0.11), "leather")
    lm.segment((0, 0, 1.3), (0, 0, 1.46), 0.15, "mustard", r1=0.12, verts=10)
    head(1.6)
    brim_hat(1.68, 0.36, 0.2, "cloth_dark")
    lm.box((0.2, 0.0, 1.92), (0.03, 0.02, 0.35), "bone", rot=(0, -0.6, 0))
    arm((0.27, 0, 1.38), (0.3, 0.1, 1.0), "leather")
    arm((-0.27, 0, 1.38), (-0.22, 0.12, 1.5), "leather")
    lm.segment((-0.22, -0.4, 1.0), (-0.24, 0.35, 1.85), 0.02, "metal", verts=6)
    lm.box((-0.22, -0.38, 0.98), (0.06, 0.25, 0.12), "wood", rot=(0.85, 0, 0))
    lm.box((0.15, -0.18, 1.0), (0.16, 0.1, 0.2), "leather")


def petite_fille():
    legs(0.45, "cloth", spread=0.07)
    robe(0.95, 0.28, 0.14, "ochre")
    head(1.05, s=0.95)
    lm.segment((0, -0.02, 1.0), (0, -0.04, 1.28), 0.17, "ochre", r1=0.05, verts=10)
    lm.ball((0, -0.01, 1.07), (0.15, 0.15, 0.17), "ochre")
    arm((0.14, 0, 0.88), (0.18, 0.12, 0.62), "ochre", r=0.04)
    arm((-0.14, 0, 0.88), (-0.12, 0.14, 0.65), "ochre", r=0.04)
    lm.ball((-0.12, 0.18, 0.6), (0.06, 0.05, 0.09), "straw")
    lm.ball((-0.12, 0.18, 0.7), (0.04, 0.04, 0.045), "cloth")


def medecin():
    robe(1.45, 0.4, 0.2, "cloth_dark")
    lm.ball((0, 0, 1.4), (0.25, 0.18, 0.1), "cloth_dark")
    lm.ball((0, 0, 1.58), (0.12, 0.13, 0.14), "leather")
    lm.segment((0, 0.08, 1.56), (0, 0.45, 1.45), 0.065, "bone", r1=0.006, verts=8)
    for dx in (-0.05, 0.05):
        lm.ball((dx, 0.11, 1.62), (0.035, 0.02, 0.035), "window_lit", segments=6, rings=4)
    brim_hat(1.68, 0.36, 0.22, "cloth_dark")
    arm((0.22, 0, 1.38), (0.3, 0.2, 1.0), "cloth_dark")
    lm.segment((0.3, 0.25, 0.0), (0.3, 0.2, 1.2), 0.015, "wood", verts=6)
    arm((-0.22, 0, 1.38), (-0.25, 0.08, 0.98), "cloth_dark")


def apothicaire():
    legs(0.8, "cloth")
    lm.segment((0, 0, 0.6), (0, 0, 1.4), 0.3, "cloth", r1=0.24, verts=10)
    lm.box((0, 0.2, 0.85), (0.4, 0.06, 0.8), "apron")
    head(1.55)
    lm.ball((0, 0, 1.66), (0.14, 0.14, 0.08), "apron")
    arm((0.25, 0, 1.35), (0.28, 0.1, 0.95), "cloth")
    arm((-0.25, 0, 1.35), (-0.15, 0.25, 1.1), "cloth")
    lm.segment((-0.15, 0.3, 1.08), (-0.15, 0.3, 1.25), 0.04, "window_lit", verts=8)
    lm.segment((0.3, 0, 1.35), (-0.25, 0, 0.8), 0.02, "leather", verts=6)
    for i in range(4):
        lm.segment((-0.3 + i * 0.05, -0.2, 0.75), (-0.3 + i * 0.05, -0.2, 0.92), 0.025, "bone", verts=6)
    lm.box((-0.22, -0.2, 0.8), (0.28, 0.14, 0.2), "leather")


def sonneur():
    legs(0.7, "cloth_dark")
    lm.segment((0, -0.05, 0.6), (0, 0.08, 1.3), 0.3, "cloth", r1=0.22, verts=10)
    lm.ball((0, -0.12, 1.3), (0.3, 0.25, 0.22), "cloth")
    lm.ball((0, 0.18, 1.35), (0.11, 0.12, 0.13), "skin")
    arm((0.24, 0.05, 1.25), (0.3, 0.3, 0.95), "cloth")
    arm((-0.24, 0.05, 1.25), (-0.2, 0.25, 0.9), "cloth")
    lm.segment((0.3, 0.32, 0.92), (0.3, 0.32, 0.82), 0.02, "wood", verts=6)
    lm.segment((0.3, 0.32, 0.82), (0.3, 0.32, 0.62), 0.04, "bronze", r1=0.11, verts=12)
    lm.segment((-0.2, 0.25, 0.88), (-0.25, 0.3, 0.0), 0.012, "straw", verts=5)


def garde():
    legs(0.85, "cloth_dark")
    lm.segment((0, 0, 0.75), (0, 0, 1.45), 0.24, "metal", r1=0.26, verts=10)
    lm.ball((0, 0, 0.8), (0.28, 0.2, 0.2), "cloth")
    lm.ball((0, 0, 1.4), (0.3, 0.18, 0.11), "metal")
    head(1.6)
    lm.ball((0, 0, 1.68), (0.17, 0.2, 0.11), "metal")
    lm.segment((0, -0.2, 1.68), (0, 0.2, 1.68), 0.03, "metal", verts=6)
    lm.segment((0, 0, 1.75), (0, -0.05, 1.86), 0.03, "metal", r1=0.0, verts=6)
    arm((0.28, 0, 1.38), (0.32, 0.15, 1.15), "metal")
    arm((-0.28, 0, 1.38), (-0.3, 0.05, 1.0), "cloth")
    lm.segment((0.34, 0.18, 0.0), (0.34, 0.18, 2.4), 0.022, "wood", verts=6)
    lm.segment((0.34, 0.18, 2.4), (0.34, 0.42, 2.4), 0.018, "metal", verts=6)
    lm.box((0.34, 0.42, 2.18), (0.17, 0.17, 0.26), "metal")
    flame_light((0.34, 0.42, 2.18), energy=60, scale=0.8)


def mineur():
    legs(0.8, "cloth")
    lm.segment((0, 0, 0.7), (0, 0.05, 1.4), 0.25, "leather", r1=0.24, verts=10)
    lm.ball((0, 0.03, 1.38), (0.27, 0.17, 0.11), "leather")
    head(1.56)
    lm.ball((0, 0, 1.64), (0.15, 0.16, 0.09), "leather")
    lm.box((0, -0.24, 1.15), (0.36, 0.22, 0.5), "straw")
    lm.lueur_chunk(0.0, -0.24, 1.45, 0.12, random.Random(3))
    lueur_light((0, -0.24, 1.6), energy=8, size=0.1)
    arm((0.25, 0, 1.35), (0.32, 0.18, 1.0), "leather")
    arm((-0.25, 0, 1.35), (-0.28, 0.1, 1.0), "leather")
    lm.segment((0.32, 0.2, 1.0), (0.32, 0.2, 0.1), 0.022, "wood", verts=6)
    lm.segment((0.32, 0.0, 0.12), (0.32, 0.45, 0.2), 0.03, "metal", r1=0.005, verts=6)


ROLES = [
    ("Voyante", voyante),
    ("Chasseur", chasseur),
    ("Petite Fille", petite_fille),
    ("Médecin à bec", medecin),
    ("Apothicaire", apothicaire),
    ("Sonneur", sonneur),
    ("Garde", garde),
    ("Mineur", mineur),
]


def rongeur():
    lm.build_rongeur()
    for i in range(5):
        y = -0.1 + i * 0.13
        bpy.ops.mesh.primitive_torus_add(major_radius=0.36, minor_radius=0.025, location=(0, y, 1.2 + i * 0.03))
        rib = bpy.context.active_object
        rib.rotation_euler = (math.radians(90), 0, 0)
        rib.scale = (1.0, 0.85, 1.0)
        rib.data.materials.append(bpy.data.materials["skin_pale"])


def crowd(center, radius, count, rng, facing_center=True):
    figures = [voyante, chasseur, medecin, apothicaire, sonneur, garde, mineur]
    for i in range(count):
        a = 2 * math.pi * i / count + rng.uniform(-0.15, 0.15)
        r = radius + rng.uniform(-0.4, 0.4)
        loc = (center[0] + r * math.cos(a), center[1] + r * math.sin(a), 0)
        rot = math.degrees(a) + 90 if facing_center else rng.uniform(0, 360)
        build(figures[i % len(figures)], loc, rot)


# Locations


def bell_tower(x, y):
    lm.box((x, y, 7), (4.2, 4.2, 14), "stone")
    for z in (4, 8.5):
        lm.box((x, y - 2.12, z), (0.5, 0.1, 1.2), "window_dark")
    for dx, dy in ((-1.8, -1.8), (1.8, -1.8), (-1.8, 1.8), (1.8, 1.8)):
        lm.box((x + dx, y + dy, 16), (0.35, 0.35, 4), "timber")
    lm.box((x, y, 14.1), (4.4, 4.4, 0.2), "timber")
    lm.box((x, y, 17.9), (4.4, 4.4, 0.25), "timber")
    for side in (-1, 1):
        lm.box((x, y + side * 1.8, 15.4), (3.6, 0.15, 0.15), "timber", rot=(0, 0.6 * side, 0))
    lm.segment((x, y, 17.6), (x, y, 16.6), 0.25, "bronze", r1=0.8, verts=16)
    lm.ball((x, y, 16.7), (0.12, 0.12, 0.12), "bronze")
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=3.6, depth=7, location=(x, y, 21.5), rotation=(0, 0, math.pi / 4))
    lm._finish(bpy.context.active_object, "roof")
    lm.segment((x, y, 25), (x, y, 26.5), 0.05, "metal", verts=6)
    lm.box((x, y - 2.15, 1.4), (1.4, 0.2, 2.8), "wood")
    lm.box((x, y - 2.2, 2.9), (1.8, 0.3, 0.3), "stone")


def square(rng):
    lm.cobbles(-14, 14, -14, 16, rng)
    lm.house(-9, 5, -14, -8, 3, +1, rng)
    lm.house(-9, 5, -8, -2, 2, +1, rng)
    lm.house(-9, 5, -2, 4, 3, +1, rng, ruined=True)
    lm.house(-9, 5, 4, 10, 3, +1, rng)
    lm.house(9, 5, -14, -7, 2, -1, rng)
    lm.house(9, 5, -7, -1, 3, -1, rng)
    lm.house(9, 5, -1, 5, 3, -1, rng)
    lm.house(9, 5, 5, 10, 2, -1, rng, ruined=True)
    lm.box((-6, 13, 4), (8, 1.5, 8), "stone")
    lm.box((6, 13, 4), (8, 1.5, 8), "stone")
    bell_tower(0, 12.5)


def pyre(x, y, lit):
    lm.segment((x, y, 0), (x, y, 4.2), 0.12, "wood", verts=8)
    lm.box((x, y, 3.0), (1.2, 0.12, 0.12), "wood")
    rng = random.Random(5)
    for ring in range(4):
        r = 1.6 - ring * 0.35
        for i in range(14 - ring * 2):
            a = 2 * math.pi * i / (14 - ring * 2) + ring * 0.2
            p0 = (x + r * math.cos(a), y + r * math.sin(a), ring * 0.28)
            p1 = (x + 0.25 * math.cos(a), y + 0.25 * math.sin(a), ring * 0.28 + 0.9)
            lm.segment(p0, p1, rng.uniform(0.06, 0.1), "ash" if lit else "wood", verts=6)
    for i in range(10):
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(1.4, 2.0)
        lm.segment((x + r * math.cos(a), y + r * math.sin(a), 0.12), (x + (r + 0.3) * math.cos(a + 0.4), y + (r + 0.3) * math.sin(a + 0.4), 0.12), 0.12, "straw", verts=6)
    if lit:
        for i in range(9):
            a = 2 * math.pi * i / 9
            r = rng.uniform(0.2, 0.9)
            base = (x + r * math.cos(a), y + r * math.sin(a), 0.6)
            lm.segment(base, (base[0] * 0.9 + x * 0.1, base[1] * 0.9 + y * 0.1, rng.uniform(2.0, 3.6)), rng.uniform(0.2, 0.35), "flame", r1=0.0, verts=6)
        light("POINT", (x, y, 1.6), 9000, (1.0, 0.45, 0.15), size=1.0)
        light("POINT", (x, y, 3.2), 3000, (1.0, 0.55, 0.2), size=0.8)


def scene_square_dawn():
    lm.reset()
    rng = random.Random(11)
    square(rng)
    pyre(0, 3, lit=False)
    crowd((0, 3), 4.2, 9, rng)
    grime_materials()
    world((0.5, 0.55, 0.6), 0.7, 0.008, fog_color=(0.8, 0.8, 0.82))
    light("SUN", (0, 0, 30), 6.0, (1.0, 0.8, 0.6), target=(8, -6, 24), angle=3)
    camera((-3.5, -13, 2.2), (0.5, 8, 7.5), lens=22)
    render("lieu_beffroi_aube", exposure=0.3)


def scene_square_pyre():
    lm.reset()
    rng = random.Random(11)
    square(rng)
    pyre(0, 3, lit=True)
    crowd((0, 3), 5.0, 11, rng)
    for x, y in ((-8.6, -4), (8.6, 2), (-8.6, 7)):
        flame_light((x, y, 2.6), energy=80)
    grime_materials()
    world((0.008, 0.01, 0.02), 1.0, 0.03, fog_color=(0.7, 0.7, 0.72))
    light("SUN", (0, 0, 30), 0.08, (0.5, 0.6, 0.9), target=(-6, 20, 0))
    camera((4.5, -12, 1.6), (-0.5, 6, 5.5), lens=22)
    render("lieu_bucher_nuit", exposure=-0.5)


def rock(loc, scale, rng):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, location=loc)
    obj = bpy.context.active_object
    obj.scale = scale
    tex = bpy.data.textures.new("rock", "CLOUDS")
    tex.noise_scale = 1.2
    mod = obj.modifiers.new("disp", "DISPLACE")
    mod.texture = tex
    mod.strength = 1.4
    mod.texture_coords = "GLOBAL"
    lm._finish(obj, "rock", smooth=True)


def headframe(x, y):
    for dx in (-1.6, 1.6):
        lm.segment((x + dx, y - 1.5, 0), (x + dx * 0.25, y, 9), 0.18, "timber", verts=6)
        lm.segment((x + dx, y + 1.5, 0), (x + dx * 0.25, y, 9), 0.18, "timber", verts=6)
    lm.box((x, y, 9), (1.4, 0.5, 0.3), "timber")
    bpy.ops.mesh.primitive_torus_add(major_radius=1.3, minor_radius=0.08, location=(x, y, 9.5))
    wheel = bpy.context.active_object
    wheel.rotation_euler = (0, math.radians(90), 0)
    lm._finish(wheel, "timber")
    for a in range(4):
        lm.box((x, y, 9.5), (0.08, 2.5, 0.08), "timber", rot=(a * math.pi / 4, 0, 0))
    lm.segment((x, y - 1.2, 9.5), (x, y - 1.2, 1.0), 0.02, "straw", verts=4)
    lm.box((x, y - 1.2, 0.8), (0.8, 0.8, 0.6), "wood")


def scene_mine():
    lm.reset()
    rng = random.Random(7)
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
    lm._finish(bpy.context.active_object, "cobble")
    for loc, sc in (((-7, 9, 2), (6, 4, 6)), ((7, 10, 3), (6, 4, 7)), ((0, 14, 5), (9, 4, 7)), ((-14, 4, 1), (5, 5, 4)), ((13, 4, 1.5), (4, 5, 5))):
        rock(loc, sc, rng)
    for dx in (-1.6, 1.6):
        lm.box((dx, 6.6, 1.7), (0.35, 0.35, 3.4), "timber", rot=(0, dx * -0.04, 0))
    lm.box((0, 6.6, 3.5), (4.2, 0.45, 0.4), "timber")
    lm.box((0, 8.5, 1.7), (3.0, 3.4, 3.4), "window_dark")
    for x in (-0.6, 0.6):
        lm.box((x, 0, 0.06), (0.08, 20, 0.08), "metal")
    for y in range(-8, 9):
        lm.box((0, y * 0.9 + 1, 0.03), (1.7, 0.2, 0.06), "wood")
    lm.box((0, 3.5, 0.75), (1.4, 2.0, 0.8), "wood")
    for dy in (-0.7, 0.7):
        for dx in (-0.6, 0.6):
            lm.segment((dx - 0.05, 3.5 + dy, 0.28), (dx + 0.05, 3.5 + dy, 0.28), 0.24, "metal", verts=10)
    for i in range(7):
        lm.lueur_chunk(rng.uniform(-0.45, 0.45), 3.5 + rng.uniform(-0.7, 0.7), 1.2, 0.2, rng)
    lueur_light((0, 3.5, 1.7), energy=250, size=0.5)
    for i in range(6):
        lueur_light((rng.uniform(-1, 1), 8 + i * 0.6, 1.0), energy=200, size=0.3)
    for _ in range(18):
        side = rng.choice((-1, 1))
        lm.lueur_chunk(side * rng.uniform(2.4, 6), rng.uniform(4.5, 6.5), rng.uniform(0.1, 0.6), rng.uniform(0.15, 0.3), rng)
    lueur_light((-3, 5.0, 3.0), energy=60, size=1.0)
    lueur_light((3.5, 5.0, 2.0), energy=60, size=1.0)
    headframe(6.5, 1.5)
    build(mineur, (-1.8, 1.0, 0), 200)
    build(garde, (2.0, -1.0, 0), 160)
    for i in range(5):
        lm.lueur_chunk(rng.uniform(-3, 3), rng.uniform(-2, 4), 0.06, 0.12, rng)
    grime_materials()
    world((0.08, 0.09, 0.13), 0.6, 0.018, fog_color=(0.7, 0.75, 0.82))
    light("SUN", (0, 0, 30), 0.3, (0.7, 0.7, 0.85), target=(10, 20, 2), angle=10)
    camera((-4.5, -8.5, 1.9), (0.5, 6, 2.6), lens=26)
    render("lieu_mine_lueur", exposure=0.2)


def scene_street_rongeur():
    lm.reset()
    torches = lm.build_street()
    for x, y, z in torches:
        sign = 1 if x < 0 else -1
        light("POINT", (x + sign * 0.25, y, z + 0.2), 60, (1.0, 0.5, 0.18), size=0.08)
    lueur_light((1.3, 15.0, 1.3), energy=150, size=0.4)
    build(rongeur, (1.0, 12.8, 0), 200)
    build(garde, (-1.5, 6.0, 0), 15)
    grime_materials()
    world((0.005, 0.008, 0.016), 1.0, 0.035, fog_color=(0.65, 0.68, 0.72))
    light("SUN", (0, 0, 30), 0.12, (0.5, 0.6, 0.9), target=(3, 20, 0))
    camera((-1.9, -1.0, 1.55), (0.6, 12.5, 1.0), lens=32)
    render("lieu_rue_nuit", exposure=0.0)


def backdrop():
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
    lm._finish(bpy.context.active_object, "backdrop")


def scene_lineup():
    lm.reset()
    backdrop()
    spacing = 1.35
    x0 = -spacing * (len(ROLES) - 1) / 2 - 0.8
    for i, (_, builder) in enumerate(ROLES):
        build(builder, (x0 + i * spacing, 0, 0), 180)
    build(rongeur, (x0 + len(ROLES) * spacing + 1.0, 0.3, 0), 250)
    grime_materials()
    world((0.22, 0.22, 0.23), 1.0, 0.0)
    light("AREA", (-4, -7, 6), 900, (1.0, 0.9, 0.78), size=6, target=(0, 0, 1))
    light("AREA", (2, 6, 4), 1500, (0.55, 0.72, 1.0), size=8, target=(0, 0, 1))
    camera((0.9, -13.8, 1.3), (0.9, 0, 1.0), lens=35)
    render("personnages_roles", exposure=0.0, res=(1920, 640))


def scene_rongeur_sheet():
    lm.reset()
    backdrop()
    build(rongeur, (-1.9, 0.5, 0), 270)
    build(rongeur, (2.0, 0, 0), 150)
    build(petite_fille, (-0.2, 1.2, 0), 200, scale=1.0)
    grime_materials()
    world((0.02, 0.025, 0.035), 0.4, 0.015, fog_color=(0.6, 0.7, 0.8))
    light("AREA", (0, 5, 3), 1800, (0.45, 0.72, 1.0), size=6, target=(0, 0, 1))
    light("AREA", (-5, -6, 4), 250, (0.9, 0.85, 0.8), size=4, target=(0, 0, 1))
    camera((0.2, -9.5, 1.3), (0.2, 0, 0.95), lens=40)
    render("rongeur_planche", exposure=0.0)


SCENES = {
    "lieu_beffroi_aube": scene_square_dawn,
    "lieu_bucher_nuit": scene_square_pyre,
    "lieu_mine_lueur": scene_mine,
    "lieu_rue_nuit": scene_street_rongeur,
    "personnages_roles": scene_lineup,
    "rongeur_planche": scene_rongeur_sheet,
}

LINEUP_LABELS = [(90, "Voyante"), (270, "Chasseur"), (455, "Petite Fille"), (630, "Médecin à bec"), (815, "Apothicaire"), (1000, "Sonneur"), (1180, "Garde"), (1370, "Mineur"), (1700, "Rongeur")]
PLACES = [
    ("lieu_beffroi_aube", "Le beffroi et la place du conseil, à l'aube"),
    ("lieu_bucher_nuit", "Le bûcher, la nuit du vote"),
    ("lieu_mine_lueur", "L'entrée de la mine de Lueur"),
    ("lieu_rue_nuit", "Une ruelle, la nuit : le Rongeur près du puits"),
]


def boards():
    from PIL import Image, ImageDraw, ImageFont

    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 26)
    BOARDS.mkdir(parents=True, exist_ok=True)
    w, h = RES
    board = Image.new("RGB", (w * 2, (h + 44) * 2), (16, 16, 16))
    draw = ImageDraw.Draw(board)
    for i, (name, caption) in enumerate(PLACES):
        x, y = (i % 2) * w, (i // 2) * (h + 44)
        draw.text((x + 14, y + 8), caption, fill=(230, 230, 225), font=font)
        board.paste(Image.open(OUT / f"{name}.png").convert("RGB"), (x, y + 44))
    board.save(BOARDS / "planche_lieux.jpg", quality=88)
    lineup = Image.open(OUT / "personnages_roles.png").convert("RGB")
    sheet = Image.new("RGB", (lineup.width, lineup.height + 50), (16, 16, 16))
    sheet.paste(lineup, (0, 0))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 20)
    for x, label in LINEUP_LABELS:
        tw = draw.textlength(label, font=font)
        draw.text((x - tw / 2, lineup.height + 10), label, fill=(230, 230, 225), font=font)
    sheet.save(BOARDS / "planche_personnages.jpg", quality=88)
    Image.open(OUT / "rongeur_planche.png").convert("RGB").save(BOARDS / "planche_rongeur.jpg", quality=88)


if __name__ == "__main__":
    for name, scene in SCENES.items():
        if not ONLY or name in ONLY:
            scene()
    if not ONLY:
        boards()
