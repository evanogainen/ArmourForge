# ArmourForge

ArmourForge is a desktop app for fitting 3D-printable armour to a realistic
human body. Set up a male or female body from real measurements, load your
armour parts from STL, OBJ or 3MF files, and ArmourForge snaps them onto the
right body part, fits them with an air gap, shows where they collide, and
tells you how much to scale each file before you print it.

It runs on Windows, Linux and macOS and is built with
[Godot](https://godotengine.org/) and the free (CC0) human models from
[MakeHuman](http://www.makehumancommunity.org).

![ArmourForge with the sci-fi theme: body measurements on the left, fitted armour in the middle, the pieces list on the right](docs/images/scifi-theme.jpg)

## Features

**Character**

- Female and male bodies based on the MakeHuman models.
- Body shape from tape-measure sizes in cm or inches: height, neck, shoulder
  width, chest/bust, underbust, waist, hips, upper arm, forearm, wrist, thigh,
  calf, ankle and inseam. **Reset to average** puts them back.
- Skin tone and underwear colour. The character always wears close-fitting
  underwear, and armour is fitted over it.
- Ten hair styles plus none, in seven colours.
- Makeup layers (lipstick, eyeshadow, eyeliner and blush), each with its own
  colour and strength.

**Armour**

- Import armour parts from **STL**, **OBJ** and **3MF** files, several at a
  time, with automatic or manual units (mm or metres) and up axis.
- Snap parts onto the helmet, gorget, torso sections (cuirass, chest plate,
  back plate, abdomen, lower back, hips/faulds) and left or right shoulders,
  arms, elbows, hands, thighs, knees, lower legs and feet.
- **Encasing** parts that wrap a body part (helmets, vambraces, greaves) and
  **plate** parts that sit on one side.
- Move, rotate and scale handles in the 3D view, plus exact numbers in mm,
  degrees and percent. Scale evenly or per axis, from 10% up to 99999%.
- **Auto-fit** sizes and places a part with a tight (3 mm), loose (10 mm) or
  custom air gap, and can refit everything when you change the body.
- **Collision colours**: a part turns red where it cuts into the body and
  amber where it is closer than the air gap.
- **Realign** parts that were modelled lying down or at an angle.
- **Mirror** a left part to the right (or the other way).
- **Scale report** with every part's scale and fit, which you can copy or save
  as CSV, and **Export scaled STL** for your slicer.

**App**

- Two looks: **Sci-fi** and **Fantasy**, switched from the top bar.
- Save and load the whole setup as one `.armourforge` project file. The
  armour meshes are stored inside it, so a project still opens if the
  original files move or you open it on another computer.

![The fantasy theme with the scale report open](docs/images/fantasy-scale-report.jpg)

## Getting ArmourForge

### Download a build

Download the latest version from the
**[Releases page](https://github.com/evanogainen/ArmourForge/releases/latest)**.
Each release has one download per system, plus `SHA256SUMS.txt` to check
them. Each download has the app, a `samples/armour` folder of test armour
parts, `LICENSE.md` (ArmourForge's licence) and `LICENSES.md` (the
third-party asset licences).

| System | Download | To run |
| --- | --- | --- |
| Windows (64-bit) | `ArmourForge-v…-windows-x86_64.zip` | Unzip and run `ArmourForge.exe`. |
| Linux (x86_64) | `ArmourForge-v…-linux-x86_64.tar.gz` | Extract and run `./ArmourForge.x86_64`. Needs Vulkan drivers. |
| macOS (Intel and Apple Silicon) | `ArmourForge-v…-macos-universal.zip` | Unzip and open `ArmourForge.app`. |

**The Windows and macOS builds are not code-signed**, so both systems warn
you the first time:

- **Windows:** SmartScreen says "Windows protected your PC". Choose
  **More info > Run anyway**.
- **macOS:** it says "ArmourForge can't be opened". Open
  **System Settings > Privacy & Security** and choose **Open Anyway** next to
  the ArmourForge message. The macOS build hasn't been tested on a real Mac
  yet.

ArmourForge needs a graphics card that supports Vulkan, Direct3D 12 or Metal.

### Run from source

1. Install [Godot 4.7](https://godotengine.org/download/) (the standard
   build; the release builds use 4.7.1).
2. Clone or download this repository.
3. In Godot's Project Manager, choose **Import**, pick `project.godot`, then
   press **F5** (or the Play button) to run it.

## Using ArmourForge

The window has three parts: the **character panel** on the left, the 3D view
in the middle and the **Armour panel** on the right. The top bar has **Save
Project**, **Load Project**, **Add Armour**, **Scale Report** and the theme
switch. Every panel section folds away when you click its header.

### Set up the body

1. Under **Body**, pick **Female** or **Male** and choose cm or inches.
2. Type in the measurements you want (or use the arrows). The body updates as
   you go.
3. Pick skin tone, underwear colour, hair and makeup if you want them. The
   **View** buttons jump between the full body and the face.

### Add armour

1. Press **Add Armour** in the top bar.
2. Choose the **Body part** the piece goes on, and its **Type**: **Encasing**
   if it wraps around the body part, or **Plate** if it sits on one side (and
   which side, under **Plate faces**).
3. Leave **File units** and **Up axis** on Auto unless the part comes in at
   the wrong size or lying down. Auto treats STL and 3MF as Z-up and OBJ as
   Y-up, and reads small models as metres and others as millimetres.
4. Press **Choose armour files...** and pick one or more files. With
   **Auto-fit on import** on, each part is fitted straight away.

To try it out, use the parts in `samples/armour/` (next to the app in a
download, or in the repository).

### Adjust and fit

Click a part in the 3D view or in the **Pieces** list to select it, then:

- drag the part to slide it, an arrow to move along one axis, a ring to turn
  it, or the white centre box to scale it;
- or type exact values under **Selected piece** (position in mm, rotation in
  degrees, scale in %, overall or per axis).

Under **Selected piece** you also have **Snap to body**, **Auto-fit**,
**Mirror to other side**, **Realign...** and **Export scaled STL...**. Set
the air gap (Tight, Loose or Custom) and whether parts keep their proportions
or stretch to fit, in the **Fit** section. **Auto-fit all pieces** there fits
everything at once.

Watch the colours: **red** means the part cuts into the body, **amber** means
it's closer than your air gap, and plain metal means it's clear. The Pieces
list shows the same warning with the distance.

If a part was modelled lying down or at an angle, select it and press
**Realign...** (also on the right-click menu in the Pieces list). Turn it
until the guide line runs through it the way the limb does, with the arrow
pointing out of the front, or press **Guess from shape**, then **Save
orientation**.

### Get the scale for printing

Press **Scale Report** to see every part's scale, whether it collides, and
how close it gets to the body. **Copy as CSV** and **Save CSV...** give you a
table with the scale per axis and the scaled size in mm. To print a fitted
part directly, use **Export scaled STL...**, which writes it in mm with the
scale applied.

### Save your work

**Save Project** and **Load Project** save and open everything: the body,
appearance, fit settings and every armour piece with its placement.

### Controls

| Action | Control |
| --- | --- |
| Orbit the camera | Left-drag on empty space |
| Move the view up and down | Right-drag |
| Zoom | Mouse wheel |
| Select a part | Click it in the view or in the Pieces list |
| Move / turn / scale a part | Drag the part, an arrow, a ring or the centre box |
| Turn in 15° steps | Hold Ctrl while dragging a ring |
| Part options (Realign, Delete) | Right-click a row in the Pieces list |
| Save project | Ctrl+S (Cmd+S on macOS) |
| Save project as | Ctrl+Shift+S |
| Open project | Ctrl+O |
| Close a dialog | Esc |

For every detail of importing, fitting and the collision check, see
[docs/armour.md](docs/armour.md).

## Where settings are saved

The theme choice is saved in `settings.cfg` in Godot's user data folder:
`%APPDATA%\Godot\app_userdata\ArmourForge` on Windows,
`~/.local/share/godot/app_userdata/ArmourForge` on Linux and
`~/Library/Application Support/Godot/app_userdata/ArmourForge` on macOS.
Projects, CSV files and exported STLs go wherever you choose to save them.

## Known limits

- Large STL files (hundreds of thousands of triangles) take a few seconds to
  load.
- 3MF files that store their meshes as separate parts (some slicer project
  files) can't be read. Export the plain model from the slicer instead.
- The body is fitted standing; there are no poses yet.
- The macOS build hasn't been tested on a real Mac yet.

## Development

- [docs/development.md](docs/development.md): project layout, running the
  tests and adding a theme.
- [docs/building.md](docs/building.md): export presets, the GitHub Actions
  build and code signing.
- [docs/asset-pipeline.md](docs/asset-pipeline.md): how the bodies, hair and
  makeup masks are made from MakeHuman data in Blender.
- [docs/armour.md](docs/armour.md): how armour import, fitting and the
  collision check work.

To make a build yourself, install the matching export templates in Godot
(**Editor > Manage Export Templates**), then use **Project > Export**. Or run
`tools/package_release.sh`, which exports all three systems and packages
them for a release (see [docs/building.md](docs/building.md)).

## Licence

ArmourForge is free to use, change and share for **non-commercial**
purposes under the [PolyForm Noncommercial License 1.0.0](LICENSE.md).
Personal projects, hobby use, research, teaching and charities are all fine.
Commercial use, such as selling ArmourForge or using it in a paid product or
service, needs permission from Andi Gordon.

Third-party assets keep their own licences, listed below.

## Credits and licences

- **Bodies, hair, skin, eyes and other character assets**:
  [MakeHuman](http://www.makehumancommunity.org) data, released as **CC0**,
  exported with MPFB (the MakeHuman plugin for Blender). No MPFB code is
  included.
- **Fonts**: Orbitron, Rajdhani, Cinzel and EB Garamond from
  [Google Fonts](https://github.com/google/fonts), under the
  **SIL Open Font License 1.1** (each font folder has its `OFL.txt`).
- **Engine**: [Godot Engine](https://godotengine.org/), MIT licence.

The full list of assets and where each comes from is in
[assets/LICENSES.md](assets/LICENSES.md).
