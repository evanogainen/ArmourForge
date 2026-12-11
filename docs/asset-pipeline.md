# Asset pipeline: MPFB to Godot

This is how the realistic female and male bodies get into the app. It needs
Blender 4.2 or later and the MPFB extension
(https://extensions.blender.org/add-ons/mpfb/), plus MPFB's CC0 system asset
pack.

## Automated: `tools/blender/export_bodies.py`

Sections 1 to 3 below are done by one script. Run it from the repository
root:

```
blender -b --python tools/blender/export_bodies.py -- [female] [male] [--preview DIR]
```

It uses MPFB's own Python services (HumanService, TargetService,
ExportService), so it needs the MPFB extension and the system asset pack
installed in the Blender profile it runs with. It reports any measurement
target (`MEASURE_KEYS` in the script) that MPFB does not have.

It also fits MakeHuman's ten CC0 hair styles to each body and writes them
to `assets/hair/<style>_<sex>.gltf` (glTF with a separate `.bin`, so both
fits share one strand texture PNG). `--no-hair` skips them. In the app,
`shaders/hair.gdshader` keeps each style's strand texture, alpha included,
and only tints it with the chosen hair colour.

The MakeHuman CC0 system assets have **no underwear**, so the script cuts the
underwear from the body surface itself (step 3 below is not done with MPFB
clothes). The bra and briefs are slices of the body mesh, pushed 3 mm
outwards, so they carry the same shape keys and skin weights and follow
every measurement. The body skin they fully cover is then deleted, the way
MPFB's delete groups do for clothes, so it cannot show through and the body
is never exported without underwear.

`--preview DIR` writes workbench renders (underwear in red) and a `.blend`
of each body for checking. Asset licences are recorded in
`assets/LICENSES.md`.

The manual steps below describe what the script does, and are the way to do
it by hand in the MPFB panel.

## 1. Make the base bodies

For each sex, in Blender with MPFB:

1. **New human** from the MPFB panel, set gender fully female (or male) and
   leave the other macro sliders at their defaults. These are the "average"
   bodies that `BodyMeasurements.DEFAULTS` describe.
2. Add the **default skin** (or a better skin material, see below) and
   **eyes, eyebrows, eyelashes, teeth and tongue** from the system assets.
3. Add **underwear** as clothes: a bra and briefs for the female body, briefs
   for the male body, from the CC0 system clothes. Name the clothing objects so
   they contain `underwear`, `bra` or `brief`; the app colours those meshes
   with the underwear material.
4. Add the **default skeleton** (game engine rig) so the body can be posed
   later.
5. Name the body mesh so it contains `body` or `human`; the app gives that
   mesh the skin and makeup shader.

## 2. Bake the measurement shape keys

The app changes body shape through shape keys named after MakeHuman's measure
targets, for example `measure-waist-circ-incr` and `measure-waist-circ-decr`.
The full list is `MEASURE_KEYS` in `tools/blender/export_bodies.py`. MakeHuman
has no forearm circumference target, so the forearm keys
(`forearm-circ-incr/decr`) are the sum of the left and right
`lowerarm-fat` targets.

For each target, use MPFB's "load target" / shape-key options to add it as a
shape key at value 0, keeping the target's name. The underwear must follow the
body: either bake the same shape keys onto the clothing (MPFB can transfer
them when fitting clothes) or make sure they are refitted.

## 3. Export

Export as glTF binary (`.glb`) with **Shape Keys**, **Skinning** and
**Materials** enabled, to:

- `assets/characters/female.glb`
- `assets/characters/male.glb`

Hair styles are exported per body to `assets/hair/<style>_<sex>.gltf`,
matching `Appearance.HAIR_STYLES`.

## 4. Makeup masks

`assets/makeup/{lips,eyeshadow,eyeliner,blush}_mask.png` are greyscale masks
on the base mesh's UV layout, white where the makeup goes. They are made by

```
blender -b --factory-startup --python tools/blender/make_makeup_masks.py [-- --preview DIR]
```

from MakeHuman's own data: the lips are the vertices the lip-volume targets
move, the eyeliner and eyeshadow follow the lids over the eye helper
spheres, and the blush is the cheek-target area. Both bodies share the base
mesh UVs, so one set serves both. The skin shader picks them up
automatically. Paint over them by hand for other looks.

## 5. Calibrate

After every export, run

```
blender -b --factory-startup --python tools/blender/calibrate.py
```

It measures both bodies the way a tape measure would (convex hull of a
slice at each landmark, over the underwear) while stepping each
measurement's shape keys from -1 to 2 (grow keys go past full strength while the\ncurve stays smooth), and writes
`assets/characters/calibration.json`: the unshaped body's measurements, each
measurement's curve, and each key's side effects on the other measurements
and on height. `BodySolver` reads it and solves all the weights together, so
the values typed into the app come out on the mesh. It also prints the base
measurements, which must be copied into `BodyMeasurements.DEFAULTS`.

To check the solver against the real meshes:

```
godot --headless -s res://tests/dump_solver.gd -- solver.json
blender -b --factory-startup --python tools/blender/calibrate.py -- --verify solver.json
```

## Realism

MakeHuman's default skin texture is mid-quality. For a realistic look, replace
the albedo and normal maps with higher-resolution skin textures that have a
licence allowing redistribution, and tune `sss_strength` and `roughness` in
`shaders/skin.gdshader`.
