"""Measure the exported ArmourForge bodies and write the solver calibration.

Run headless from the repository root, after export_bodies.py:

    blender -b --factory-startup --python tools/blender/calibrate.py

For each body (assets/characters/<sex>.glb) and each measurement, this sets
the measurement's shape keys to a range of weights and measures the mesh the
way a tape measure would: circumferences are the perimeter of the convex
hull of a slice through the body at an anatomical landmark (so the tape
bridges hollows, and goes over the underwear where it covers the skin);
lengths are distances between landmarks. It writes
assets/characters/calibration.json, which BodySolver reads at runtime:

    {"female": {"base": {id: cm}, "measurements": {id: {
        "incr": [shape keys], "decr": [shape keys],
        "samples": [[weight, cm], ...],      # weight < 0 uses "decr"
        "effects": {other id: [[weight, cm change], ...]}
    }}, "groups": [{"ids": [ids], "axes": [[weights] per id],
                    "values": [[cm per id] per grid point, last axis fastest]}]
    }, "male": {...}}

"effects" are what the keys do to the other measurements (including
height), e.g. the inseam keys lengthen the body; the solver corrects for
them, treating the effects of different keys as adding up, except within
GROUPS, where it uses the measured grid.

The samples are measured at the body's own size (height scale 1.0); the app
scales the whole body for height, and the solver divides by that scale.
"""

import itertools
import json
import sys
import math
import os

import bpy
from mathutils import Vector

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CHAR_DIR = os.path.join(REPO, "assets", "characters")
OUT = os.path.join(CHAR_DIR, "calibration.json")

# Grow keys are sampled past full strength (to 2.0): MakeHuman targets
# extrapolate cleanly a little way, which widens the reachable range.
WEIGHTS = [-1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

# measurement id -> (increase keys, decrease keys). Must match the shape keys
# export_bodies.py writes (MEASURE_KEYS there).
def _pair(name):
    return ([f"measure-{name}-incr"], [f"measure-{name}-decr"])


KEYS = {
    "neck": _pair("neck-circ"),
    "shoulder_width": _pair("shoulder-dist"),
    "chest": _pair("bust-circ"),
    "underbust": _pair("underbust-circ"),
    "waist": _pair("waist-circ"),
    "hips": _pair("hips-circ"),
    "upper_arm": _pair("upperarm-circ"),
    "forearm": (["forearm-circ-incr"], ["forearm-circ-decr"]),
    "wrist": _pair("wrist-circ"),
    "thigh": _pair("thigh-circ"),
    "calf": _pair("calf-circ"),
    "ankle": _pair("ankle-circ"),
    "inseam": _pair("upperleg-height"),
}


# Measurements whose keys change each other a lot, and not additively: the
# solver uses a grid of all their keys together instead of one key at a time.
GROUPS = [["chest", "underbust", "waist"], ["hips", "thigh"]]
GRID_WEIGHTS = [-1.0, -0.5, 0.0, 0.5, 1.0, 1.5, 2.0]


def log(*args):
    print("[calibrate]", *args, flush=True)


# ---------------------------------------------------------------------------
# Geometry
# ---------------------------------------------------------------------------

class Shape:
    """Vertex positions and faces of every mesh of a body (skin and
    underwear), with a given set of shape-key weights applied."""

    def __init__(self, meshes, weights):
        self.parts = []
        for obj in meshes:
            mw = obj.matrix_world
            me = obj.data
            keys = me.shape_keys.key_blocks if me.shape_keys else None
            if keys:
                basis = keys[0]
                co = [p.co.copy() for p in basis.data]
                for name, w in weights.items():
                    kb = keys.get(name)
                    if kb is None or w == 0.0:
                        continue
                    for i, p in enumerate(kb.data):
                        co[i] += (p.co - basis.data[i].co) * w
            else:
                co = [v.co.copy() for v in me.vertices]
            co = [mw @ c for c in co]
            edges = [tuple(e.vertices) for e in me.edges]
            self.parts.append((obj.name, co, edges))

    def all_points(self, name_part=None):
        for name, co, _edges in self.parts:
            if name_part is None or name_part in name.lower():
                yield from co

    def section(self, origin, normal):
        """Points where mesh edges cross the plane, grouped per mesh into
        connected pieces (one piece per limb or torso cross-section)."""
        pieces = []
        for _name, co, edges in self.parts:
            d = [(c - origin).dot(normal) for c in co]
            pts = {}
            for a, b in edges:
                if (d[a] > 0.0) != (d[b] > 0.0):
                    t = d[a] / (d[a] - d[b])
                    pts[(a, b)] = co[a].lerp(co[b], t)
            # Join crossing edges that share a vertex into pieces.
            parent = {}

            def find(x):
                while parent.setdefault(x, x) != x:
                    parent[x] = parent[parent[x]]
                    x = parent[x]
                return x

            by_vertex = {}
            for key in pts:
                for v in key:
                    by_vertex.setdefault(v, []).append(key)
            for keys in by_vertex.values():
                for k in keys[1:]:
                    parent[find(keys[0])] = find(k)
            groups = {}
            for key, p in pts.items():
                groups.setdefault(find(key), []).append(p)
            pieces.extend(groups.values())
        return pieces


def _hull_perimeter(points, origin, normal):
    """Perimeter of the 2D convex hull of points projected on the plane."""
    u = normal.orthogonal().normalized()
    v = normal.cross(u).normalized()
    pts = sorted({(round((p - origin).dot(u), 6), round((p - origin).dot(v), 6)) for p in points})
    if len(pts) < 3:
        return 0.0

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    hull = lower[:-1] + upper[:-1]
    return sum(math.dist(hull[i], hull[(i + 1) % len(hull)]) for i in range(len(hull)))


def girth(shape, origin, normal, near, radius):
    """Tape-measure girth of the cross-section pieces whose centre lies
    within `radius` of `near` (in metres)."""
    normal = normal.normalized()
    chosen = []
    for piece in shape.section(origin, normal):
        c = sum(piece, Vector()) / len(piece)
        if (c - near).length < radius:
            chosen.extend(piece)
    return _hull_perimeter(chosen, origin, normal) if chosen else 0.0


# ---------------------------------------------------------------------------
# Landmarks and measurements
# ---------------------------------------------------------------------------

def bone_points(arm):
    """World positions of bone heads (rest pose), by bone name."""
    mw = arm.matrix_world
    return {b.name: mw @ b.head_local for b in arm.data.bones}


# Floor and crotch height of the unshaped body. Shape keys move the mesh but
# not the skeleton, so the leg landmarks (taken from the bones) are moved to
# follow the legs when a key lengthens or shortens them.
_LEG_REF = None
# Bust point height above the crotch on the unshaped body.
_BUST_REF = None


def _follow_legs(bones, floor, crotch):
    f0, c0 = _LEG_REF
    k = (crotch - floor) / (c0 - f0)
    out = dict(bones)
    for name, p in bones.items():
        if name.split("_")[0] in ("thigh", "calf", "foot"):
            out[name] = Vector((p.x, p.y, floor + (p.z - f0) * k))
    return out


def measure_all(shape, bones, female, only=None):
    global _LEG_REF, _BUST_REF
    want = lambda k: only is None or k in only  # noqa: E731
    body = list(shape.all_points("body"))
    floor = min(p.z for p in body)
    top = max(p.z for p in body)
    out = {"height": (top - floor) * 100.0}

    # Crotch: lowest centre-line point of the skin or the briefs over it.
    centre = [p for p in shape.all_points() if abs(p.x) < 0.01 and floor + 0.3 * (top - floor) < p.z < floor + 0.6 * (top - floor)]
    crotch = min(p.z for p in centre)
    out["inseam"] = (crotch - floor) * 100.0
    if _LEG_REF is None:
        _LEG_REF = (floor, crotch)
    bones = _follow_legs(bones, floor, crotch)

    # Bust point height: the most forward point at chest height.
    h = top - floor
    # On the unshaped body this is searched over the whole chest; with shape
    # keys on, only within 4 cm of where it was (relative to the crotch), so
    # a fuller belly or a flatter chest cannot pull the tape to another height.
    if _BUST_REF is None:
        lo, hi = floor + 0.66 * h, floor + 0.8 * h
    else:
        lo, hi = crotch + _BUST_REF - 0.04, crotch + _BUST_REF + 0.04
    chest_pts = [p for p in shape.all_points() if lo < p.z < hi and 0.03 < abs(p.x) < 0.16]
    bust_z = min(chest_pts, key=lambda p: p.y).z
    if _BUST_REF is None:
        _BUST_REF = bust_z - crotch
    up = Vector((0, 0, 1))
    torso_axis = lambda z: Vector((0.0, -0.03, z))  # noqa: E731
    torso = lambda z: girth(shape, Vector((0, 0, z)), up, torso_axis(z), 0.16)  # noqa: E731

    span = bust_z - crotch
    if want("chest"):
        out["chest"] = torso(bust_z) * 100.0
    if want("underbust"):
        out["underbust"] = torso(bust_z - (0.07 if female else 0.06)) * 100.0
    if want("waist"):
        out["waist"] = min(torso(crotch + span * f) for f in (0.45, 0.5, 0.55, 0.6, 0.65, 0.7, 0.75)) * 100.0
    if want("hips"):
        out["hips"] = max(torso(crotch + span * f) for f in (0.08, 0.12, 0.16, 0.2, 0.24, 0.28)) * 100.0

    # Neck: halfway between the base of the neck and the head joint.
    n0, n1 = bones["neck_01"], bones["head"]
    mid = n0.lerp(n1, 0.5)
    if want("neck"):
        out["neck"] = girth(shape, mid, n1 - n0, mid, 0.09) * 100.0

    # Shoulder width: across the outside of the shoulders at the shoulder joints.
    if want("shoulder_width"):
        widths = []
        for side in ("l", "r"):
            j = bones[f"upperarm_{side}"]
            near = [p for p in body if abs(p.z - j.z) < 0.02 and abs(p.y - j.y) < 0.03 and p.x * j.x > 0]
            widths.append(max(abs(p.x) for p in near))
        out["shoulder_width"] = sum(widths) * 100.0

    def limb(a, b, ts, pick, radius=0.08):
        values = []
        for side in ("l", "r"):
            p0, p1 = bones[f"{a}_{side}"], bones[f"{b}_{side}"]
            per_side = []
            for t in ts:
                o = p0.lerp(p1, t)
                per_side.append(girth(shape, o, p1 - p0, o, radius))
            values.append(pick(per_side))
        return sum(values) / len(values) * 100.0

    if want("upper_arm"):
        out["upper_arm"] = limb("upperarm", "lowerarm", (0.35, 0.45, 0.55, 0.65), max)
    if want("forearm"):
        out["forearm"] = limb("lowerarm", "hand", (0.1, 0.18, 0.26, 0.34), max)
    if want("wrist"):
        out["wrist"] = limb("lowerarm", "hand", (0.86, 0.9, 0.94), min, 0.06)
    if want("thigh"):
        out["thigh"] = limb("thigh", "calf", (0.28, 0.33), max, 0.11)
    if want("calf"):
        out["calf"] = limb("calf", "foot", (0.2, 0.28, 0.36, 0.44), max)
    if want("ankle"):
        out["ankle"] = limb("calf", "foot", (0.86, 0.9, 0.94), min, 0.07)
    return out


# ---------------------------------------------------------------------------

def load_body(sex):
    global _LEG_REF, _BUST_REF
    _LEG_REF = _BUST_REF = None   # set by the first (unshaped) measurement
    bpy.ops.wm.read_homefile(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(CHAR_DIR, sex + ".glb"))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"
              and ("body" in o.name.lower() or "underwear" in o.name.lower())]
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    return meshes, arm


def calibrate(sex):
    meshes, arm = load_body(sex)
    bones = bone_points(arm)
    female = sex == "female"
    base = measure_all(Shape(meshes, {}), bones, female)
    log(sex, "base", {k: round(v, 1) for k, v in base.items()})
    result = {"base": {k: round(v, 3) for k, v in base.items()}, "measurements": {}}
    for mid, (incr, decr) in KEYS.items():
        samples = []
        effects = {k: [] for k in base if k != mid}
        for w in WEIGHTS:
            keys = incr if w > 0 else decr
            weights = {k: abs(w) for k in keys} if w != 0 else {}
            m = measure_all(Shape(meshes, weights), bones, female) if w != 0 else base
            samples.append([w, round(m[mid], 3)])
            for k in effects:
                effects[k].append([w, round(m[k] - base[k], 3)])
        # Past full strength, keep only samples that carry on the curve
        # smoothly: a jump or a turn there means the shape (or the slice)
        # has stopped behaving, so the solver stops at the last good one.
        keep = len(samples)
        for i in range(len(samples)):
            if samples[i][0] <= 1.0:
                continue
            ref = samples[i - 1][1] - samples[i - 2][1]
            step = samples[i][1] - samples[i - 1][1]
            if step <= 0 or step > 1.5 * max(ref, 1e-6):
                keep = i
                break
        samples = samples[:keep]
        effects = {k: v[:keep] for k, v in effects.items()}
        # Keep only the side effects big enough to matter.
        effects = {k: v for k, v in effects.items() if max(abs(d) for _w, d in v) >= 0.1}
        entry = {"incr": incr, "decr": decr, "samples": samples, "effects": effects}
        values = [v for _w, v in samples]
        monotonic = all(b >= a for a, b in zip(values, values[1:]))
        log(sex, mid, "range %.1f .. %.1f cm" % (values[0], values[-1]),
            "" if monotonic else "(NOT MONOTONIC)",
            "also moves " + ", ".join("%s %.1f" % (k, max(abs(d) for _w, d in v)) for k, v in effects.items()))
        result["measurements"][mid] = entry
    result["groups"] = [calibrate_group(meshes, bones, female, ids, result)
                        for ids in GROUPS]
    return result


def calibrate_group(meshes, bones, female, ids, result):
    """Measures a group of strongly coupled measurements on a grid of their
    keys' weights, all keys at once, since their effects do not add up."""
    axes = []
    for mid in ids:
        top = result["measurements"][mid]["samples"][-1][0]
        axes.append([w for w in GRID_WEIGHTS if w <= top + 1e-9])
    values = []
    for combo in itertools.product(*axes):
        weights = {}
        for mid, w in zip(ids, combo):
            incr, decr = KEYS[mid]
            for k in (incr if w > 0 else decr if w < 0 else []):
                weights[k] = abs(w)
        m = measure_all(Shape(meshes, weights), bones, female, set(ids))
        values.append([round(m[mid], 3) for mid in ids])
    log("grid", ids, "x".join(str(len(a)) for a in axes), "points")
    return {"ids": ids, "axes": axes, "values": values}


def verify(path):
    """Measures the bodies with the shape-key weights BodySolver chose for
    each case in `path` (written by tests/dump_solver.gd), all keys applied
    together, and compares with what was asked for."""
    with open(path, encoding="utf-8") as f:
        cases = json.load(f)
    loaded = None
    worst = 0.0
    for case in sorted(cases, key=lambda c: c["sex"]):
        sex = case["sex"]
        if loaded is None or loaded[0] != sex:
            meshes, arm = load_body(sex)   # replaces the previous body
            loaded = (sex, meshes, bone_points(arm))
            measure_all(Shape(meshes, {}), loaded[2], sex == "female")
        _sex, meshes, bones = loaded
        weights = {k: w for k, w in case["weights"].items() if w != 0}
        got = measure_all(Shape(meshes, weights), bones, sex == "female")
        for mid, want in case["check"].items():
            cm = got[mid] * case["scale"]
            worst = max(worst, abs(cm - want))
            log("verify", case["name"], mid, "asked %.1f got %.2f (%+.2f)" % (want, cm, cm - want))
    log("verify worst error %.2f cm" % worst)


def main():
    if "--verify" in sys.argv:
        verify(sys.argv[sys.argv.index("--verify") + 1])
        return
    data = {"version": 2, "units": "cm", "weights": WEIGHTS}
    for sex in ("female", "male"):
        data[sex] = calibrate(sex)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1)
    log("wrote", OUT)
    # The GDScript defaults, for BodyMeasurements.DEFAULTS.
    for sex in ("female", "male"):
        b = data[sex]["base"]
        log(sex, "DEFAULTS:", ", ".join('"%s": %.1f' % (k, b[k]) for k in b))


main()
