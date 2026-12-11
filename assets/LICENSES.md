# Asset licences

Everything in `assets/characters/` and `assets/hair/` was made by `tools/blender/export_bodies.py`
from MakeHuman data, using MPFB 2.0.18 (the MakeHuman plugin for Blender) in
Blender 5.0. The MPFB **code** is GPL-3.0-or-later, but none of it ships in
this project: only the data below is baked into the `.glb` files.

The PNG files next to the `.glb` files are the textures Godot extracts from
them when it imports them. They are the same textures listed below.

## Files

| Asset | Where it comes from | Licence | Licence source |
|---|---|---|---|
| Base body mesh (`base.obj`), UVs | MPFB `data/3dobjs/base.obj` | CC0 | File header: "explicitly released as CC0 in september 2020" |
| Macro targets (gender, age, weight, …) baked into the bodies | MPFB `data/targets/macrodetails/` | CC0 | MakeHuman's 2020 CC0 release of its data. The target files have no header of their own |
| Measurement targets (shape keys `measure-*-incr/decr`) | MPFB `data/targets/{neck,torso,arms,legs}/measure-*.target.gz` | CC0 | As above |
| `nipple-point-decr` and `nipple-size-decr` targets (used only to shape the bra cups; the body itself is unchanged) | MPFB `data/targets/breast/` | CC0 | As above |
| Game-engine skeleton | MPFB `data/rigs/standard/rig.game_engine.json` | CC0 | MakeHuman data release. The file has no header |
| Skin weights | MPFB `data/rigs/standard/weights.game_engine.json` | CC0 | `"license": "CC0"` in the file |
| Skin `young_caucasian_female` (+ `young_lightskinned_female_diffuse.png`) | MakeHuman system assets pack | CC0 | `.mhmat` header: "explicitly released as CC0 in september 2020" |
| Skin `young_caucasian_male` (+ `young_lightskinned_male_diffuse.png`) | MakeHuman system assets pack | CC0 | `.mhmat` header |
| Eyes `high-poly` (+ `brown_eye.png`) | MakeHuman system assets pack | CC0 | `.mhclo` / `.mhmat` header |
| Eyebrows `eyebrow001` | MakeHuman system assets pack | CC0 | `.mhclo` header |
| Eyelashes `eyelashes01` | MakeHuman system assets pack | CC0 | `.mhclo` header |
| Teeth `teeth_base` | MakeHuman system assets pack | CC0 | `.mhclo` header |
| Tongue `tongue01` | MakeHuman system assets pack | CC0 | `.mhclo` header |
| Measurement targets `wrist-circ`, `calf-circ`, `ankle-circ`, and `l/r-lowerarm-fat-incr/decr` (summed into the `forearm-circ-*` shape keys) | MPFB `data/targets/{hands,arms,legs,feet}/` | CC0 | MakeHuman's 2020 CC0 release, as above |
| Hair `afro01`, `bob01`, `bob02`, `braid01`, `long01`, `ponytail01`, `short01`, `short02`, `short03`, `short04` (+ their `*_diffuse.png` strand textures), fitted to each body as `assets/hair/<style>_<sex>.gltf` | MakeHuman system assets pack, `hair/` | CC0 | `.mhclo` header: "explicitly released as CC0 in september 2020", copyright holder Data Collection AB |
| `calibration.json` | Measured from the bodies above by `tools/blender/calibrate.py` | CC0 (derived) | — |
| Underwear (`Bra_underwear`, `Briefs_underwear`) | Made by `export_bodies.py`: cut from the CC0 body surface above | CC0 (derived from CC0 data) | — |

The MakeHuman system assets pack is `makehuman_system_assets_cc0.zip` from
<https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/>.
The pack's page lists every included asset as CC0.

The copyright holders named at the time of the CC0 release were Data
Collection AB, Joel Palmius and Jonas Hauquier. CC0 asks for no attribution,
but crediting MakeHuman (<http://www.makehumancommunity.org>) is good practice.

## To check

For the base mesh, the skins, eyes, eyebrows, eyelashes, teeth, tongue and
skin weights, the CC0 statement is in the files themselves. The targets and
`rig.game_engine.json` carry no header. Their CC0 status rests on MakeHuman's
general 2020 release of its data under CC0. Confirm this against the MPFB
repository's licence notes before a commercial release.

## Fonts

The UI fonts in `assets/fonts/` come from [Google Fonts](https://github.com/google/fonts)
and are under the SIL Open Font License 1.1. Each folder holds its `OFL.txt`.

| Font | Used by | Licence |
|---|---|---|
| Orbitron (variable) | Sci-fi theme headings | OFL 1.1, `assets/fonts/orbitron/OFL.txt` |
| Rajdhani Medium | Sci-fi theme text | OFL 1.1, `assets/fonts/rajdhani/OFL.txt` |
| Cinzel (variable) | Fantasy theme headings | OFL 1.1, `assets/fonts/cinzel/OFL.txt` |
| EB Garamond (variable) | Fantasy theme text | OFL 1.1, `assets/fonts/ebgaramond/OFL.txt` |
