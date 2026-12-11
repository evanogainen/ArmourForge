class_name ArmourLayer
extends Node3D
## Holds the imported armour pieces and keeps them on the character.
##
## Pieces live here rather than under the body, so switching body (female or
## male) keeps them. When the body changes they move with their slot, and can
## refit themselves (refit_on_change).

signal pieces_changed
signal piece_updated(piece: ArmourPiece)

const GAP_TIGHT_MM := 3.0
const GAP_LOOSE_MM := 10.0

var character: Character
var slots := ArmourSlots.all()
var gap_mm := GAP_TIGHT_MM
var stretch := false
var refit_on_change := false

var _probe := BodyProbe.new()
var _probe_body: Node
var _regions := {}   # slot id -> region dictionary
var _fitters := {}   # slot id -> ArmourFitter
var _refresh_timer := Timer.new()


func setup(c: Character) -> void:
	character = c
	_refresh_timer.one_shot = true
	_refresh_timer.wait_time = 0.25
	_refresh_timer.timeout.connect(refresh)
	add_child(_refresh_timer)
	# Character connected first, so the body is already updated when these run.
	c.measurements.measurements_changed.connect(_refresh_timer.start)


func pieces() -> Array[ArmourPiece]:
	var out: Array[ArmourPiece] = []
	for child in get_children():
		if child is ArmourPiece:
			out.append(child)
	return out


func has_body() -> bool:
	return _ensure_probe()


func _ensure_probe() -> bool:
	if character == null or character._body_root == null:
		return false
	if _probe_body != character._body_root or not is_instance_valid(_probe_body):
		_regions.clear()
		_fitters.clear()
		_probe_body = character._body_root
		if not _probe.setup(_probe_body):
			_probe_body = null
			return false
	return _probe_body != null


func region(slot_id: String) -> Dictionary:
	if not _ensure_probe():
		return {}
	if not _regions.has(slot_id):
		_regions[slot_id] = _probe.region(slots[slot_id])
	return _regions[slot_id]


func _fitter(slot_id: String) -> ArmourFitter:
	if not _fitters.has(slot_id):
		var f := ArmourFitter.new()
		f.set_body(region(slot_id).points, slots[slot_id].proj)
		_fitters[slot_id] = f
	var fitter: ArmourFitter = _fitters[slot_id]
	fitter.gap = gap_mm / 1000.0
	return fitter


func _extent(slot_id: String) -> float:
	var s: Vector3 = region(slot_id).size
	return maxf(s.x, s.z) if slots[slot_id].proj == "cyl" else maxf(s.x, maxf(s.y, s.z))


## Saves the orientation set in the Realign dialog, remembers it for the
## file, and puts the piece back on the body (auto-fit, or snap keeping its
## scale). The hand-set rotation is cleared, since it was relative to the old
## orientation.
func set_orientation(piece: ArmourPiece, b: Basis, refit := true) -> void:
	piece.orientation = b.orthonormalized()
	piece.rotation_deg = Vector3.ZERO
	ArmourOrientationStore.remember(piece)
	if refit:
		auto_fit(piece)
	else:
		snap(piece)


## Which way the piece should face in the slot frame: the plate's facing
## side for plates, the front of the body otherwise.
func facing_vector(piece: ArmourPiece) -> Vector3:
	if piece.fit_type == ArmourSlots.FitType.PLATE and not region(piece.slot_id).is_empty():
		return _plate_normal(piece).normalized()
	return Vector3.BACK


## Normal for plates in the slot frame.
func _plate_normal(piece: ArmourPiece) -> Vector3:
	var world := ArmourSlots.side_vector(slots[piece.slot_id], piece.side)
	return region(piece.slot_id).frame.basis.transposed() * world


## Imports a file onto a slot. Returns the piece, or a String error.
func import_piece(path: String, slot_id: String, fit_type: int, side: String,
		units := ArmourMeshImporter.Units.AUTO, up := -1, auto_fit := true) -> Variant:
	if not slots.has(slot_id):
		return "Unknown slot %s" % slot_id
	if region(slot_id).is_empty():
		return "This body has no %s region (armour needs the MPFB body)" % slots[slot_id].label
	var piece := ArmourPiece.new()
	var err := piece.load_from(path, units, up)
	if err != "":
		piece.free()
		return err
	piece.slot_id = slot_id
	piece.fit_type = fit_type
	piece.side = side
	piece.orientation = ArmourOrientationStore.lookup(piece)
	add_child(piece)
	if auto_fit:
		self.auto_fit(piece)
	else:
		snap(piece)
	pieces_changed.emit()
	return piece


## Reloads a piece's file with new units or up axis, keeping its slot.
func reload_piece(piece: ArmourPiece, units: int, up: int) -> String:
	var err := piece.load_from(piece.source_path, units, up, piece.mirrored)
	if err == "":
		# A new up axis turns the mesh, so the old orientation no longer fits.
		piece.orientation = ArmourOrientationStore.lookup(piece)
		snap(piece)
	return err


## Copies a piece to the opposite side of the body, mirrored.
func mirror_piece(piece: ArmourPiece) -> ArmourPiece:
	var target: String = slots[piece.slot_id].get("mirror_of", "")
	if target == "":
		return null
	var copy := ArmourPiece.new()
	copy.source_path = piece.source_path
	copy.units = piece.units
	copy.resolved_units = piece.resolved_units
	copy.up_axis = piece.up_axis
	copy.mirrored = not piece.mirrored
	var raw := ArmourMeshImporter.load_file(piece.source_path)
	if not raw.ok:
		copy.free()
		return null
	copy.set_triangles(ArmourMeshImporter.to_godot(raw.triangles, piece.resolved_units, piece.up_axis))
	copy.name = piece.name + "_mirror"
	copy.slot_id = target
	copy.fit_type = piece.fit_type
	copy.side = piece.side
	copy.scale_factors = piece.scale_factors
	copy.orientation = ArmourPiece.mirror_basis(piece.orientation)
	# Mirror the placement across the body's midline (X in world terms).
	copy.rotation_deg = Vector3(piece.rotation_deg.x, -piece.rotation_deg.y, -piece.rotation_deg.z)
	add_child(copy)
	copy.frame = region(target).frame
	copy.offset = _mirror_offset(piece, target)
	copy.apply_placement()
	measure(copy)
	pieces_changed.emit()
	return copy


func _mirror_offset(piece: ArmourPiece, target: String) -> Vector3:
	var src_frame: Transform3D = region(piece.slot_id).frame
	var dst_frame: Transform3D = region(target).frame
	var world_off := src_frame.basis * piece.offset
	world_off.x = -world_off.x
	return dst_frame.basis.transposed() * world_off


func remove_piece(piece: ArmourPiece) -> void:
	remove_child(piece)
	piece.queue_free()
	pieces_changed.emit()


## Puts a piece roughly in place without changing its scale: centred on the
## slot, and plates pushed out to sit the air gap away from the skin.
func snap(piece: ArmourPiece) -> void:
	var r := region(piece.slot_id)
	if r.is_empty():
		return
	piece.frame = r.frame
	piece.offset = Vector3.ZERO
	if piece.fit_type == ArmourSlots.FitType.PLATE:
		var res := _fitter(piece.slot_id).fit_plate(piece.samples, piece.placement_basis(),
				_plate_normal(piece), r.points, _uniform(piece.scale_factors))
		piece.offset = res.offset
	piece.apply_placement()
	measure(piece)


## Scales and positions a piece to fit with the air gap. Rotation is kept.
func auto_fit(piece: ArmourPiece) -> bool:
	var r := region(piece.slot_id)
	if r.is_empty():
		return false
	piece.frame = r.frame
	var f := _fitter(piece.slot_id)
	var res: Dictionary
	if piece.fit_type == ArmourSlots.FitType.PLATE:
		res = f.fit_plate(piece.samples, piece.placement_basis(), _plate_normal(piece), r.points)
	else:
		res = f.fit_encasing(piece.samples, piece.placement_basis(), stretch, _extent(piece.slot_id))
	piece.scale_factors = res.scale
	piece.offset = res.offset
	piece.apply_placement()
	measure(piece)
	return res.ok


func measure(piece: ArmourPiece) -> Dictionary:
	if region(piece.slot_id).is_empty():
		piece.clearance = {}
	else:
		piece.clearance = _fitter(piece.slot_id).clearance(piece.samples,
				piece.placement_basis(), piece.scale_factors, piece.offset)
	piece_updated.emit(piece)
	return piece.clearance


## Call after changing a piece's offset, rotation or scale by hand.
func placement_edited(piece: ArmourPiece) -> void:
	piece.apply_placement()
	measure(piece)


## Re-reads the body (after measurements or sex change) and moves every
## piece with its slot.
func refresh() -> void:
	_regions.clear()
	_fitters.clear()
	if not _ensure_probe():
		return
	for piece in pieces():
		var r := region(piece.slot_id)
		if r.is_empty():
			continue
		if refit_on_change:
			auto_fit(piece)
		else:
			piece.frame = r.frame
			piece.apply_placement()
			measure(piece)


func set_gap_mm(mm: float) -> void:
	gap_mm = maxf(mm, 0.0)


static func _uniform(s: Vector3) -> float:
	return (s.x + s.y + s.z) / 3.0


# --- Report -----------------------------------------------------------------

## One row per piece, scales as percentages in the file's own axes.
func report() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for p in pieces():
		var fs := p.file_scale()
		var gap_min: float = p.clearance.get("min", INF)
		var gap_mean: float = p.clearance.get("mean", INF)
		rows.append({
			"piece": p.display_name(),
			"oriented": p.has_orientation(),
			"orientation_deg": p.orientation_deg(),
			"slot": slots[p.slot_id].label,
			"type": ArmourSlots.FIT_LABELS[p.fit_type],
			"scale_x": fs.x * 100.0, "scale_y": fs.y * 100.0, "scale_z": fs.z * 100.0,
			"uniform": is_equal_approx(fs.x, fs.y) and is_equal_approx(fs.y, fs.z),
			"size_mm": p.file_size_mm(),
			"min_gap_mm": gap_min * 1000.0 if gap_min != INF else NAN,
			"mean_gap_mm": gap_mean * 1000.0 if gap_mean != INF else NAN,
			"intersects": gap_min < 0.0,
		})
	return rows


func report_csv() -> String:
	var lines := PackedStringArray(["Piece,Slot,Type,Scale X %,Scale Y %,Scale Z %,"
			+ "Width mm,Depth mm,Height mm,Min gap mm,Mean gap mm,Intersects,"
			+ "Realigned,Orientation X deg,Orientation Y deg,Orientation Z deg"])
	for r in report():
		var o: Vector3 = r.orientation_deg
		lines.append("\"%s\",\"%s\",%s,%.2f,%.2f,%.2f,%.1f,%.1f,%.1f,%.1f,%.1f,%s,%s,%.1f,%.1f,%.1f" % [
			r.piece, r.slot, r.type, r.scale_x, r.scale_y, r.scale_z,
			r.size_mm.x, r.size_mm.y, r.size_mm.z, r.min_gap_mm, r.mean_gap_mm,
			"yes" if r.intersects else "no", "yes" if r.oriented else "no", o.x, o.y, o.z])
	return "\n".join(lines) + "\n"
