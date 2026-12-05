"""Exports chess_pieces_recovered.blend assets to res://assets/models as .glb.

Run inside Blender (Scripting tab or MCP): exec(open(PATH).read())
Each asset is moved temporarily so its base sits at the origin (pieces, bosses)
or its hex centre is at the origin (halls), exported with modifiers applied, then
moved back. The .blend is not saved.
"""
import os
import bpy
import mathutils

PROJECT = r"C:\Users\pgrga\OneDrive\Документы\Babylonian tablet"
OUT = os.path.join(PROJECT, "assets", "models")

PIECES = {
    "pawn": "Plane", "rook": "Plane.001", "bishop": "Plane.002",
    "knight": "Cylinder.001", "queen": "Queen", "king": "King",
}
BOSSES = {
    "rook_archivist": "Boss_Rook_Archivist", "bishop_commentator": "Boss_Bishop_Commentator",
    "knight_heretic": "Boss_Knight_Heretic", "queen_censor": "Boss_Queen_Censor",
}
HALL_TYPES = {
    "empty": "Empty", "shelf": "Shelf", "encounter": "Encounter", "sanctuary": "Shrine",
    "stairs": "Stair", "stairs_up": "StairUp", "riddle": "Riddle", "burnt": "Burned", "lair": "Lair",
}


def hierarchy(root):
    out = [root]
    for c in root.children:
        out.extend(hierarchy(c))
    return out


def world_bbox(objs):
    deps = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in objs:
        if o.type != "MESH":
            continue
        ev = o.evaluated_get(deps)
        pts.extend(ev.matrix_world @ mathutils.Vector(c) for c in ev.bound_box)
    mn = mathutils.Vector([min(p[i] for p in pts) for i in range(3)])
    mx = mathutils.Vector([max(p[i] for p in pts) for i in range(3)])
    return mn, mx


def export(root_name, path, mode):
    root = bpy.data.objects[root_name]
    objs = hierarchy(root)
    saved = root.location.copy()
    if mode == "base":
        mn, mx = world_bbox(objs)
        centre = (mn + mx) / 2
        root.location -= mathutils.Vector((centre.x, centre.y, mn.z))
    else:
        root.location = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = root
    os.makedirs(os.path.dirname(path), exist_ok=True)
    try:
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                                  export_apply=True, export_animations=False, export_yup=True)
    finally:
        root.location = saved
        bpy.context.view_layer.update()
    return path


def run():
    done = []
    for key, name in PIECES.items():
        done.append(export(name, os.path.join(OUT, "pieces", key + ".glb"), "base"))
    for key, name in BOSSES.items():
        done.append(export(name, os.path.join(OUT, "bosses", key + ".glb"), "base"))
    for w in range(1, 5):
        for key, suffix in HALL_TYPES.items():
            done.append(export("W%d_Hall_%s" % (w, suffix), os.path.join(OUT, "halls", "w%d_%s.glb" % (w, key)), "hex"))
    return done


result = {"exported": len(run())}
