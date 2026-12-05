"""D&D dice for the debate scenes: d20 and d6 in the Library style.

Run in Blender (Scripting tab or MCP):  exec(open(PATH, encoding="utf-8").read()); make_dice()
Creates collection "Dice" with objects D20 and D6 (rebuilds them if they exist).
Each die is ONE mesh: material 0 = body, material 1 = numbers (raised slightly above the faces).
Opposite faces sum to 21 (d20) and 7 (d6); 6 and 9 carry a dot.
"""
import math
import os
import bmesh
import bpy
from mathutils import Matrix, Vector

COLLECTION = "Dice"
FONT_FILE = r"C:\Windows\Fonts\georgiab.ttf"


def _material(name, color, metallic=0.0, rough=0.4):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    p = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    p.inputs["Base Color"].default_value = color
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Roughness"].default_value = rough
    # Brush strokes in the normals, if the hand-paint group exists in this file.
    ng = bpy.data.node_groups.get("HP_BrushNormal")
    if ng is not None and metallic == 0.0 and m.node_tree.nodes.get("HP_BrushNormal") is None:
        g = m.node_tree.nodes.new("ShaderNodeGroup")
        g.name = "HP_BrushNormal"
        g.label = "Brush Normal"
        g.node_tree = ng
        g.location = (p.location.x - 260, p.location.y - 320)
        m.node_tree.links.new(g.outputs["Normal"], p.inputs["Normal"])
    return m


def _font():
    if os.path.exists(FONT_FILE):
        return bpy.data.fonts.load(FONT_FILE, check_existing=True)
    return None


def _glyph_mesh(text, size, depth, max_w=None, underline=False):
    """Text -> mesh data (centred on origin, lying in XY, facing +Z).
    Shrinks the glyphs to `max_w` if the string is wider (long Roman numerals)."""
    cu = bpy.data.curves.new("DiceGlyph", "FONT")
    cu.body = text
    cu.size = size
    cu.extrude = depth
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.resolution_u = 2  # default 12 makes ~1000 faces per digit; 2 is plenty at dice scale
    f = _font()
    if f is not None:
        cu.font = f
    if underline:
        cu.underline_height = 0.06
        cu.underline_position = -0.12
        for ch in cu.body_format:
            ch.use_underline = True
    ob = bpy.data.objects.new("DiceGlyph", cu)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)
    if max_w is not None and len(me.vertices) > 0:
        xs = [v.co.x for v in me.vertices]
        ys = [v.co.y for v in me.vertices]
        w = max(xs) - min(xs)
        cx, cy = (max(xs) + min(xs)) / 2.0, (max(ys) + min(ys)) / 2.0
        k = min(1.0, max_w / w) if w > 0 else 1.0
        me.transform(Matrix.Diagonal((k, k, 1.0, 1.0)) @ Matrix.Translation((-cx, -cy, 0.0)))
    return me


ROMAN = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X",
         "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX"]


def _label(n, roman=False, has_nine=True):
    """Text for a face. Arabic 6/9 and Roman IX/XI look alike upside down, so they get a mark.
    A d6 has no 9, so its 6 stays plain (has_nine=False)."""
    if roman:
        return ROMAN[n]
    return "%d." % n if has_nine and n in (6, 9) else str(n)


def _marked(n, roman):
    return roman and n in (9, 11)


def _place(bm, me, centre, normal, up, sink):
    """Adds glyph mesh `me` onto the face: text faces along `normal`, reads upright along `up`."""
    z = normal.normalized()
    y = (up - z * up.dot(z)).normalized()
    x = y.cross(z)
    rot = Matrix((x, y, z)).transposed().to_4x4()
    mat = Matrix.Translation(centre + z * sink) @ rot
    before = set(bm.faces)
    bm.from_mesh(me)
    new_faces = [f for f in bm.faces if f not in before]
    new_verts = {v for f in new_faces for v in f.verts}
    for v in new_verts:
        v.co = mat @ v.co
    for f in new_faces:
        f.material_index = 1
    bpy.data.meshes.remove(me)


def _finish(name, bm, mats, loc, coll):
    for old_name in (name + "_Numbers", name):
        old = bpy.data.objects.get(old_name)
        if old is not None:
            bpy.data.objects.remove(old)
    # Numbers go to their own child object: Subdivision on the body would melt the glyphs.
    nb = bm.copy()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == 1], context="FACES")
    bmesh.ops.delete(nb, geom=[f for f in nb.faces if f.material_index != 1], context="FACES")
    for f in nb.faces:
        f.material_index = 0
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mats[0])
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    ob.location = loc
    nme = bpy.data.meshes.new(name + "_Numbers")
    nb.to_mesh(nme)
    nb.free()
    nme.materials.append(mats[1])
    nob = bpy.data.objects.new(name + "_Numbers", nme)
    coll.objects.link(nob)
    nob.parent = ob
    _handmade(ob, nob)
    return ob


def _texture(name, size, depth):
    t = bpy.data.textures.get(name) or bpy.data.textures.new(name, "CLOUDS")
    t.noise_scale = size
    t.noise_depth = depth
    return t


## Hand-made look, all as modifiers you can tune:
##   Subdivision (body only) -> Displace "Деформация" (broad warp) -> Displace "Хаос" (point jitter).
## Both Displace work in the body's local space, so the numbers bend together with the body.
HANDMADE = {"subdiv_levels": 2, "warp_strength": 0.018, "warp_size": 0.35, "jitter_strength": 0.006, "jitter_size": 0.05}


def _handmade(body, numbers):
    warp = _texture("Dice_Warp", HANDMADE["warp_size"], 2)
    jitter = _texture("Dice_Jitter", HANDMADE["jitter_size"], 1)
    sub = body.modifiers.new("Subdivision", "SUBSURF")
    sub.levels = HANDMADE["subdiv_levels"]
    sub.render_levels = HANDMADE["subdiv_levels"]
    # Numbers get a Simple subdivision: dense enough to follow the warp, but no melting.
    nsub = numbers.modifiers.new("Subdivision", "SUBSURF")
    nsub.subdivision_type = "SIMPLE"
    nsub.levels = 1  # level 3 meant ~400k faces per die and crashed Blender
    nsub.render_levels = 1
    for ob in (body, numbers):
        for label, tex, strength in (("Деформация", warp, HANDMADE["warp_strength"]), ("Хаос", jitter, HANDMADE["jitter_strength"])):
            d = ob.modifiers.new(label, "DISPLACE")
            d.texture = tex
            d.strength = strength
            d.mid_level = 0.5
            # The numbers are parented to the body with no offset, so LOCAL is the same space for both.
            d.texture_coords = "LOCAL"


## Numbers like a real d20: opposite faces sum to 21, and high and low numbers are spread
## so every face's three neighbours add up close to the average (no clusters like 16-17-20).
def _balanced_d20(faces, info, tries=30000):
    import random
    rng = random.Random(20)
    idx = {f: i for i, f in enumerate(faces)}
    neigh = [[idx[o] for e in f.edges for o in e.link_faces if o is not f] for f in faces]
    pairs, seen = [], set()
    for i, (_, n, _) in enumerate(info):
        if i in seen:
            continue
        j = min(range(20), key=lambda k: info[k][1].dot(n))
        pairs.append((i, j))
        seen.update((i, j))

    def layout(order, flips):
        nums = [0] * 20
        for (i, j), v, f in zip(pairs, order, flips):
            nums[i], nums[j] = (v, 21 - v) if f else (21 - v, v)
        return nums

    def score(nums):
        return sum((sum(nums[k] for k in neigh[i]) - 31.5) ** 2 for i in range(20))

    best, best_s = None, float("inf")
    for _ in range(tries):
        order = list(range(1, 11))
        rng.shuffle(order)
        nums = layout(order, [rng.random() < 0.5 for _ in pairs])
        s = score(nums)
        if s < best_s:
            best, best_s = nums, s
    return best


def make_d20(coll, loc, radius=0.32, roman=False, name="D20"):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=radius)
    bm.faces.ensure_lookup_table()
    faces = list(bm.faces)
    info = [(f.calc_center_median().copy(), f.normal.copy(), f.verts[0].co.copy()) for f in faces]
    numbers = _balanced_d20(faces, info)
    edges = list(bm.edges)
    bmesh.ops.bevel(bm, geom=edges + list(bm.verts), offset=0.018, segments=2, profile=0.5, affect="EDGES")
    for i, (c, n, v0) in enumerate(info):
        me = _glyph_mesh(_label(numbers[i], roman), 0.135, 0.006, max_w=0.16, underline=_marked(numbers[i], roman))
        _place(bm, me, c, n, v0 - c, 0.004)
    body = _material("Dice_D20", (0.32, 0.05, 0.045, 1.0), rough=0.35)
    gold = _material("Dice_Gold", (1.0, 0.76, 0.33, 1.0), metallic=1.0, rough=0.28)
    return _finish(name, bm, [body, gold], loc, coll), numbers


def make_d6(coll, loc, size=0.4, roman=False, name="D6"):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=size)
    bm.faces.ensure_lookup_table()
    info = [(f.calc_center_median().copy(), f.normal.copy()) for f in bm.faces]
    bmesh.ops.bevel(bm, geom=list(bm.edges) + list(bm.verts), offset=0.045, segments=3, profile=0.5, affect="EDGES")
    # Standard layout: 1 opposite 6, 2 opposite 5, 3 opposite 4.
    by_dir = {(0, 0, 1): 1, (0, 0, -1): 6, (0, -1, 0): 2, (0, 1, 0): 5, (1, 0, 0): 3, (-1, 0, 0): 4}
    for c, n in info:
        key = tuple(int(round(v)) for v in n)
        num = by_dir[key]
        up = Vector((0, 1, 0)) if abs(n.z) > 0.5 else Vector((0, 0, 1))
        me = _glyph_mesh(_label(num, roman, has_nine=False), 0.22, 0.006, max_w=0.28)
        _place(bm, me, c, n, up, 0.004)
    body = _material("Dice_Ivory", (0.86, 0.8, 0.66, 1.0), rough=0.4)
    ink = _material("Dice_Ink", (0.04, 0.03, 0.03, 1.0), rough=0.5)
    return _finish(name, bm, [body, ink], loc, coll)


def make_dice(origin=(-6.0, -1.0, 0.0), roman=False):
    """Arabic set: D20, D6. Roman set (roman=True): D20_Roman, D6_Roman, placed 1 m further along -Y."""
    coll = bpy.data.collections.get(COLLECTION)
    if coll is None:
        coll = bpy.data.collections.new(COLLECTION)
        bpy.context.scene.collection.children.link(coll)
    ox, oy, oz = origin
    suffix = "_Roman" if roman else ""
    if roman:
        oy -= 1.0
    d20, numbers = make_d20(coll, (ox, oy, oz + 0.32), roman=roman, name="D20" + suffix)
    d6 = make_d6(coll, (ox + 0.9, oy, oz + 0.2), roman=roman, name="D6" + suffix)
    return {"d20": d20.name, "d6": d6.name, "d20_faces": numbers,
            "opposite_ok": all(a + b == 21 for a, b in zip(sorted(numbers)[:10], sorted(numbers, reverse=True)[:10]))}
