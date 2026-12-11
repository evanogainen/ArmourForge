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
installed in the Blender profile it runs with. It reports any target in
`BodySolver.CALIBRATION` that MPFB does not have.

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
The full list is in `scripts/body_solver.gd` (`CALIBRATION`).

For each target, use MPFB's "load target" / shape-key options to add it as a
shape key at value 0, keeping the target's name. The underwear must follow the
body: either bake the same shape keys onto the clothing (MPFB can transfer
them when fitting clothes) or make sure they are refitted.

## 3. Export

Export as glTF binary (`.glb`) with **Shape Keys**, **Skinning** and
**Materials** enabled, to:

- `assets/characters/female.glb`
- `assets/characters/male.glb`

Hair styles are exported the same way to `assets/hair/<style>.glb`, matching
the paths in `scripts/appearance.gd`.

## 4. Makeup masks

Paint greyscale masks on the body's UV layout, white where the makeup goes,
and save them as `assets/makeup/lips_mask.png`, `eyeshadow_mask.png`,
`eyeliner_mask.png` and `blush_mask.png`. The skin shader picks them up
automatically.

## 5. Calibrate

`BodySolver.CALIBRATION` holds how many centimetres each shape key changes at
weight 1.0. These are placeholders. Once the real bodies are in, measure each
key's effect on the mesh (circumference at the landmark height) and update the
numbers so that typing a waist of 80 cm gives an 80 cm waist.

## Realism

MakeHuman's default skin texture is mid-quality. For a realistic look, replace
the albedo and normal maps with higher-resolution skin textures that have a
licence allowing redistribution, and tune `sss_strength` and `roughness` in
`shaders/skin.gdshader`.
