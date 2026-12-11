class_name ArmourGizmo
extends Node3D
## Click to select armour pieces in the 3D view, and move or scale the
## selected piece with handles:
##
## - Click a piece to select it.
## - Drag a piece to slide it across the screen.
## - Drag a coloured arrow to move along that axis (red X across, green Y
##   along the body part, blue Z forward, as in the panel).
## - Drag the white box in the middle to scale (right or up grows it).
##
## Left-drags that don't start on a piece or handle still orbit the camera.

signal piece_clicked(piece: ArmourPiece)

const AXIS_COLORS := [Color(0.95, 0.3, 0.3), Color(0.35, 0.9, 0.35), Color(0.35, 0.55, 1.0)]
const HANDLE_PICK_PX := 12.0
const SCREEN_SIZE := 0.07  # handle length as a fraction of camera distance

enum Drag { NONE, AXIS, FREE, SCALE }

var layer: ArmourLayer
var camera: Camera3D
var piece: ArmourPiece  # the selected piece

var _axes: Array[Node3D] = []
var _axis_mats: Array[StandardMaterial3D] = []
var _scale_box: MeshInstance3D
var _scale_mat: StandardMaterial3D
var _drag := Drag.NONE
var _drag_axis := -1
var _press_pos := Vector2.ZERO
var _moved := false
var _start_offset := Vector3.ZERO
var _start_scale := Vector3.ONE
var _start_t := 0.0
var _start_point := Vector3.ZERO
var _drag_origin := Vector3.ZERO
var _drag_dir := Vector3.ZERO
var _drag_plane := Plane()


func setup(l: ArmourLayer, cam: Camera3D) -> void:
	layer = l
	camera = cam
	_build()
	visible = false


func select(p: ArmourPiece) -> void:
	piece = p


func _build() -> void:
	for i in 3:
		var mat := _handle_material(AXIS_COLORS[i])
		_axis_mats.append(mat)
		var arm := Node3D.new()
		var shaft := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.025
		cyl.bottom_radius = 0.025
		cyl.height = 0.8
		shaft.mesh = cyl
		shaft.position.y = 0.4
		shaft.material_override = mat
		arm.add_child(shaft)
		var tip := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.08
		cone.height = 0.2
		tip.mesh = cone
		tip.position.y = 0.9
		tip.material_override = mat
		arm.add_child(tip)
		# Arms are built along +Y; turn them onto X and Z.
		if i == 0:
			arm.rotation.z = -PI / 2.0
		elif i == 2:
			arm.rotation.x = PI / 2.0
		add_child(arm)
		_axes.append(arm)
	_scale_mat = _handle_material(Color(0.95, 0.95, 0.95))
	_scale_mat.render_priority = 20  # draw over an arrow pointing at the camera
	_scale_box = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.24
	_scale_box.mesh = box
	_scale_box.material_override = _scale_mat
	add_child(_scale_box)


func _handle_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.no_depth_test = true  # always visible, even inside the armour
	m.render_priority = 10
	return m


func _process(_delta: float) -> void:
	if piece == null or not is_instance_valid(piece) or not piece.is_inside_tree():
		piece = null
		visible = false
		return
	if not piece.visible:  # hidden from the pieces list: no handles
		visible = false
		return
	visible = true
	global_transform = Transform3D(piece.frame.basis.orthonormalized(), piece.global_position)
	var size := camera.global_position.distance_to(global_position) * SCREEN_SIZE
	scale = Vector3.ONE * size
	if _drag == Drag.NONE:
		_highlight(_handle_at(get_viewport().get_mouse_position()))


func _highlight(h: int) -> void:
	for i in 3:
		_axis_mats[i].albedo_color = AXIS_COLORS[i].lightened(0.45) if h == i else AXIS_COLORS[i]
	_scale_mat.albedo_color = Color(1, 0.85, 0.3) if h == 3 else Color(0.95, 0.95, 0.95)


## World direction of a gizmo axis (0 X, 1 Y, 2 Z).
func axis_dir(i: int) -> Vector3:
	return global_transform.basis.orthonormalized()[i]


## Which handle is under a screen point: 0-2 an axis arrow, 3 the scale box,
## -1 none.
func _handle_at(pos: Vector2) -> int:
	if not visible or piece == null:
		return -1
	var o := global_position
	if camera.is_position_behind(o):
		return -1
	var o2 := camera.unproject_position(o)
	if pos.distance_to(o2) <= HANDLE_PICK_PX * 1.3:
		return 3
	var best := -1
	var best_d := HANDLE_PICK_PX
	for i in 3:
		var tip := camera.unproject_position(o + axis_dir(i) * scale.x)
		var d := pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, o2, tip))
		if d < best_d and pos.distance_to(o2) > HANDLE_PICK_PX * 1.3:
			best_d = d
			best = i
	return best


## The piece under a screen point, nearest first, or null.
func pick_piece(pos: Vector2) -> ArmourPiece:
	var from := camera.project_ray_origin(pos)
	var dir := camera.project_ray_normal(pos)
	var best: ArmourPiece = null
	var best_d := INF
	for p in layer.pieces():
		if not p.visible:
			continue
		var inv := p.global_transform.affine_inverse()
		var lf := inv * from
		var ld := (inv.basis * dir)
		if p.get_aabb().intersects_ray(lf, ld) == null:
			continue
		var tris := p.triangles
		for i in range(0, tris.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(lf, ld, tris[i], tris[i + 1], tris[i + 2])
			if hit != null:
				var d := from.distance_to(p.global_transform * (hit as Vector3))
				if d < best_d:
					best_d = d
					best = p
	return best


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_on_press(event.position)
		elif _drag != Drag.NONE or _moved:
			_drag = Drag.NONE
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _drag != Drag.NONE \
			and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_on_drag(event.position)
		get_viewport().set_input_as_handled()


func _on_press(pos: Vector2) -> void:
	_moved = false
	_press_pos = pos
	var h := _handle_at(pos)
	if h >= 0:
		_begin(Drag.SCALE if h == 3 else Drag.AXIS, h, pos)
		get_viewport().set_input_as_handled()
		return
	var hit := pick_piece(pos)
	if hit:
		if hit != piece:
			piece = hit
			piece_clicked.emit(hit)
		_begin(Drag.FREE, -1, pos)
		get_viewport().set_input_as_handled()


func _begin(mode: Drag, axis: int, pos: Vector2) -> void:
	_drag = mode
	_drag_axis = axis
	_start_offset = piece.offset
	_start_scale = piece.scale_factors
	# Fix the axis line and plane at the start, since the gizmo moves with
	# the piece during the drag.
	_drag_origin = piece.global_position
	if mode == Drag.AXIS:
		_drag_dir = axis_dir(axis)
		_start_t = _axis_param(pos)
	elif mode == Drag.FREE:
		_drag_plane = Plane(-camera.global_transform.basis.z, _drag_origin)
		_start_point = _plane_point(pos)


func _on_drag(pos: Vector2) -> void:
	if piece == null or not is_instance_valid(piece):
		_drag = Drag.NONE
		return
	if pos.distance_to(_press_pos) > 3.0:
		_moved = true
	if not _moved:
		return
	var frame_inv := piece.frame.basis.orthonormalized().transposed()
	match _drag:
		Drag.AXIS:
			var dt := _axis_param(pos) - _start_t
			var local := Vector3.ZERO
			local[_drag_axis] = dt
			piece.offset = _start_offset + local
		Drag.FREE:
			var p := _plane_point(pos)
			piece.offset = _start_offset + frame_inv * (p - _start_point)
		Drag.SCALE:
			var d := pos - _press_pos
			var k := exp((d.x - d.y) * 0.004)
			piece.scale_factors = _start_scale * clampf(k, 0.1, 10.0)
	layer.placement_edited(piece)


## Position along the dragged axis line closest to the mouse ray.
func _axis_param(pos: Vector2) -> float:
	var from := camera.project_ray_origin(pos)
	var dir := camera.project_ray_normal(pos)
	var a := _drag_dir
	var o := _drag_origin
	# Closest points between the axis line (o + a t) and the ray (from + dir s).
	var w := o - from
	var b := a.dot(dir)
	var denom := 1.0 - b * b
	if denom < 1e-5:  # looking straight down the axis
		return 0.0
	return (b * w.dot(dir) - w.dot(a)) / denom


## Mouse ray hit on the plane through the piece facing the camera.
func _plane_point(pos: Vector2) -> Vector3:
	var hit: Variant = _drag_plane.intersects_ray(camera.project_ray_origin(pos),
			camera.project_ray_normal(pos))
	return hit if hit != null else _drag_origin
