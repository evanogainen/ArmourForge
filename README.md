# ArmourForge

A desktop character creator for macOS, Windows and Linux, built with
[Godot 4.6](https://godotengine.org/) and the CC0 human base model from
[MakeHuman / MPFB](https://static.makehumancommunity.org/about/license.html).

The character starts in close-fitting underwear (always on, there is no
option to remove it). You can:

- choose a female or male body
- set body shape from standard measurements in cm or inches (height, neck,
  shoulder width, chest/bust, underbust, waist, hips, upper arm, thigh, inseam)
- pick skin tone and underwear colour
- pick hair style and colour
- apply makeup layers (lipstick, eyeshadow, eyeliner, blush) with colour and
  intensity

## Status

The app runs today with a **placeholder mannequin** made of simple shapes, so
the UI and measurement logic can be built and tested. The realistic body is
added by exporting it from Blender with MPFB, following
[docs/asset-pipeline.md](docs/asset-pipeline.md). When
`assets/characters/female.glb` / `male.glb` exist, the app uses them instead
of the placeholder.

## Running

1. Install [Godot 4.6](https://godotengine.org/download/) (standard build).
2. Open `project.godot` in Godot and press F5.

Controls: left-drag to orbit, scroll to zoom, right-drag to move the view up
and down.

## Themes

The switch in the top bar changes the look of the whole app: **Sci-fi** (teal
neon, angular panels, grid floor) or **Fantasy** (wood, bronze and parchment,
firelit flagstone floor). The choice is saved in `user://settings.cfg`.

To add a theme, copy `scripts/ui_theme/themes/scifi_theme.gd`, change its
`id`, name, fonts and colours (every setting is listed in
`scripts/ui_theme/ui_theme_spec.gd`), and add it to `UiThemes.ALL` in
`scripts/ui_theme/ui_themes.gd`. It then appears in the switch. UI code picks up
theme styles through `theme_type_variation` names such as `SectionHeader`,
`HintLabel` and `AccentButton` (listed in `ui_theme_builder.gd`).

## Collision colours

Armour turns **red** where it cuts into the body and **amber** where it
doesn't touch but sits closer than the chosen air gap; otherwise it looks
like normal metal. It updates live as you move, turn or scale a piece, change
the gap or change the body, and the pieces list and scale report show the
same warning. See [docs/armour.md](docs/armour.md#collision-colours).

## Realigning armour

Armour files are often modelled lying down or at an angle. Select a piece and
press **Realign...** (or right-click it in the pieces list) to open it on its
own with a guide line running top to bottom. Turn it (drag it, or use the
Tip / Turn / Lean boxes and the ±5° / ±90° buttons) until the line runs
through its middle the way the limb runs through it, with the arrow pointing
out of the front (or the outside of a plate). **Guess from shape** lines up
its longest direction for you. **Save orientation** stores it on the piece;
snapping, auto-fit and mirroring then build on it, and the scale report lists
it. Save the project to keep it.

## Projects

**Save Project** and **Load Project** in the top bar save and open the whole
setup as one `.armourforge` file: the body and measurements, skin, hair,
underwear and makeup, the fit settings, and every armour piece with its body
part, type, side, position, rotation, scale, visibility and saved
orientation. Ctrl+S saves to the open project (Ctrl+Shift+S asks for a new
name) and Ctrl+O opens one.

Each piece's mesh is stored inside the project along with the path of the
armour file it came from, so a project opens the same after the files move
or on another computer. If the original isn't at its saved path, ArmourForge
looks in the same place relative to the project (for a folder moved or
copied as a whole). A missing original is only needed to read the file again
with other units or up axis; the armour panel says which ones weren't found.

## Tests

```sh
godot --headless --import
godot --headless -s res://tests/smoke_test.gd
godot --headless -s res://tests/theme_test.gd
godot --headless -s res://tests/armour_test.gd
godot --headless -s res://tests/project_test.gd
```

`tests/screenshot.gd` renders the creator to a PNG (needs a display or
`xvfb-run`).

## Building for each platform

`export_presets.cfg` has Windows, Linux and macOS presets, and
`.github/workflows/build.yml` builds all three on GitHub Actions (run it from
the Actions tab or push a `v*` tag). Install the export templates in Godot
first (**Editor > Manage Export Templates**) to export locally with
**Project > Export**. See [docs/building.md](docs/building.md) for what is
included, signing (macOS needs an Apple Developer ID to open without warnings
on other Macs) and the limits.

## Project layout

| Path | What it is |
| --- | --- |
| `scripts/measurements.gd` | Body measurements, ranges and per-sex defaults |
| `scripts/body_solver.gd` | Turns measurements into MakeHuman shape-key weights |
| `scripts/appearance.gd` | Skin, hair, underwear and makeup options |
| `scripts/character.gd` | Loads the body and applies shape and appearance |
| `scripts/placeholder_body.gd` | Primitive mannequin used until real assets exist |
| `scripts/creator_ui.gd` | The side panel |
| `scripts/project_file.gd` | Saving and opening `.armourforge` projects |
| `scripts/project_menu.gd` | Save Project / Load Project buttons, dialogs and shortcuts |
| `shaders/skin.gdshader` | Skin with subsurface scattering and makeup layers |

## Licensing of assets

Only use assets whose licence allows redistribution in a commercial app.
MakeHuman's base mesh, targets and official system assets are CC0, and so are
models exported from MakeHuman/MPFB. Community assets on the MakeHuman asset
site carry their own licences (often CC-BY), so check each one and record it
in `assets/LICENSES.md`.

## Armour

The **Armour** panel on the right imports armour parts from STL, OBJ or 3MF
files onto the helmet, torso sections and limbs, fits them with a tight,
loose or custom air gap, and reports the scale factor for each part. See
[docs/armour.md](docs/armour.md).
