# Armour import and fitting

ArmourForge loads armour parts from STL, OBJ or 3MF files, puts them on a
body part, fits them with an air gap and reports how much each file needs to
be scaled to fit the character.

The **Armour** panel on the right is built around the **Pieces** list. Each
row shows the part's name and current scale, with its body part in smaller
text underneath. The eye at the start of a row shows or hides that part, and
right-clicking a row offers **Realign...** and **Delete**. Every section on
both side panels folds away when you click its header.

## Importing

Press **Add Armour** in the top bar. The dialog has the import settings; Esc,
**Close** or a click outside it closes it.

1. Pick the **Body part**: helmet, gorget, the torso sections (cuirass all
   round, chest plate, back plate, abdomen, lower back, hips/faulds), and left
   or right shoulder, upper arm, elbow, forearm, hand, thigh, knee, lower leg
   and foot.
2. Pick the **Type**:
   - **Encasing** pieces wrap around the body part (helmets, vambraces,
     greaves, a full cuirass). They can be open at the back or have a face
     opening.
   - **Plate** pieces sit on one side. **Plate faces** says which way (front,
     back, outer side, top, or shoulder for pauldrons).
3. **File units**: Auto treats anything under 3 units across as metres and
   everything else as millimetres. 3MF files say their unit, and Auto uses
   it. **Up axis**: Auto means Z up for STL and 3MF (the 3D printing
   convention) and Y up for OBJ. Models are expected to face front the way
   Blender and most CAD tools do (−Y in a Z-up file).
4. Press **Choose armour files...** (you can pick several at once). The
   dialog closes when they import, and the last one is selected.

With **Auto-fit on import** on, the part is fitted straight away. With it
off, it snaps onto the body part at the file's real size.

Sample parts to try are in `samples/armour/`, next to the app in a download
or in the repository.

## Adjusting

Click a part in the 3D view (or in the **Pieces** list) to select it. In the
view you can then:

- drag the part itself to slide it across the screen,
- drag the red, green or blue arrow to move it along X, Y or Z,
- drag the red, green or blue ring to turn it around X, Y or Z (hold Ctrl
  to turn in 15° steps). This sets the same **Rotation** numbers as the
  panel, on top of the orientation saved in **Realign...**, which it never
  changes, so **Snap to body** still turns the part back to that,
- drag the white box in the middle to scale it (right or up grows it), up to
  99999%.

Left-drags that start away from the armour still orbit the camera.

The **Selected piece** section has the same controls as numbers:

- **Position** in mm. X is across, Y runs along the body part (up the limb,
  or up for the head and torso), Z is forward.
- **Rotation** in degrees, around the same axes.
- **Scale** overall, or per file axis X / Y / Z as a slicer shows them,
  anywhere from 10% to 99999%. Type a value into a box, or drag the slider
  under the overall scale: it is logarithmic, so 10-400% uses most of its
  length and the far end reaches 99999%. The arrows step 1% below 1000%,
  10% up to 10000% and 100% above. **Look at it** backs the camera off far
  enough to see a scaled-up part, and auto-fit can grow a part that was
  modelled too small (up to the same limit).
- **Snap to body** puts it back in place at its current scale.
- **Auto-fit** fits it again with the current air gap.
- **Mirror to other side** copies a left part to the right (or the other way),
  mirrored.
- **Export scaled STL...** writes the part in mm with the fit scale applied,
  in the file's original axes, ready for a slicer.

The info under the buttons shows the scale, the scaled size and the gap to
the skin (closest and average). It warns if the part cuts into the body.

## Collision colours

Every visible part is checked against the whole body (skin and underwear,
the same surface auto-fit uses), not just its own body part:

- **Red**: the part cuts into the body. The pieces list shows a red dot and
  how deep, for example "cuts in 3.0 mm".
- **Amber**: it doesn't touch, but somewhere it is closer than the air gap.
  The list shows an amber dot and the distance.
- **Normal metal**: it is at least the air gap away everywhere.

The colour updates as you move, turn or scale a part (handles or the boxes),
change the air gap, or change the body. While you drag, a quicker check runs
on fewer points; the full check follows a moment after you stop. Hidden parts
are not checked. The scale report and CSV show the same result ("Closest to
body mm" and "Fit check" columns).

How it works: the body's vertices go into a grid of 2 cm boxes. Each point
on the part finds the nearest body vertex, and its distance is taken along
that vertex's outward normal, so points under the skin come out negative.
The closest few are then measured exactly against the body's triangles.
Auto-fit only looks at the part's own body part, so a part that fits its
limb can still show red where it reaches past it (a greave into the top of
the foot, a pauldron into the neck).

## Fitting

- **Air gap**: Tight is 3 mm, Loose is 10 mm, or choose Custom and type a
  value in mm. The gap is measured from the skin and the underwear.
- **Scaling**: **Keep proportions** scales evenly. **Stretch to fit** lets an
  encasing part's width and depth scale separately (and the height too, for
  helmets and other round parts). Plates always scale evenly.
- **Refit when the body changes** refits every part after a measurement or
  body change. Without it, parts move with their body part and keep their
  scale, and the gap readout updates.

How it works: the body part's skin is cut out using the skeleton's skin
weights. Around that part, the space is split into slices along the limb and
sectors around it (or directions from the centre, for the head and joints).
In each cell the outermost skin point is compared with the innermost armour
surface point. Only cells the armour covers count.

- An **encasing** part is centred on the body part, nudged around to find
  the snuggest position, and scaled to the smallest size where every covered
  cell has at least the air gap.
- A **plate** is scaled to the width of the body part, then pushed out along
  its facing direction until its closest point has the air gap.

The gap is measured straight out from the centre of the limb or head, so it
is a close approximation rather than the exact shortest distance, which is
good enough for a few millimetres of clearance.

## Scale report

Press **Scale Report** in the top bar to open the report in its own dialog
(Esc, **Close** or a click outside closes it). It lists every part with its
scale (one percentage if it's even, otherwise X / Y / Z in the file's axes)
and whether it collides, sits inside the air gap or is clear. **Copy as
CSV** and **Save CSV...** give a table with the scale per axis, the scaled
size in mm, the closest and average gaps over its body part, and the
whole-body check.

## Limits

- Large STL files (hundreds of thousands of triangles) take a few seconds to
  load because the loaders are written in GDScript.
- 3MF files that keep their meshes in separate model parts (the production
  extension used by some slicer projects) are not read; export the plain
  model from the slicer instead. Everything in one file becomes one part.
- The body is fitted in its standing pose; parts are not yet animated with a
  pose.

Armour is kept between sessions by saving a project (**Save Project** in the
top bar); see the README.

## Code

| Path | What it is |
| --- | --- |
| `scripts/armour/mesh_importer.gd` | STL / OBJ / 3MF loaders, unit and axis conversion, STL export |
| `scripts/armour/armour_slots.gd` | Body parts armour attaches to, by bone |
| `scripts/armour/body_probe.gd` | Reads the current body shape and cuts out a body part |
| `scripts/armour/armour_fitter.gd` | Gap measurement and auto-fit |
| `scripts/armour/armour_collision.gd` | Whole-body collision check behind the red / amber colours |
| `scripts/armour/armour_piece.gd` | One imported part and its placement |
| `scripts/armour/armour_layer.gd` | Keeps parts on the character, report and CSV |
| `scripts/armour/armour_ui.gd` | The Armour panel |
| `scripts/armour/armour_gizmo.gd` | Click-to-select and move/rotate/scale handles in the 3D view |
| `tests/armour_test.gd` | Headless test: `godot --headless -s res://tests/armour_test.gd` |
| `tests/armour_screenshot.gd` | Renders the character wearing the sample parts |
| `tests/collision_screenshot.gd` | Renders red, amber and normal parts |
