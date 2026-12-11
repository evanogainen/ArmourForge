"""Export the ArmourForge base bodies from Blender + MPFB.

Run headless from the repository root, with your normal Blender profile (MPFB
must be installed from extensions.blender.org and the MakeHuman CC0 system
asset pack loaded into it):

    blender -b --python tools/blender/export_bodies.py -- [female] [male] [--no-hair] [--preview DIR]

--preview DIR also writes workbench renders (underwear in red) and a .blend
of each body to DIR, for checking the result.

For each sex this builds an MPFB human (gender 0.0 / 1.0, every other macro at
its default), bakes the macros into the mesh, adds the game-engine skeleton,
the default skin, eyes, eyebrows, eyelashes, teeth and tongue, then loads the
measurement shape keys in MEASURE_KEYS at 0. It also fits every CC0 hair
style to the body and exports each to assets/hair/<style>_<sex>.gltf.

The MakeHuman CC0 system assets contain no underwear, so the underwear is cut
from the body surface itself (a bra and briefs for the female body, briefs for
the male body), pushed a few millimetres outwards. Because it is a copy of the
body's own faces it carries the same shape keys and skin weights, so it always
follows the measurement sliders and the skeleton. The skin it fully covers is
then deleted from the body (as MPFB does for clothes), so nothing can show
through it and the body is never exported without it. There is no option to
leave the underwear off.

Output: assets/characters/female.glb and male.glb (glTF binary with shape
keys, skinning and materials).
"""

import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from bl_ext.blender_org.mpfb.services import (  # pylint: disable=import-error
    AssetService,
    ExportService,
    HumanService,
    LocationService,
    ObjectService,
    TargetService,
)

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO, "assets", "characters")

SKINS = {
    "female": "young_caucasian_female/young_caucasian_female.mhmat",
    "male": "young_caucasian_male/young_caucasian_male.mhmat",
}
BODY_PARTS = [
    # (asset subdir, fragment, mpfb asset type, object name in the export)
    ("eyes", "high-poly/high-poly.mhclo", "eyes", "Eyes"),
    ("eyebrows", "eyebrow001/eyebrow001.mhclo", "eyebrows", "Eyebrows"),
    ("eyelashes", "eyelashes01/eyelashes01.mhclo", "eyelashes", "Eyelashes"),
    ("teeth", "teeth_base/teeth_base.mhclo", "teeth", "Teeth"),
    ("tongue", "tongue01/tongue01.mhclo", "tongue", "Tongue"),
]
RIG = "game_engine"
UNDERWEAR_OFFSET = 0.003  # metres the underwear sits off the skin


def log(*args):
    print("[export_bodies]", *args, flush=True)


# Shape keys the app drives, and the MakeHuman targets each is made from. Most
# are MakeHuman's own "measure" targets; MakeHuman has no forearm
# circumference target, so the forearm keys add up the left and right
# lower-arm "fat" targets. tools/blender/calibrate.py measures what each key
# does and writes assets/characters/calibration.json for BodySolver.
MEASURE_KEYS = {}
for _name in ("neck-circ", "shoulder-dist", "bust-circ", "underbust-circ", "waist-circ",
              "hips-circ", "upperarm-circ", "thigh-circ", "upperleg-height",
              "wrist-circ", "calf-circ", "ankle-circ"):
    for _dir in ("incr", "decr"):
        MEASURE_KEYS[f"measure-{_name}-{_dir}"] = [f"measure-{_name}-{_dir}"]
for _dir in ("incr", "decr"):
    MEASURE_KEYS[f"forearm-circ-{_dir}"] = [f"l-lowerarm-fat-{_dir}", f"r-lowerarm-fat-{_dir}"]

# Hair styles: CC0 MakeHuman system asset -> file stem in assets/hair/.
HAIR = {
    "afro01": "afro", "bob01": "bob", "bob02": "straight_bob", "braid01": "braid",
    "long01": "long", "ponytail01": "ponytail", "short01": "short",
    "short02": "short_tousled", "short03": "short_layered", "short04": "short_swept",
}
HAIR_DIR = os.path.join(REPO, "assets", "hair")


def load_measure_keys(basemesh):
    """Add every MEASURE_KEYS shape key at weight 0. Returns the MakeHuman
    targets that could not be found."""
    missing = []
    for key, targets in MEASURE_KEYS.items():
        paths = []
        for target in targets:
            path = TargetService.target_full_path(target)
            if not path or os.path.basename(path).split(".")[0] != target:
                missing.append(target)
            else:
                paths.append(path)
        if len(paths) != len(targets):
            continue
        if len(paths) == 1:
            TargetService.load_target(basemesh, paths[0], weight=0.0, name=key)
            continue
        # Several targets: add them up into one key.
        basis = basemesh.data.shape_keys.key_blocks[0]
        total = [Vector() for _ in basis.data]
        for path in paths:
            kb = TargetService.load_target(basemesh, path, weight=0.0, name="tmp-" + key)
            for i, pt in enumerate(kb.data):
                total[i] += pt.co - basis.data[i].co
            basemesh.shape_key_remove(kb)
        kb = basemesh.shape_key_add(name=key, from_mix=False)
        for i, pt in enumerate(kb.data):
            pt.co = basis.data[i].co + total[i]
        kb.value = 0.0
    return missing


def export_hair(basemesh, sex):
    """Fit each CC0 hair style to this body and export it on its own, in the
    body's coordinates, to assets/hair/<style>_<sex>.gltf. The hair is then
    removed again, with anything it added to the body."""
    os.makedirs(HAIR_DIR, exist_ok=True)
    for asset, stem in HAIR.items():
        groups_before = {g.name for g in basemesh.vertex_groups}
        mods_before = {m.name for m in basemesh.modifiers}
        hair = HumanService.add_mhclo_asset(asset_path("hair", f"{asset}/{asset}.mhclo"), basemesh,
                                            asset_type="hair", subdiv_levels=0,
                                            material_type="GAMEENGINE", set_up_rigging=False,
                                            interpolate_weights=False, import_subrig=False,
                                            import_weights=False)
        hair.name = hair.data.name = "Hair_" + stem
        world = hair.matrix_world.copy()
        hair.parent = None
        hair.matrix_world = world
        for m in list(hair.modifiers):
            hair.modifiers.remove(m)
        ObjectService.deselect_and_deactivate_all()
        hair.select_set(True)
        bpy.context.view_layer.objects.active = hair
        # Separate .gltf + .bin + .png, so the female and male fits of a style
        # share one texture file instead of embedding it twice.
        path = os.path.join(HAIR_DIR, f"{stem}_{sex}.gltf")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLTF_SEPARATE", use_selection=True,
                                  export_apply=True, export_morph=False, export_skins=False,
                                  export_materials="EXPORT", export_animations=False,
                                  export_yup=True)
        log(sex, ": hair", stem)
        bpy.data.objects.remove(hair, do_unlink=True)
        for m in list(basemesh.modifiers):
            if m.name not in mods_before:
                basemesh.modifiers.remove(m)
        for g in list(basemesh.vertex_groups):
            if g.name not in groups_before:
                basemesh.vertex_groups.remove(g)


def clear_scene():
    bpy.ops.wm.read_homefile(use_empty=True)


def asset_path(subdir, fragment):
    path = AssetService.find_asset_absolute_path(fragment, subdir)
    if not path:
        path = os.path.join(LocationService.get_user_data(subdir), fragment)
    if not os.path.isfile(path):
        raise FileNotFoundError(f"MPFB asset missing: {subdir}/{fragment}")
    return path


# ---------------------------------------------------------------------------
# Underwear, cut from the body surface
# ---------------------------------------------------------------------------

def _world_verts(obj):
    mw = obj.matrix_world
    return [mw @ v.co for v in obj.data.vertices]


def _landmarks(body):
    verts = _world_verts(body)
    zs = [v.z for v in verts]
    floor, top = min(zs), max(zs)
    height = top - floor

    # Crotch: the lowest point on the centre line in the pelvis region.
    centre = [v for v in verts if abs(v.x) < 0.006 and floor + 0.35 * height < v.z < floor + 0.6 * height]
    crotch = min(centre, key=lambda v: v.z)

    # Bust points: the most forward (-Y) vertex on each side at chest height.
    chest = [v for v in verts if floor + 0.66 * height < v.z < floor + 0.78 * height and 0.03 < abs(v.x) < 0.16]
    nipple_l = min((v for v in chest if v.x > 0), key=lambda v: v.y)
    nipple_r = min((v for v in chest if v.x < 0), key=lambda v: v.y)

    torso = [v for v in verts if floor + 0.6 * height < v.z < floor + 0.78 * height and abs(v.x) < 0.03]
    y_mid = (min(v.y for v in torso) + max(v.y for v in torso)) / 2.0

    return {
        "floor": floor, "height": height, "crotch": crotch.z,
        "nipples": (nipple_l, nipple_r), "y_mid": y_mid,
    }


def _plane(co, no):
    return (Vector(co), Vector(no).normalized())


def _briefs_cut(lm, male):
    """Briefs: below a waistband plane, above a leg-opening plane on each
    side. The leg openings rise from the crotch towards the hip and sit lower
    at the back so the seat is covered. Returns (planes, inside(point))."""
    crotch, y_mid = lm["crotch"], lm["y_mid"]
    top = crotch + (0.20 if male else 0.165)    # crotch to waistband
    base = crotch - 0.02
    rise, gusset, tilt = 0.6, 0.025, -0.3       # side slope, gusset half-width, front/back tilt

    def bottom(x, y):
        return base + rise * max(abs(x) - gusset, 0.0) + tilt * (y - y_mid)

    planes = [_plane((0, 0, top), (0, 0, 1)),
              _plane((0, y_mid, base), (0, -tilt, 1))]
    for s in (1, -1):
        # z = base + rise*(s*x - gusset) + tilt*(y - y_mid)
        planes.append(_plane((s * gusset, y_mid, base), (-rise * s, -tilt, 1)))

    def inside(c):
        return abs(c.x) < 0.25 and bottom(c.x, c.y) <= c.z <= top
    return planes, inside


def _bra_cut(lm):
    """Bra: cups with a sweetheart neckline in front, an under-bust band all
    round, and straps over the shoulders. Returns (planes, inside(point))."""
    nl, nr = lm["nipples"]
    nip_z = (nl.z + nr.z) / 2.0
    nip_x = (abs(nl.x) + abs(nr.x)) / 2.0
    y_mid = lm["y_mid"] + 0.06                  # front/back split, behind the side line
    under = nip_z - 0.075                       # under-bust line
    band_lo, band_hi = under - 0.018, under + 0.022
    peak = nip_z + 0.055                        # neckline height above the bust point
    inner_s, outer_s = 0.5, 0.6                 # neckline slopes towards centre / side
    strap_w = 0.011
    cap = lm["floor"] + 0.835 * lm["height"]    # straps stop over the shoulder
    side_x = 0.2

    def neckline(ax):
        return min(peak - inner_s * (nip_x - ax), peak - outer_s * (ax - nip_x))

    planes = [_plane((0, 0, band_lo), (0, 0, 1)), _plane((0, 0, band_hi), (0, 0, 1)),
              _plane((0, 0, cap), (0, 0, 1)), _plane((0, y_mid, 0), (0, 1, 0))]
    for s in (1, -1):
        planes += [
            _plane((s * nip_x, 0, peak), (s * inner_s, 0, -1)),
            _plane((s * nip_x, 0, peak), (-s * outer_s, 0, -1)),
            _plane((s * (nip_x - strap_w), 0, 0), (1, 0, 0)),
            _plane((s * (nip_x + strap_w), 0, 0), (1, 0, 0)),
            _plane((s * side_x, 0, 0), (1, 0, 0)),
        ]

    def inside(c):
        ax = abs(c.x)
        if c.z < band_lo or ax > side_x:
            return False
        if c.y < y_mid and c.z <= neckline(ax):
            return True                         # cups and front band
        if c.z <= band_hi:
            return True                         # back band
        return abs(ax - nip_x) <= strap_w and c.z <= cap   # straps
    return planes, inside


def _signed_distance(body_bvh, p):
    loc, nrm, _idx, _dist = body_bvh.find_nearest(p)
    if loc is None:
        return 1.0, None, None
    return (p - loc).dot(nrm), loc, nrm


def _smoothing_deltas(body_bvh, mesh, co, normals, centres, moulds=(), iterations=30,
                      offset=UNDERWEAR_OFFSET):
    """Let the fabric bridge hollows near each (centre, radius), as a gusset
    does: alternate Laplacian smoothing (with a falloff) with pushing every
    vertex back out to at least `offset` above the skin. Then make sure no
    vertex at all is closer than `offset` to the skin. Returns per-vertex
    offsets.

    `moulds` are (centre, radius) spots over skin that _remove_covered_skin
    deletes (the bust points). There the fabric is smoothed with a
    Taubin-style smoothing, which keeps most of its volume, and left free of
    the skin, so it reads as a moulded cup rather than following small
    detail."""
    neighbours = [[] for _ in co]
    for e in mesh.edges:
        a, b = e.vertices
        neighbours[a].append(b)
        neighbours[b].append(a)
    weight = []
    for p in co:
        w = 0.0
        for centre, radius in centres:
            d = (p - centre).length
            if d < radius:
                w = max(w, 1.0 - d / radius)
        weight.append(w)
    active = [i for i, w in enumerate(weight) if w > 0.0 and neighbours[i]]
    pos = [p + n * offset for p, n in zip(co, normals)]
    for _ in range(iterations):
        new = list(pos)
        for i in active:
            avg = sum((pos[j] for j in neighbours[i]), Vector()) / len(neighbours[i])
            new[i] = pos[i].lerp(avg, 0.5 * weight[i])
        for i in active:
            sd, loc, nrm = _signed_distance(body_bvh, new[i])
            if loc is not None and sd < offset:
                new[i] = loc + nrm * offset
        pos = new
    mould_w = [0.0] * len(co)
    for centre, radius in moulds:
        for i, p in enumerate(co):
            d = (p - centre).length
            if d < radius:
                t = 1.0 - d / radius
                mould_w[i] = max(mould_w[i], t * t * (3.0 - 2.0 * t))
    moulded = [i for i, w in enumerate(mould_w) if w > 0.0 and neighbours[i]]
    for step in range(80):
        factor = 0.6 if step % 2 == 0 else -0.3
        new = list(pos)
        for i in moulded:
            avg = sum((pos[j] for j in neighbours[i]), Vector()) / len(neighbours[i])
            new[i] = pos[i] + (avg - pos[i]) * factor * mould_w[i]
        pos = new
    # Nothing may sit inside or on the skin: push such vertices straight out
    # along their own normal (the moulded middle of a cup sits over removed
    # skin, so it is left as it is).
    for i in range(len(pos)):
        if mould_w[i] > 0.5:
            continue
        sd, loc, _nrm = _signed_distance(body_bvh, pos[i])
        if loc is not None and sd < offset:
            pos[i] = pos[i] + normals[i] * (offset - sd)
    return [pos[i] - co[i] for i in range(len(co))]


GARMENT_KEY_PREFIX = "garment-only-"
BRA_FLATTEN = [("nipple-point-decr", 1.0), ("nipple-size-decr", 1.0)]


def _load_garment_keys(basemesh, targets):
    """Load detail targets the garments use onto the full basemesh (target
    files index the full mesh, helpers included), at weight 0. They are
    removed again before export, so the body itself is never changed."""
    for target, _amount in targets:
        path = TargetService.target_full_path(target)
        if not path:
            log("garment target not found:", target)
            continue
        TargetService.load_target(basemesh, path, weight=0.0, name=GARMENT_KEY_PREFIX + target)


def _remove_garment_keys(obj):
    for kb in list(obj.data.shape_keys.key_blocks):
        if kb.name.startswith(GARMENT_KEY_PREFIX):
            obj.shape_key_remove(kb)


def _flatten_with_targets(garment, targets):
    """Bake detail targets into the garment's own shape (not the body's), to
    give a bra a smooth moulded cup. Every shape key gets the same change, so
    the measurement deltas are unchanged."""
    keys = garment.data.shape_keys.key_blocks
    basis = keys[0]
    total = [Vector() for _ in basis.data]
    for target, amount in targets:
        kb = keys.get(GARMENT_KEY_PREFIX + target)
        if kb is None:
            continue
        for i, pt in enumerate(kb.data):
            total[i] += (pt.co - basis.data[i].co) * amount
    _remove_garment_keys(garment)
    for kb in garment.data.shape_keys.key_blocks:
        for i, pt in enumerate(kb.data):
            pt.co = pt.co + total[i]


def _quad_is_convex(face):
    pts = [v.co for v in face.verts]
    n = face.normal
    signs = []
    for i in range(4):
        a, b, c = pts[i], pts[(i + 1) % 4], pts[(i + 2) % 4]
        signs.append((b - a).cross(c - b).dot(n) > 0.0)
    return all(signs) or not any(signs)


def _remove_covered_skin(body, cuts, margin=0.012):
    """Delete the body faces that the underwear covers completely (every
    vertex inside the garment and at least `margin` from its edge), as MPFB
    does for clothes with a delete group. The skin can then never show
    through the fabric, and the body is never exported without its
    underwear."""
    def covered(p):
        if not any(inside(p) for _planes, inside in cuts):
            return False
        for dx, dy, dz in ((margin, 0, 0), (-margin, 0, 0), (0, 0, margin), (0, 0, -margin),
                           (0, margin, 0), (0, -margin, 0)):
            q = p + Vector((dx, dy, dz))
            if not any(inside(q) for _planes, inside in cuts):
                return False
        return True

    mesh = body.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    doomed = [f for f in bm.faces if all(covered(v.co) for v in f.verts)]
    bmesh.ops.delete(bm, geom=doomed, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(mesh)
    bm.free()
    log("removed %d covered skin faces" % len(doomed))


def _body_bvh(body):
    mesh = body.data
    return BVHTree.FromPolygons([v.co.copy() for v in mesh.vertices],
                                [list(p.vertices) for p in mesh.polygons])


def _make_underwear(body, name, cut, material, smooth=None, moulds=None, flatten=None):
    """Copy the body, slice it along the garment's planes, keep the faces
    inside it and push the shell outwards. Slicing interpolates shape keys,
    skin weights and UVs, so the copy keeps following the body."""
    planes, inside = cut
    garment = body.copy()
    garment.data = body.data.copy()
    garment.name = garment.data.name = name
    for coll in body.users_collection:
        coll.objects.link(garment)

    if flatten:
        _flatten_with_targets(garment, flatten)

    mesh = garment.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    # Drop what is clearly outside first, so the slicing has less to do.
    zs = [p[0].z for p in planes if abs(p[1].z) > 0.99]
    lo, hi = min(zs) - 0.35, max(zs) + 0.35
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not lo < f.calc_center_median().z < hi], context="FACES")
    original = set(bm.verts)   # slicing adds new vertices; these are the body's own
    for co, no in planes:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, dist=1e-5)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not inside(f.calc_center_median())], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    # A plane also slices the garment where it is not an edge of it; undo
    # those cuts so the inside keeps the body's own clean quads.
    interior_cuts = [e for e in bm.edges if not e.is_boundary
                     and e.verts[0] not in original and e.verts[1] not in original]
    bmesh.ops.dissolve_edges(bm, edges=interior_cuts, use_verts=False, use_face_split=False)
    loose = [v for v in bm.verts if v not in original and not v.is_boundary and len(v.link_edges) == 2]
    bmesh.ops.dissolve_verts(bm, verts=loose)
    # The cut edges leave n-gons, some concave; triangulate those properly
    # so no renderer fills them the wrong way.
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4],
                          quad_method="BEAUTY", ngon_method="EAR_CLIP")
    concave = [f for f in bm.faces if len(f.verts) == 4 and not _quad_is_convex(f)]
    bmesh.ops.triangulate(bm, faces=concave, quad_method="BEAUTY", ngon_method="EAR_CLIP")
    bm.to_mesh(mesh)
    bm.free()

    # Push every shape key (basis included) out along the basis normals, and
    # smooth the gusset and cups so the fabric reads as fabric. The same
    # per-vertex change is applied to every key, so the measurement deltas
    # are unchanged.
    basis = mesh.shape_keys.key_blocks[0]
    normals = [v.normal.copy() for v in mesh.vertices]
    delta = _smoothing_deltas(_body_bvh(body), mesh, [p.co.copy() for p in basis.data], normals,
                              smooth or [], moulds or [])
    for kb in mesh.shape_keys.key_blocks:
        for i, pt in enumerate(kb.data):
            pt.co = pt.co + delta[i]
    for i, v in enumerate(mesh.vertices):
        v.co = mesh.shape_keys.key_blocks[0].data[i].co

    mesh.materials.clear()
    mesh.materials.append(material)
    return garment


def _underwear_material():
    mat = bpy.data.materials.new("Underwear")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.08, 0.08, 0.09, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.8
    mat.diffuse_color = (0.08, 0.08, 0.09, 1.0)  # viewport colour
    return mat


# ---------------------------------------------------------------------------
# Building one body
# ---------------------------------------------------------------------------

def build(sex, export_hair_too=True):
    clear_scene()
    male = sex == "male"
    macros = TargetService.get_default_macro_info_dict()
    macros["gender"] = 1.0 if male else 0.0

    log(sex, ": creating human")
    basemesh = HumanService.create_human(mask_helpers=True, detailed_helpers=True,
                                         extra_vertex_groups=True, feet_on_ground=True,
                                         scale=0.1, macro_detail_dict=macros)
    # Bake the macro targets into the mesh so the only shape keys left are
    # the measurement ones the app drives.
    TargetService.bake_targets(basemesh)

    log(sex, ": adding rig", RIG)
    rig = HumanService.add_builtin_rig(basemesh, RIG, import_weights=True)

    log(sex, ": skin and body parts")
    HumanService.set_character_skin(asset_path("skins", SKINS[sex]), basemesh,
                                    skin_type="GAMEENGINE", material_instances=False)
    parts = []
    for subdir, fragment, atype, export_name in BODY_PARTS:
        obj = HumanService.add_mhclo_asset(asset_path(subdir, fragment), basemesh, asset_type=atype,
                                           subdiv_levels=0, material_type="GAMEENGINE")
        parts.append((obj, export_name))

    log(sex, ": measurement shape keys")
    missing = load_measure_keys(basemesh)
    log(sex, ": %d shape keys" % (len(basemesh.data.shape_keys.key_blocks) - 1))

    if export_hair_too:
        export_hair(basemesh, sex)

    if not male:
        _load_garment_keys(basemesh, BRA_FLATTEN)

    # Apply the helper and delete-group masks while keeping the shape keys.
    ExportService.bake_modifiers_remove_helpers(basemesh, bake_masks=True, bake_subdiv=False,
                                                remove_helpers=True, also_proxy=False)
    ObjectService.deselect_and_deactivate_all()

    # Names the app matches on (see scripts/character.gd).
    basemesh.name = basemesh.data.name = "Body"
    rig.name = rig.data.name = "Armature"
    for obj, export_name in parts:
        obj.name = obj.data.name = export_name

    lm = _landmarks(basemesh)
    log(sex, ": landmarks height=%.3f crotch=%.3f" % (lm["height"], lm["crotch"]))
    mat = _underwear_material()
    crotch_pt = Vector((0.0, lm["y_mid"], lm["crotch"]))
    cuts = [_briefs_cut(lm, male)] + ([] if male else [_bra_cut(lm)])
    garments = [_make_underwear(basemesh, "Briefs_underwear", cuts[0], mat,
                                smooth=[(crotch_pt, 0.07)])]
    if not male:
        garments.append(_make_underwear(basemesh, "Bra_underwear", cuts[1], mat,
                                       moulds=[(n.copy(), 0.045) for n in lm["nipples"]],
                                       flatten=BRA_FLATTEN))
    _remove_covered_skin(basemesh, cuts)
    for g in garments:
        _remove_garment_keys(g)
    _remove_garment_keys(basemesh)
    for g in garments:
        log(sex, ":", g.name, len(g.data.polygons), "faces,",
            len(g.data.shape_keys.key_blocks) - 1, "shape keys")
    return basemesh, rig, missing


def export(sex):
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, sex + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=False,
                              export_apply=False, export_morph=True, export_morph_normal=True,
                              export_skins=True, export_materials="EXPORT",
                              export_animations=False, export_yup=True)
    log(sex, ": wrote", path, os.path.getsize(path), "bytes")
    return path


def preview(sex, out_dir):
    """Workbench renders from front, back and side, for checking the cut."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.resolution_x, scene.render.resolution_y = 600, 900
    scene.display.shading.color_type = "OBJECT"
    for obj in scene.objects:
        if obj.type == "MESH":
            under = "underwear" in obj.name.lower()
            obj.color = (0.75, 0.1, 0.1, 1.0) if under else (0.85, 0.72, 0.62, 1.0)
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.0
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    import math
    for label, loc, rot, scale in [("front", (0, -5, 0.95), (math.pi / 2, 0, 0), 2.0),
                                   ("back", (0, 5, 0.95), (math.pi / 2, 0, math.pi), 2.0),
                                   ("side", (5, 0, 0.95), (math.pi / 2, 0, math.pi / 2), 2.0),
                                   ("closeup", (1.5, -4, 0.95), (math.pi / 2, 0, 0.36), 0.9)]:
        cam_data.ortho_scale = scale
        cam.location = loc
        cam.rotation_euler = rot
        scene.render.filepath = os.path.join(out_dir, f"{sex}_{label}.png")
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview_dir = argv[argv.index("--preview") + 1] if "--preview" in argv else None
    sexes = [a for a in argv if a in ("female", "male")] or ["female", "male"]
    with_hair = "--no-hair" not in argv
    all_missing = set()
    for sex in sexes:
        _body, _rig, missing = build(sex, with_hair)
        all_missing.update(missing)
        export(sex)
        if preview_dir:
            preview(sex, preview_dir)
            bpy.ops.wm.save_as_mainfile(filepath=os.path.join(preview_dir, sex + ".blend"))
    if all_missing:
        log("MISSING TARGETS:", sorted(all_missing))
    else:
        log("all measurement targets found")


main()
