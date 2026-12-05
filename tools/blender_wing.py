"""Feather generator for the wing being modelled (object "Cube" is left untouched).

Run in Blender (Scripting tab or MCP):  exec(open(PATH, encoding="utf-8").read()); build()
Creates collection "Wing_Gen":
  Wing_Arm           Bezier curve along the leading edge (fitted to the top of "Cube"). Edit it freely.
  Wing_FeatherShape  one feather: pointed, slightly cupped, with a raised shaft. Edit it freely.
  Wing_Feathers      Geometry Nodes: three tiers of feathers instanced along Wing_Arm.

Each tier is a "WingTier" group node in the Wing_Feathers modifier tree, with its own sliders:
  Count, Start/End (part of the arm, 0..1), Length Min/Max (short at the shoulder, long at the end),
  Length Curve (how fast they grow), Angle Start/End in degrees within the wing plane
  (0 = hang straight down, 90 = sweep straight back), Width, Depth (layer offset so tiers
  overlap), Jitter (random tilt, degrees), Seed, Drop (roots start this far below the arm).
"""
import math
import bmesh
import bpy
from mathutils import Vector

COLL = "Wing_Gen"
SRC = "Cube"

# name: (count, start, end, len_min, len_max, len_curve, ang_start, ang_end, width, depth, jitter, drop)
# Sized for a wing ~4.7 m long and ~2.6 m tall: coverts hug the arm, secondaries start lower and
# fill the body of the wing, primaries are the longest and sweep back.
TIERS = {
    "Кроющие": (34, 0.0, 0.6, 0.6, 0.9, 1.0, 20.0, 50.0, 1.8, -0.06, 5.0, 0.0),
    "Второстепенные": (14, 0.0, 0.55, 1.6, 2.1, 1.0, 15.0, 35.0, 1.6, 0.0, 4.0, 0.35),
    "Маховые": (9, 0.45, 1.0, 2.2, 3.2, 0.7, 50.0, 85.0, 1.4, 0.06, 3.0, 0.2),
}


def _coll():
    c = bpy.data.collections.get(COLL)
    if c is None:
        c = bpy.data.collections.new(COLL)
        bpy.context.scene.collection.children.link(c)
    return c


def _replace(name, data):
    old = bpy.data.objects.get(name)
    if old is not None:
        bpy.data.objects.remove(old)
    ob = bpy.data.objects.new(name, data)
    _coll().objects.link(ob)
    return ob


## Leading edge as fractions of Cube's bounding box (x along the wing, z up):
## shoulder low on the left, rising to the wrist bend at ~40%, then a long gentle line to the tip.
ARM_SHAPE = [(0.03, 0.55), (0.2, 0.9), (0.4, 1.0), (0.7, 0.95), (1.0, 0.98)]


def make_arm():
    """Bezier along the leading edge, laid out over Cube's bounds (a fit to the mesh zig-zags
    across the gap between the arch and the long feathers)."""
    src = bpy.data.objects[SRC]
    ws = [src.matrix_world @ v.co for v in src.data.vertices]
    xmin, xmax = min(p.x for p in ws), max(p.x for p in ws)
    zmin, zmax = min(p.z for p in ws), max(p.z for p in ws)
    y = sum(p.y for p in ws) / len(ws)
    pts = [Vector((xmin + (xmax - xmin) * fx, y, zmin + (zmax - zmin) * fz)) for fx, fz in ARM_SHAPE]
    cu = bpy.data.curves.get("Wing_Arm") or bpy.data.curves.new("Wing_Arm", "CURVE")
    cu.splines.clear()
    cu.dimensions = "3D"
    sp = cu.splines.new("BEZIER")
    sp.bezier_points.add(len(pts) - 1)
    for bp, p in zip(sp.bezier_points, pts):
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    return _replace("Wing_Arm", cu)


def make_feather(segments=14):
    """Feather 1 unit long along +X from the origin; blade in the XZ plane (wing plane), cupped in Y."""
    me = bpy.data.meshes.get("Wing_FeatherShape") or bpy.data.meshes.new("Wing_FeatherShape")
    bm = bmesh.new()
    rows = []
    for i in range(segments + 1):
        u = i / segments
        # Wide near the base, long taper to a sharp tip; the trailing vane is broader than the leading one.
        w = 0.22 * math.sin(math.pi * min(1.0, u * 1.15 + 0.05)) ** 0.7 * (1.0 - u) ** 0.35
        cup = -0.05 * (u ** 2)            # curls back along its length
        shaft = 0.012 * (1.0 - u)         # raised quill down the middle
        rows.append([
            bm.verts.new((u, cup - 0.015, w * 0.75)),   # leading vane
            bm.verts.new((u, cup + shaft, 0.0)),        # shaft
            bm.verts.new((u, cup - 0.015, -w * 1.15)),  # trailing vane
        ])
    for a, b in zip(rows, rows[1:]):
        for j in range(2):
            bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
    bm.to_mesh(me)
    bm.free()
    ob = _replace("Wing_FeatherShape", me)
    src = bpy.data.objects[SRC]
    ob.location = src.location + Vector((0, -2.0, -2.0))
    sol = ob.modifiers.new("Thickness", "SOLIDIFY")
    sol.thickness = 0.012
    for p in me.polygons:
        p.use_smooth = True
    return ob


def _link(nt, a, b):
    nt.links.new(a, b)


def _inp(node, name, kind=None):
    for s in node.inputs:
        if s.name == name and s.enabled and (kind is None or s.type == kind):
            return s
    raise KeyError(name)


def _out(node, name, kind=None):
    for s in node.outputs:
        if s.name == name and s.enabled and (kind is None or s.type == kind):
            return s
    raise KeyError(name)


def tier_group():
    name = "WingTier"
    ng = bpy.data.node_groups.get(name)
    if ng is not None:
        bpy.data.node_groups.remove(ng)
    ng = bpy.data.node_groups.new(name, "GeometryNodeTree")
    I = ng.interface
    I.new_socket("Curve", in_out="INPUT", socket_type="NodeSocketGeometry")
    I.new_socket("Feather", in_out="INPUT", socket_type="NodeSocketGeometry")
    specs = [("Count", "NodeSocketInt", 10, 1, 200), ("Start", "NodeSocketFloat", 0.0, 0, 1), ("End", "NodeSocketFloat", 1.0, 0, 1),
             ("Length Min", "NodeSocketFloat", 0.5, 0, 10), ("Length Max", "NodeSocketFloat", 1.0, 0, 10),
             ("Length Curve", "NodeSocketFloat", 1.0, 0.1, 5), ("Angle Start", "NodeSocketFloat", 20.0, -90, 180),
             ("Angle End", "NodeSocketFloat", 60.0, -90, 180), ("Width", "NodeSocketFloat", 1.0, 0, 5),
             ("Depth", "NodeSocketFloat", 0.0, -1, 1), ("Jitter", "NodeSocketFloat", 4.0, 0, 45), ("Seed", "NodeSocketInt", 0, 0, 9999),
             ("Drop", "NodeSocketFloat", 0.0, -2, 3)]
    for n, t, dv, lo, hi in specs:
        s = I.new_socket(n, in_out="INPUT", socket_type=t)
        s.default_value = dv
        s.min_value = lo
        s.max_value = hi
    I.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    N, nt = ng.nodes, ng
    gi = N.new("NodeGroupInput"); gi.location = (-1400, 0)
    go = N.new("NodeGroupOutput"); go.location = (900, 0)

    trim = N.new("GeometryNodeTrimCurve"); trim.location = (-1100, 200)
    trim.mode = "FACTOR"
    _link(nt, gi.outputs["Curve"], _inp(trim, "Curve"))
    _link(nt, gi.outputs["Start"], _inp(trim, "Start"))
    _link(nt, gi.outputs["End"], _inp(trim, "End"))
    res = N.new("GeometryNodeResampleCurve"); res.location = (-900, 200)
    _link(nt, trim.outputs["Curve"], _inp(res, "Curve"))
    _link(nt, gi.outputs["Count"], _inp(res, "Count"))
    setp = N.new("GeometryNodeSetPosition"); setp.location = (-650, 200)
    _link(nt, res.outputs["Curve"], _inp(setp, "Geometry"))
    depth = N.new("ShaderNodeCombineXYZ"); depth.location = (-900, 0)
    _link(nt, gi.outputs["Depth"], depth.inputs["Y"])
    # Drop: the tier's roots start this far below the arm
    dn = N.new("ShaderNodeMath"); dn.operation = "MULTIPLY"; dn.inputs[1].default_value = -1.0; dn.location = (-1100, 0)
    _link(nt, gi.outputs["Drop"], dn.inputs[0])
    _link(nt, dn.outputs[0], depth.inputs["Z"])
    _link(nt, depth.outputs["Vector"], _inp(setp, "Offset"))

    par = N.new("GeometryNodeSplineParameter"); par.location = (-1100, -250)
    # length: Lmin..Lmax by factor^curve
    pw = N.new("ShaderNodeMath"); pw.operation = "POWER"; pw.location = (-900, -250)
    _link(nt, par.outputs["Factor"], pw.inputs[0])
    _link(nt, gi.outputs["Length Curve"], pw.inputs[1])
    ln = N.new("ShaderNodeMapRange"); ln.location = (-700, -250)
    _link(nt, pw.outputs[0], _inp(ln, "Value"))
    _link(nt, gi.outputs["Length Min"], _inp(ln, "To Min", "VALUE"))
    _link(nt, gi.outputs["Length Max"], _inp(ln, "To Max", "VALUE"))
    # direction: an angle in the wing plane (XZ), 0 deg = straight down, 90 deg = straight back (+X)
    ang = N.new("ShaderNodeMapRange"); ang.location = (-700, -450)
    _link(nt, par.outputs["Factor"], _inp(ang, "Value"))
    _link(nt, gi.outputs["Angle Start"], _inp(ang, "To Min", "VALUE"))
    _link(nt, gi.outputs["Angle End"], _inp(ang, "To Max", "VALUE"))
    ang.clamp = False
    rad = N.new("ShaderNodeMath"); rad.operation = "RADIANS"; rad.location = (-500, -450)
    _link(nt, ang.outputs["Result"], rad.inputs[0])
    sin = N.new("ShaderNodeMath"); sin.operation = "SINE"; sin.location = (-330, -400)
    _link(nt, rad.outputs[0], sin.inputs[0])
    cos = N.new("ShaderNodeMath"); cos.operation = "COSINE"; cos.location = (-330, -520)
    _link(nt, rad.outputs[0], cos.inputs[0])
    ncos = N.new("ShaderNodeMath"); ncos.operation = "MULTIPLY"; ncos.inputs[1].default_value = -1.0; ncos.location = (-180, -520)
    _link(nt, cos.outputs[0], ncos.inputs[0])
    dirv = N.new("ShaderNodeCombineXYZ"); dirv.location = (-180, -400)
    _link(nt, sin.outputs[0], dirv.inputs["X"])
    _link(nt, ncos.outputs[0], dirv.inputs["Z"])
    align = N.new("FunctionNodeAlignRotationToVector"); align.location = (-20, -400)
    align.axis = "X"
    align.pivot_axis = "Y"
    _link(nt, dirv.outputs["Vector"], _inp(align, "Vector"))
    # jitter: small random tilt in the wing plane, degrees
    jr = N.new("ShaderNodeMath"); jr.operation = "RADIANS"; jr.location = (-600, -650)
    _link(nt, gi.outputs["Jitter"], jr.inputs[0])
    neg = N.new("ShaderNodeMath"); neg.operation = "MULTIPLY"; neg.inputs[1].default_value = -1.0; neg.location = (-450, -650)
    _link(nt, jr.outputs[0], neg.inputs[0])
    rnd = N.new("FunctionNodeRandomValue"); rnd.data_type = "FLOAT"; rnd.location = (-250, -650)
    _link(nt, neg.outputs[0], _inp(rnd, "Min", "VALUE"))
    _link(nt, jr.outputs[0], _inp(rnd, "Max", "VALUE"))
    _link(nt, gi.outputs["Seed"], _inp(rnd, "Seed"))
    eul = N.new("ShaderNodeCombineXYZ"); eul.location = (-50, -650)
    _link(nt, _out(rnd, "Value", "VALUE"), eul.inputs["Y"])
    e2r = N.new("FunctionNodeEulerToRotation"); e2r.location = (150, -650)
    _link(nt, eul.outputs["Vector"], e2r.inputs["Euler"])
    rot = N.new("FunctionNodeRotateRotation"); rot.rotation_space = "LOCAL"; rot.location = (200, -400)
    _link(nt, align.outputs["Rotation"], _inp(rot, "Rotation"))
    _link(nt, e2r.outputs["Rotation"], _inp(rot, "Rotate By"))
    # scale: length along X, blade width grows with sqrt(length)
    sq = N.new("ShaderNodeMath"); sq.operation = "SQRT"; sq.location = (-450, -150)
    _link(nt, ln.outputs["Result"], sq.inputs[0])
    wd = N.new("ShaderNodeMath"); wd.operation = "MULTIPLY"; wd.location = (-250, -150)
    _link(nt, sq.outputs[0], wd.inputs[0])
    _link(nt, gi.outputs["Width"], wd.inputs[1])
    sc = N.new("ShaderNodeCombineXYZ"); sc.location = (0, -150)
    _link(nt, ln.outputs["Result"], sc.inputs["X"])
    sc.inputs["Y"].default_value = 1.0
    _link(nt, wd.outputs[0], sc.inputs["Z"])

    iop = N.new("GeometryNodeInstanceOnPoints"); iop.location = (450, 100)
    _link(nt, setp.outputs["Geometry"], _inp(iop, "Points"))
    _link(nt, gi.outputs["Feather"], _inp(iop, "Instance"))
    _link(nt, rot.outputs["Rotation"], _inp(iop, "Rotation"))
    _link(nt, sc.outputs["Vector"], _inp(iop, "Scale"))
    _link(nt, iop.outputs["Instances"], go.inputs["Geometry"])
    return ng


def wing_tree(tier):
    name = "Wing_Feathers"
    ng = bpy.data.node_groups.get(name)
    if ng is not None:
        bpy.data.node_groups.remove(ng)
    ng = bpy.data.node_groups.new(name, "GeometryNodeTree")
    ng.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    ng.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    N = ng.nodes
    gi = N.new("NodeGroupInput"); gi.location = (-900, 0)
    go = N.new("NodeGroupOutput"); go.location = (700, 0)
    arm = N.new("GeometryNodeObjectInfo"); arm.location = (-700, 250); arm.label = "Рука (кривая)"
    arm.transform_space = "RELATIVE"
    _inp(arm, "Object").default_value = bpy.data.objects["Wing_Arm"]
    fea = N.new("GeometryNodeObjectInfo"); fea.location = (-700, -150); fea.label = "Форма пера"
    fea.transform_space = "ORIGINAL"
    _inp(fea, "Object").default_value = bpy.data.objects["Wing_FeatherShape"]
    join = N.new("GeometryNodeJoinGeometry"); join.location = (300, 0)
    y = 400
    for label, (cnt, st, en, lmin, lmax, lcurve, a0, a1, width, depth, jit, drop) in TIERS.items():
        t = N.new("GeometryNodeGroup"); t.node_tree = tier; t.label = label; t.name = label
        t.location = (-300, y); y -= 380
        t.width = 240
        ng.links.new(arm.outputs["Geometry"], t.inputs["Curve"])
        ng.links.new(fea.outputs["Geometry"], t.inputs["Feather"])
        vals = {"Count": cnt, "Start": st, "End": en, "Length Min": lmin, "Length Max": lmax, "Length Curve": lcurve,
                "Angle Start": a0, "Angle End": a1, "Width": width, "Depth": depth, "Jitter": jit, "Seed": len(label) * 7,
                "Drop": drop}
        for k, v in vals.items():
            t.inputs[k].default_value = v
        ng.links.new(t.outputs["Geometry"], join.inputs["Geometry"])
    real = N.new("GeometryNodeRealizeInstances"); real.location = (500, 0)
    ng.links.new(join.outputs["Geometry"], _inp(real, "Geometry"))
    ng.links.new(real.outputs["Geometry"], go.inputs["Geometry"])
    return ng


def build(new_feather=False, new_arm=True):
    """Rebuilds the node trees. Your edited feather shape is kept unless new_feather=True."""
    if new_arm or bpy.data.objects.get("Wing_Arm") is None:
        make_arm()
    if new_feather or bpy.data.objects.get("Wing_FeatherShape") is None:
        make_feather()
    tier = tier_group()
    tree = wing_tree(tier)
    me = bpy.data.meshes.get("Wing_Feathers") or bpy.data.meshes.new("Wing_Feathers")
    ob = _replace("Wing_Feathers", me)
    mod = ob.modifiers.new("Перья", "NODES")
    mod.node_group = tree
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    return {"feathers_faces": len(ev.data.polygons), "arm_points": len(bpy.data.objects["Wing_Arm"].data.splines[0].bezier_points)}
