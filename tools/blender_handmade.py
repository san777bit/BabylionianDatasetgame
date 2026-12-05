"""Hand-made, slightly wonky high-poly versions of every model, for baking onto the low-poly.

Run in Blender (Scripting tab or MCP):  exec(open(PATH, encoding="utf-8").read())
  apply("pieces")  pieces + bosses          apply("halls", wing=1..4)  one wing of halls
  remove()         strips all HM_* modifiers

Nothing is applied: each object keeps its low-poly mesh and gets a modifier stack
  HM_Subdivision -> HM_Деформация (broad warp) -> HM_Хаос (small point jitter).
Viewport levels stay low (halls 0, pieces 1); render/bake levels are high (2).
Displacement is a vector field of position (RGB -> XYZ), so the same point always moves the
same way: hard edges and split vertices do not crack open.
"""
import bpy

PREFIX = "HM_"

# Per category: subdivision type, viewport/render levels, warp and jitter (strength, noise size).
## Readability: big, slow warp (lean, bend) is strong; small jitter stays modest.
PROFILES = {
    "pieces": {"type": "CATMULL_CLARK", "view": 1, "render": 2, "warp": (0.07, 0.7), "jitter": (0.01, 0.08), "crease_deg": 45},
    "halls": {"type": "SIMPLE", "view": 0, "render": 2, "warp": (0.2, 2.5), "jitter": (0.03, 0.4), "crease_deg": None},
}
PIECES = ["Plane", "Plane.001", "Plane.002", "Cylinder.001", "Queen", "King",
          "Boss_Rook_Archivist", "Boss_Bishop_Commentator", "Boss_Knight_Heretic", "Boss_Queen_Censor"]


def _texture(name, size, depth):
    t = bpy.data.textures.get(name) or bpy.data.textures.new(name, "CLOUDS")
    t.noise_scale = size
    t.noise_depth = depth
    t.cloud_type = "COLOR"  # RGB output drives XYZ displacement
    return t


def _targets(category, wing=None):
    if category == "pieces":
        out = []
        for name in PIECES:
            root = bpy.data.objects.get(name)
            if root is None:
                continue
            out.append(root)
            out.extend(c for c in root.children_recursive if c.type == "MESH")
        return out
    return [o for o in bpy.data.objects
            if o.type == "MESH" and o.name.startswith("W%d_Hall_" % wing) and not o.name.endswith("_v1")
            and o.visible_get()]


## Sharp profile edges (crown points, rings, steps) get full crease so Subdivision keeps them;
## the soft edges between lathe facets (20-40 deg on these pieces) are left to smooth out.
def mark_creases(ob, threshold_deg):
    import bmesh
    import math
    me = ob.data
    if "crease_edge" not in me.attributes:
        me.attributes.new("crease_edge", "FLOAT", "EDGE")
        me["hm_crease_added"] = True
    bm = bmesh.new()
    bm.from_mesh(me)
    layer = bm.edges.layers.float.get("crease_edge")
    marked = 0
    for e in bm.edges:
        sharp = len(e.link_faces) != 2 or math.degrees(e.calc_face_angle(0.0)) >= threshold_deg
        e[layer] = 1.0 if sharp else 0.0
        marked += sharp
    bm.to_mesh(me)
    bm.free()
    me.update()
    return marked


def _strip(ob):
    for m in list(ob.modifiers):
        if m.name.startswith(PREFIX):
            ob.modifiers.remove(m)


def apply(category, wing=None):
    p = PROFILES[category]
    tag = category if wing is None else "%s_w%d" % (category, wing)
    warp = _texture("HM_Warp_" + category, p["warp"][1], 2)
    jitter = _texture("HM_Jitter_" + category, p["jitter"][1], 1)
    done = []
    for ob in _targets(category, wing):
        _strip(ob)
        if p["crease_deg"] is not None:
            mark_creases(ob, p["crease_deg"])
        sub = ob.modifiers.new(PREFIX + "Subdivision", "SUBSURF")
        sub.subdivision_type = p["type"]
        sub.levels = p["view"]
        sub.render_levels = p["render"]
        for label, tex, (strength, _size) in (("Деформация", warp, p["warp"]), ("Хаос", jitter, p["jitter"])):
            d = ob.modifiers.new(PREFIX + label, "DISPLACE")
            d.texture = tex
            d.direction = "RGB_TO_XYZ"
            d.texture_coords = "GLOBAL"  # parts of one model (boss + chains) warp as one piece
            d.strength = strength
            d.mid_level = 0.5
        done.append(ob.name)
    return {"group": tag, "objects": len(done), "viewport_faces": viewport_faces(done)}


def viewport_faces(names=None):
    dg = bpy.context.evaluated_depsgraph_get()
    total = 0
    for o in bpy.data.objects:
        if o.type != "MESH" or (names is not None and o.name not in names) or not o.visible_get():
            continue
        total += len(o.evaluated_get(dg).data.polygons)
    return total


def remove():
    n = 0
    for o in bpy.data.objects:
        if o.type == "MESH":
            before = len(o.modifiers)
            _strip(o)
            n += before - len(o.modifiers)
            if o.data.get("hm_crease_added") and "crease_edge" in o.data.attributes:
                o.data.attributes.remove(o.data.attributes["crease_edge"])
                del o.data["hm_crease_added"]
    return {"removed_modifiers": n}
