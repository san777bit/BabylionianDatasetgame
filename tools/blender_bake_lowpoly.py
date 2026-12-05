"""Low-poly versions of the hand-made pieces and dice, with a normal map baked from the high-poly.

Run in Blender (Scripting tab or MCP):  exec(open(PATH, encoding="utf-8").read())
  make_lp(name)               low-poly copy "<name>_LP" in collection "LowPoly"
  bake(name, size=1024)       bake the high-poly (render levels) onto <name>_LP, save PNG
  make_dice_lp(name)          dice: body + numbers joined into one "<name>_LP"
  BAKE_ORDER                  every object to process

Low-poly = the HM_* stack evaluated at its base level (no subdivision), so the wonky
silhouette survives with the original face count. High-poly = the same object at render
levels. The normal map uses its own UV map "LP_Bake" (smart project); base colour keeps the
original UVs and textures. Originals are never modified.
"""
import os
import bpy

OUT_DIR = r"C:\Users\pgrga\OneDrive\Документы\Babylonian tablet\assets\textures\baked"
COLL = "LowPoly"
PIECES = ["Plane", "Plane.001", "Plane.002", "Cylinder.001", "Queen", "King",
          "Boss_Rook_Archivist", "Rook_Books", "Boss_Bishop_Commentator", "Bishop_Toga_Band",
          "Bishop_Toga_Drape", "Bishop_Wreath", "Boss_Knight_Heretic", "Knight_Chains",
          "Knight_Chains.001", "Boss_Queen_Censor", "Queen_Blindfold", "Queen_Scroll_Rolls",
          "Queen_Scroll_Sheet"]
DICE = ["D20", "D6", "D20_Roman", "D6_Roman"]
BAKE_ORDER = PIECES + DICE


def _coll():
    c = bpy.data.collections.get(COLL)
    if c is None:
        c = bpy.data.collections.new(COLL)
        bpy.context.scene.collection.children.link(c)
    return c


def _evaluated_base(ob):
    """Mesh of `ob` with every modifier, but subdivision levels forced to 0."""
    saved = []
    for m in ob.modifiers:
        if m.type == "SUBSURF":
            saved.append((m, m.levels))
            m.levels = 0
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    for m, lv in saved:
        m.levels = lv
    bpy.context.view_layer.update()
    return me


def _lp_material(src, owner):
    """A per-object copy of the material (dice share materials, but each LP has its own normal map)."""
    name = "%s_%s" % (src.name, owner)
    m = bpy.data.materials.get(name)
    if m is None:
        m = src.copy()
        m.name = name
    return m


def _smart_uv(ob):
    me = ob.data
    if "LP_Bake" not in me.uv_layers:
        me.uv_layers.new(name="LP_Bake")
    me.uv_layers.active = me.uv_layers["LP_Bake"]
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")


def _new_lp(name, me, src):
    old = bpy.data.objects.get(name)
    if old is not None:
        bpy.data.objects.remove(old)
    me.name = name
    # Bake rotation and scale into the mesh: a non-uniformly scaled target (the knights are
    # 0.28 x 0.28 x 0.48) breaks selected-to-active rays and tangents -> dark blotches.
    from mathutils import Matrix
    me.transform(src.matrix_world.to_3x3().to_4x4())
    lp = bpy.data.objects.new(name, me)
    _coll().objects.link(lp)
    lp.matrix_world = Matrix.Translation(src.matrix_world.translation)
    for i, slot in enumerate(me.materials):
        if slot is not None:
            me.materials[i] = _lp_material(slot, name)
    return lp


def make_lp(name):
    src = bpy.data.objects[name]
    me = _evaluated_base(src)
    lp = _new_lp(name + "_LP", me, src)
    _smart_uv(lp)
    return lp


def make_dice_lp(name):
    body = bpy.data.objects[name]
    nums = bpy.data.objects.get(name + "_Numbers")
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(_evaluated_base(body))
    mats = [body.data.materials[0]]
    if nums is not None:
        nm = _evaluated_base(nums)
        # body's local space == numbers' local space (parented with no offset)
        start = len(bm.faces)
        bm.from_mesh(nm)
        bm.faces.ensure_lookup_table()
        for f in list(bm.faces)[start:]:
            f.material_index = 1
        mats.append(nums.data.materials[0])
        bpy.data.meshes.remove(nm)
    me = bpy.data.meshes.new(name + "_LP")
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    lp = _new_lp(name + "_LP", me, body)
    _smart_uv(lp)
    return lp


## The "Ink_Outline" Solidify is render-only: an inner shell with flipped normals. The LP never
## contains it, but a render-time bake would hit it where it pokes through after smoothing
## (black stripes on the knights). It is switched off for the bake and restored afterwards.
def _outlines_off(objs):
    off = []
    for o in objs:
        for m in o.modifiers:
            if m.type == "SOLIDIFY" and m.name.startswith("Ink_Outline") and m.show_render:
                m.show_render = False
                off.append(m)
    return off


def _bake_pass(lp, highs, img, kind, extrusion, max_ray):
    """Selected-to-active bake of `kind` from `highs` into `img` (the active node of every LP material)."""
    for m in lp.data.materials:
        nt = m.node_tree
        node = nt.nodes.get("LP_Target") or nt.nodes.new("ShaderNodeTexImage")
        node.name = "LP_Target"
        node.image = img
        nt.nodes.active = node
    sc = bpy.context.scene
    saved = (sc.render.engine, sc.cycles.samples)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for h in highs:
        h.hide_set(False)
        h.select_set(True)
    lp.hide_set(False)
    lp.select_set(True)
    bpy.context.view_layer.objects.active = lp
    b = sc.render.bake
    try:
        sc.render.engine = "CYCLES"
        sc.cycles.samples = 4
        b.use_selected_to_active = True
        b.cage_extrusion = extrusion
        b.max_ray_distance = max_ray
        b.normal_space = "TANGENT"
        b.margin = 8
        b.use_pass_direct = False
        b.use_pass_indirect = False
        b.use_pass_color = True
        bpy.ops.object.bake(type=kind)
    finally:
        sc.render.engine, sc.cycles.samples = saved
        b.use_selected_to_active = False
        for o in highs + [lp]:
            o.select_set(False)
    for m in lp.data.materials:
        m.node_tree.nodes.remove(m.node_tree.nodes["LP_Target"])


def _save(img, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name + ".png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return path


def bake_dice(name, size=1024):
    """Truly low-poly die: body only (numbers become textures). Colour + normal baked from body+numbers."""
    body = bpy.data.objects[name]
    nums = bpy.data.objects[name + "_Numbers"]
    me = _evaluated_base(body)
    me.materials.clear()
    lp_name = name + "_LP"
    old = bpy.data.objects.get(lp_name)
    if old is not None:
        bpy.data.objects.remove(old)
    me.name = lp_name
    lp = bpy.data.objects.new(lp_name, me)
    _coll().objects.link(lp)
    lp.matrix_world = body.matrix_world.copy()
    mat = bpy.data.materials.get(lp_name) or bpy.data.materials.new(lp_name)
    mat.use_nodes = True
    me.materials.append(mat)
    _smart_uv(lp)
    key = name.replace(".", "_")
    col = bpy.data.images.get(key + "_color") or bpy.data.images.new(key + "_color", size, size)
    nrm = bpy.data.images.get(key + "_normal") or bpy.data.images.new(key + "_normal", size, size)
    nrm.colorspace_settings.name = "Non-Color"
    # Gold is metallic: its diffuse colour would bake black. Bake it as plain colour, then restore.
    metal = []
    for o in (body, nums):
        for m in o.data.materials:
            p = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            metal.append((p, p.inputs["Metallic"].default_value))
            p.inputs["Metallic"].default_value = 0.0
    try:
        _bake_pass(lp, [body, nums], col, "DIFFUSE", 0.02, 0.06)
    finally:
        for p, v in metal:
            p.inputs["Metallic"].default_value = v
    _bake_pass(lp, [body, nums], nrm, "NORMAL", 0.02, 0.06)
    paths = [_save(col, key + "_color"), _save(nrm, key + "_normal")]
    nt = mat.node_tree
    p = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    p.inputs["Roughness"].default_value = 0.4
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "LP_Bake"
    uv.location = (p.location.x - 900, p.location.y)
    tc = nt.nodes.new("ShaderNodeTexImage")
    tc.image = col
    tc.location = (p.location.x - 600, p.location.y + 100)
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = nrm
    tn.location = (p.location.x - 600, p.location.y - 300)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.uv_map = "LP_Bake"
    nm.location = (p.location.x - 280, p.location.y - 300)
    for t in (tc, tn):
        nt.links.new(uv.outputs["UV"], t.inputs["Vector"])
    nt.links.new(tc.outputs["Color"], p.inputs["Base Color"])
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], p.inputs["Normal"])
    return {"lp": lp.name, "faces_lp": len(me.polygons), "images": paths}


def link_hierarchy():
    """Parent LP parts like their originals (books on the orbit empty, chains on the Heretic...)."""
    linked = []
    for name in PIECES:
        src = bpy.data.objects.get(name)
        lp = bpy.data.objects.get(name + "_LP")
        if src is None or lp is None or src.parent is None:
            continue
        par = src.parent
        lp_par = bpy.data.objects.get(par.name + "_LP")
        if lp_par is None and par.type == "EMPTY":
            # e.g. Rook_Books_Orbit: copy the empty, hang it under the parent's LP
            lp_par = bpy.data.objects.new(par.name + "_LP", None)
            lp_par.empty_display_type = par.empty_display_type
            _coll().objects.link(lp_par)
            lp_par.matrix_world = par.matrix_world.copy()
            gp = bpy.data.objects.get(par.parent.name + "_LP") if par.parent else None
            if gp is not None:
                lp_par.parent = gp
                lp_par.matrix_parent_inverse = gp.matrix_world.inverted()
        if lp_par is None:
            continue
        world = lp.matrix_world.copy()
        lp.parent = lp_par
        lp.matrix_parent_inverse = lp_par.matrix_world.inverted()
        lp.matrix_world = world
        linked.append("%s -> %s" % (lp.name, lp_par.name))
    return linked


def show_lowpoly(on=True):
    """Hide the high-poly sources (and dice numbers) and show the LP set, or the reverse."""
    for name in BAKE_ORDER:
        for n in (name, name + "_Numbers"):
            o = bpy.data.objects.get(n)
            if o is not None:
                o.hide_set(on)
        lp = bpy.data.objects.get(name + "_LP")
        if lp is not None:
            lp.hide_set(not on)


def _highs(name):
    ob = bpy.data.objects[name]
    out = [ob]
    if name in DICE and bpy.data.objects.get(name + "_Numbers") is not None:
        out.append(bpy.data.objects[name + "_Numbers"])
    return out


def bake(name, size=1024, extrusion=0.03, max_ray=0.12):
    lp = bpy.data.objects.get(name + "_LP")
    if lp is None:
        lp = make_dice_lp(name) if name in DICE else make_lp(name)
    os.makedirs(OUT_DIR, exist_ok=True)
    img_name = name.replace(".", "_") + "_normal"
    img = bpy.data.images.get(img_name) or bpy.data.images.new(img_name, size, size, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    # Each LP material: Image (LP_Bake UV) -> Normal Map -> Principled Normal; node is also the bake target.
    for m in lp.data.materials:
        nt = m.node_tree
        p = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        tex = nt.nodes.get("LP_NormalTex") or nt.nodes.new("ShaderNodeTexImage")
        tex.name = "LP_NormalTex"
        tex.image = img
        tex.location = (p.location.x - 600, p.location.y - 400)
        uv = nt.nodes.get("LP_BakeUV") or nt.nodes.new("ShaderNodeUVMap")
        uv.name = "LP_BakeUV"
        uv.uv_map = "LP_Bake"
        uv.location = (tex.location.x - 220, tex.location.y)
        nm = nt.nodes.get("LP_NormalMap") or nt.nodes.new("ShaderNodeNormalMap")
        nm.name = "LP_NormalMap"
        nm.uv_map = "LP_Bake"
        nm.location = (p.location.x - 260, p.location.y - 400)
        nt.links.new(uv.outputs["UV"], tex.inputs["Vector"])
        # A re-bake must not read the image it is writing: unplug the map until the bake is done.
        for l in list(p.inputs["Normal"].links):
            nt.links.remove(l)
        nt.nodes.active = tex
    sc = bpy.context.scene
    saved = (sc.render.engine, sc.cycles.samples)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    highs = _highs(name)
    for h in highs:
        h.hide_set(False)
        h.select_set(True)
    lp.hide_set(False)
    lp.select_set(True)
    bpy.context.view_layer.objects.active = lp
    outlines = _outlines_off(highs)
    try:
        sc.render.engine = "CYCLES"
        sc.cycles.samples = 4
        b = sc.render.bake
        b.use_selected_to_active = True
        b.cage_extrusion = extrusion
        b.max_ray_distance = max_ray
        b.normal_space = "TANGENT"
        b.margin = 8
        bpy.ops.object.bake(type="NORMAL")
    finally:
        sc.render.engine, sc.cycles.samples = saved
        b.use_selected_to_active = False
        for m in outlines:
            m.show_render = True
    path = os.path.join(OUT_DIR, img_name + ".png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    # Only now plug the normal map in, so the bake itself never read its own target.
    for m in lp.data.materials:
        nt = m.node_tree
        p = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        nt.links.new(nt.nodes["LP_NormalTex"].outputs["Color"], nt.nodes["LP_NormalMap"].inputs["Color"])
        nt.links.new(nt.nodes["LP_NormalMap"].outputs["Normal"], p.inputs["Normal"])
    for h in highs:
        h.select_set(False)
    lp.select_set(False)
    return {"lp": lp.name, "faces_lp": len(lp.data.polygons), "image": path}
