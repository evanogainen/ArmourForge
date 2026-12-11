"""Make the makeup masks for the skin shader from MakeHuman's own data.

    blender -b --factory-startup --python tools/blender/make_makeup_masks.py [-- --preview DIR]

(Any Python 3 with numpy works too: python tools/blender/make_makeup_masks.py.)

Writes assets/makeup/{lips,eyeshadow,eyeliner,blush}_mask.png: greyscale,
white where the makeup goes, on the UV layout of MakeHuman's base mesh. Both
bodies are made from that mesh and keep its UVs, so one set of masks serves
both. The regions come from the base mesh itself, so they sit exactly on the
features:

- lips:      the vertices MakeHuman's upper/lower lip volume targets move
- eyeliner:  a thin band where the lids touch the eyeball (MakeHuman's eye
             helper spheres), stronger on the upper lid
- eyeshadow: the upper lid, the skin over the eyeball up to the crease
- blush:     the vertices the cheek volume/bones targets move, kept to the
             front of the cheek and away from the eyes and mouth

Each vertex gets a weight; faces are rasterised in UV space with the weights
interpolated, then blurred a little for soft edges.

--preview DIR writes the masks in colour over the female skin texture,
cropped to the face, for checking.
"""

import gzip
import os
import struct
import sys
import zlib

import numpy as np

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO, "assets", "makeup")
SIZE = 2048


def mpfb_data():
    appdata = os.environ.get("APPDATA", os.path.expanduser("~/.config"))
    for version in ("5.0", "4.5", "4.4", "4.3", "4.2"):
        d = os.path.join(appdata, "Blender Foundation", "Blender", version,
                         "extensions", "blender_org", "mpfb", "data")
        if os.path.isdir(d):
            return d
    sys.exit("MPFB data folder not found (install the MPFB extension)")


def log(*args):
    print("[makeup_masks]", *args, flush=True)


# ---------------------------------------------------------------------------
# Base mesh
# ---------------------------------------------------------------------------

def load_base(path):
    """Vertices, UVs and the body group's faces as (vertex ids, uv ids)."""
    verts, uvs, faces = [], [], []
    group = None
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("v "):
                verts.append([float(x) for x in line.split()[1:4]])
            elif line.startswith("vt "):
                uvs.append([float(x) for x in line.split()[1:3]])
            elif line.startswith("g "):
                group = line.split()[1]
            elif line.startswith("f ") and group == "body":
                vi, ti = [], []
                for part in line.split()[1:]:
                    p = part.split("/")
                    vi.append(int(p[0]) - 1)
                    ti.append(int(p[1]) - 1)
                faces.append((vi, ti))
    return np.array(verts), np.array(uvs), faces


def load_target(path, n):
    d = np.zeros((n, 3))
    with gzip.open(path, "rt", encoding="utf-8") as f:
        for line in f:
            p = line.split()
            if len(p) == 4 and not line.startswith("#"):
                d[int(p[0])] = [float(x) for x in p[1:]]
    return d


def target_weight(data, names, n):
    """Per-vertex displacement of the named targets, scaled to 0..1."""
    total = np.zeros(n)
    for name in names:
        folder = name.split("/")[0]
        path = os.path.join(data, "targets", folder, name.split("/")[1] + ".target.gz")
        total += np.linalg.norm(load_target(path, n), axis=1)
    return total / total.max()


def group_vertices(path):
    """Vertex ids of each group in an OBJ file."""
    groups, group = {}, None
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("g "):
                group = line.split()[1]
            elif line.startswith("f "):
                ids = groups.setdefault(group, set())
                for part in line.split()[1:]:
                    ids.add(int(part.split("/")[0]) - 1)
    return groups


def uv_island(faces, vertex):
    """The faces of the UV island that contains `vertex` (faces sharing a UV
    coordinate are in the same island)."""
    parent = {}

    def find(a):
        while parent.setdefault(a, a) != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for _vi, ti in faces:
        for t in ti[1:]:
            parent[find(t)] = find(ti[0])
    start = next(ti[0] for vi, ti in faces if vertex in vi)
    root = find(start)
    return [(vi, ti) for vi, ti in faces if find(ti[0]) == root]


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------------------
# Rasterising
# ---------------------------------------------------------------------------

def rasterise(weights, uvs, faces, size=SIZE):
    img = np.zeros((size, size))
    for vi, ti in faces:
        w = weights[vi]
        if w.max() <= 0.0:
            continue
        p = uvs[ti] * [size, size]
        p[:, 1] = size - p[:, 1]           # image rows run top-down
        for k in range(1, len(vi) - 1):    # fan into triangles
            tri = p[[0, k, k + 1]]
            tw = w[[0, k, k + 1]]
            x0, y0 = np.floor(tri.min(axis=0)).astype(int)
            x1, y1 = np.ceil(tri.max(axis=0)).astype(int)
            x0, y0 = max(x0, 0), max(y0, 0)
            x1, y1 = min(x1, size - 1), min(y1, size - 1)
            if x1 < x0 or y1 < y0:
                continue
            xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            (ax, ay), (bx, by), (cx, cy) = tri
            det = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            if abs(det) < 1e-12:
                continue
            l0 = ((by - cy) * (xs - cx) + (cx - bx) * (ys - cy)) / det
            l1 = ((cy - ay) * (xs - cx) + (ax - cx) * (ys - cy)) / det
            l2 = 1 - l0 - l1
            inside = (l0 >= -0.01) & (l1 >= -0.01) & (l2 >= -0.01)
            val = l0 * tw[0] + l1 * tw[1] + l2 * tw[2]
            region = img[y0:y1 + 1, x0:x1 + 1]
            region[inside] = np.maximum(region[inside], val[inside])
    return img


def blur(img, radius):
    """Separable Gaussian blur."""
    if radius <= 0:
        return img
    x = np.arange(-3 * radius, 3 * radius + 1)
    k = np.exp(-(x * x) / (2.0 * radius * radius))
    k /= k.sum()
    out = np.apply_along_axis(lambda r: np.convolve(r, k, mode="same"), 1, img)
    return np.apply_along_axis(lambda c: np.convolve(c, k, mode="same"), 0, out)


def write_png(path, img):
    """8-bit greyscale PNG, without needing an imaging library."""
    data = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w = data.shape
    raw = b"".join(b"\x00" + data[r].tobytes() for r in range(h))

    def chunk(tag, body):
        return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


# ---------------------------------------------------------------------------
# Regions
# ---------------------------------------------------------------------------

def make_masks(data):
    verts, uvs, faces = load_base(os.path.join(data, "3dobjs", "base.obj"))
    n = len(verts)
    used = sorted({v for vi, _ in faces for v in vi})
    body = np.zeros(n, bool)
    body[used] = True
    # MakeHuman base mesh: y is up, z points forward, units are decimetres.
    up, fwd = verts[:, 1], verts[:, 2]

    lips_w = target_weight(data, ["mouth/mouth-upperlip-volume-incr", "mouth/mouth-lowerlip-volume-incr"], n)
    lips = smoothstep(0.2, 0.5, lips_w) * body

    # The eyeballs: MakeHuman's eye helper spheres ("helper-l-eye" and
    # "helper-r-eye" in base.obj), which the eye proxies are fitted to.
    groups = group_vertices(os.path.join(data, "3dobjs", "base.obj"))
    eyes = []
    for g in ("helper-l-eye", "helper-r-eye"):
        pts = verts[sorted(groups[g])]
        centre = pts.mean(axis=0)
        eyes.append((centre, np.linalg.norm(pts - centre, axis=1).mean()))
    log("eyeball radius %.1f mm" % (eyes[0][1] * 100))

    eyeliner = np.zeros(n)
    eyeshadow = np.zeros(n)
    for centre, radius in eyes:
        ids = np.nonzero(body & (np.linalg.norm(verts - centre, axis=1) < radius + 0.25))[0]
        rel = verts[ids] - centre
        gap = np.linalg.norm(rel, axis=1) - radius   # distance from the eyeball's surface
        front = smoothstep(0.0, 0.4 * radius, rel[:, 2])
        upper = smoothstep(-0.1 * radius, 0.25 * radius, rel[:, 1])
        # Lash line: the lid edges lie on the eyeball; a band about 2 mm
        # deep there, full on the upper lid and lighter underneath.
        liner = (1.0 - smoothstep(0.012, 0.03, gap)) * front * (0.4 + 0.6 * upper)
        eyeliner[ids] = np.maximum(eyeliner[ids], liner)
        # Lid: the skin over the top of the eyeball up to the crease, where
        # the brow bone pulls away from it; fading at the corners.
        across = np.abs(rel[:, 0]) / radius
        lid = (1.0 - smoothstep(0.03, 0.08, gap)) * smoothstep(0.15 * radius, 0.5 * radius, rel[:, 1])
        lid *= front * (1.0 - smoothstep(0.85, 1.25, across))
        eyeshadow[ids] = np.maximum(eyeshadow[ids], lid)
    eye_y = np.mean([c[1] for c, _r in eyes])

    cheek_w = target_weight(data, ["cheek/l-cheek-volume-incr", "cheek/r-cheek-volume-incr",
                                   "cheek/l-cheek-bones-incr", "cheek/r-cheek-bones-incr"], n)
    blush = smoothstep(0.15, 0.6, cheek_w) * body
    # Keep it on the apples of the cheeks: in front, below the eyes, above
    # the mouth corners, and clear of the lips.
    mouth_y = up[lips > 0.5].mean()
    blush *= smoothstep(eye_y - 0.05, eye_y - 0.2, up) * smoothstep(mouth_y - 0.05, mouth_y + 0.12, up)
    blush *= 1.0 - smoothstep(0.0, 0.3, lips_w)

    # Only paint the outside of the face: the inside of the mouth and the eye
    # sockets have UV islands of their own, which would otherwise pick up
    # lipstick or liner. Keep the UV island that holds the tip of the nose.
    near_face = body & (up < eye_y) & (up > eye_y - 0.8)
    nose_tip = int(np.argmax(np.where(near_face, fwd, -1e9)))
    face = uv_island(faces, nose_tip)
    log("face UV island: %d of %d faces" % (len(face), len(faces)))

    masks = {"lips": (lips, 2), "eyeliner": (eyeliner, 1), "eyeshadow": (eyeshadow, 3),
             "blush": (blush, 8)}
    out = {}
    for name, (w, radius) in masks.items():
        img = blur(rasterise(w, uvs, face), radius)
        out[name] = img / max(img.max(), 1e-6)
        log(name, "covers %d px" % int((out[name] > 0.1).sum()))
    return out


# Preview colours: lips red, eyeshadow purple, blush pink, eyeliner black.
PREVIEW_COLOURS = {"blush": (0.95, 0.45, 0.5), "eyeshadow": (0.45, 0.25, 0.7),
                   "eyeliner": (0.02, 0.02, 0.02), "lips": (0.8, 0.05, 0.15)}


def preview(masks, out_dir):
    """All masks tinted over the female skin texture, cropped to the face."""
    try:
        import bpy
    except ImportError:
        log("previews need Blender; skipped")
        return
    tex = os.path.join(REPO, "assets", "characters", "female_young_lightskinned_female_diffuse.png")
    im = bpy.data.images.load(tex)
    w, h = im.size
    comp = np.array(im.pixels[:]).reshape(h, w, 4)[::-1, :, :3].copy()   # top-down rows
    union = np.zeros((h, w))
    for name, colour in PREVIEW_COLOURS.items():
        mm = masks[name][(np.arange(h) * SIZE // h)][:, (np.arange(w) * SIZE // w)]
        comp = comp * (1 - mm[..., None] * 0.85) + np.array(colour) * mm[..., None] * 0.85
        union = np.maximum(union, mm)
    ys, xs = np.nonzero(union > 0.05)
    m = int(0.03 * w)
    y0, y1 = max(ys.min() - m, 0), min(ys.max() + m, h)
    x0, x1 = max(xs.min() - m, 0), min(xs.max() + m, w)
    crop = comp[y0:y1, x0:x1]
    os.makedirs(out_dir, exist_ok=True)
    img = bpy.data.images.new("makeup_preview", crop.shape[1], crop.shape[0])
    img.pixels[:] = np.concatenate([crop[::-1], np.ones(crop.shape[:2] + (1,))], axis=2).ravel()
    img.filepath_raw = os.path.join(out_dir, "makeup_preview.png")
    img.file_format = "PNG"
    img.save()
    log("preview in", out_dir)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    masks = make_masks(mpfb_data())
    os.makedirs(OUT_DIR, exist_ok=True)
    for name, img in masks.items():
        write_png(os.path.join(OUT_DIR, name + "_mask.png"), img)
    log("wrote", OUT_DIR)
    if "--preview" in args:
        preview(masks, args[args.index("--preview") + 1])


main()
