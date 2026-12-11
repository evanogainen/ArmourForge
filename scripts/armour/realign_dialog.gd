class_name ArmourRealignDialog
extends Control
## The Realign dialog: one armour piece on its own in a small 3D view, with a
## guide line running top to bottom through the middle. The user turns the
## piece until the line runs through its centre the way the limb (or body)
## runs through it, and the arrow at the foot of the line points the way the
## piece should face. Saving stores the result as the piece's orientation
## (ArmourPiece.orientation), which snapping and auto-fit then build on.
##
## Drag the piece with the left button to turn it, drag with the right button
## to look around it, scroll to zoom. Like the Add Armour dialog it is made of
## themed controls over the view, so it follows the UI theme.

signal saved(piece: ArmourPiece, orientation: Basis, refit: bool)

const AXIS_LABELS := ["Tip (X)", "Turn (Y)", "Lean (Z)"]
const AXIS_TIPS := [
	"Tips the part towards or away from you, around the left-right axis.",
	"Turns the part around the guide line.",
	"Leans the part to the left or right, around the front-back axis.",
]
const DRAG_SPEED := 0.01

var piece: ArmourPiece
var orientation := Basis.IDENTITY

var _title: Label
var _hint: Label
var _status: Label
var _refit: CheckBox
var _spins: Array[SpinBox] = []
var _updating := false

var _view: SubViewportContainer
var _viewport: SubViewport
var _env: Environment
var _camera: Camera3D
var _model: MeshInstance3D
var _model_mat := StandardMaterial3D.new()
var _guide_mat := StandardMaterial3D.new()
var _arrow_mat := StandardMaterial3D.new()
var _guide: MeshInstance3D
var _arrow: Node3D
var _labels: Array[Label3D] = []   # top, bottom, facing
var _yaw := 0.35
var _pitch := 0.2
var _zoom := 1.0
var _extent := 0.3
var _drag := MOUSE_BUTTON_NONE


func _init() -> void:
	name = "RealignDialog"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var win := PanelContainer.new()
	center.add_child(win)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	win.add_child(box)

	var title_row := HBoxContainer.new()
	_title = Label.new()
	_title.text = "Realign"
	_title.theme_type_variation = "PanelTitle"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_row.add_child(_title)
	var close := Button.new()
	close.text = "Close"
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(close_dialog)
	title_row.add_child(close)
	box.add_child(title_row)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	box.add_child(body)

	# --- 3D view ---
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	_view = SubViewportContainer.new()
	_view.stretch = true
	_view.custom_minimum_size = Vector2(540, 480)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_on_view_input)
	left.add_child(_view)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_view.add_child(_viewport)
	_build_scene()
	resized.connect(_fit_view)
	var views := HBoxContainer.new()
	views.add_theme_constant_override("separation", 6)
	left.add_child(views)
	var views_label := Label.new()
	views_label.text = "View"
	views_label.theme_type_variation = "HintLabel"
	views.add_child(views_label)
	for v in [["Front", 0.0, 0.0], ["Side", PI / 2.0, 0.0], ["Top", 0.0, PI / 2.0 - 0.001],
			["Angled", 0.6, 0.3]]:
		var b := Button.new()
		b.text = v[0]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(set_view.bind(v[1], v[2]))
		views.add_child(b)

	# --- Controls ---
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.custom_minimum_size.x = 320
	body.add_child(right)
	_hint = Label.new()
	_hint.theme_type_variation = "HintLabel"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_hint)

	var rot := CollapsibleSection.add_to(right, "Rotation").content
	for i in 3:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		row.tooltip_text = AXIS_TIPS[i]
		var l := Label.new()
		l.text = AXIS_LABELS[i]
		l.custom_minimum_size.x = 72
		l.tooltip_text = AXIS_TIPS[i]
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(l)
		row.add_child(_step_button("-90", i, -90.0))
		row.add_child(_step_button("-5", i, -5.0))
		var sb := SpinBox.new()
		sb.min_value = -180.0
		sb.max_value = 180.0
		sb.step = 0.5
		sb.custom_arrow_step = 1.0
		sb.suffix = "°"
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.value_changed.connect(_on_spin_changed)
		row.add_child(sb)
		_spins.append(sb)
		row.add_child(_step_button("+5", i, 5.0))
		row.add_child(_step_button("+90", i, 90.0))
		rot.add_child(row)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 6)
	rot.add_child(tools)
	var guess := Button.new()
	guess.text = "Guess from shape"
	guess.tooltip_text = "Turns the part so its longest direction runs along the line."
	guess.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guess.pressed.connect(guess_from_shape)
	tools.add_child(guess)
	var reset := Button.new()
	reset.text = "Reset"
	reset.tooltip_text = "Back to the file as it was modelled."
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset.pressed.connect(func() -> void: set_orientation(Basis.IDENTITY))
	tools.add_child(reset)
	var help := Label.new()
	help.theme_type_variation = "HintLabel"
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.text = "In the view: drag the part to turn it, right-drag to look around, scroll to zoom. " \
			+ "Check it from the front and the side."
	rot.add_child(help)

	_refit = CheckBox.new()
	_refit.text = "Auto-fit after saving"
	_refit.tooltip_text = "Off: the part is snapped back onto the body at its current scale."
	_refit.button_pressed = true
	right.add_child(_refit)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(spacer)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	actions.alignment = BoxContainer.ALIGNMENT_END
	right.add_child(actions)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(close_dialog)
	actions.add_child(cancel)
	var save := Button.new()
	save.text = "Save orientation"
	save.theme_type_variation = "AccentButton"
	save.pressed.connect(save_and_close)
	actions.add_child(save)


func _step_button(text: String, axis: int, deg: float) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = AXIS_TIPS[axis]
	b.pressed.connect(func() -> void:
		var a: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][axis]
		set_orientation(Basis(a, deg_to_rad(deg)) * orientation))
	return b


func _build_scene() -> void:
	var we := WorldEnvironment.new()
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.06, 0.07, 0.08)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(1, 1, 1)
	_env.ambient_light_energy = 0.45
	we.environment = _env
	_viewport.add_child(we)

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.current = true
	_viewport.add_child(_camera)
	# Lights ride with the camera so the side facing you is always lit.
	var key := DirectionalLight3D.new()
	key.light_energy = 1.2
	key.rotation = Vector3(-0.5, -0.4, 0.0)
	_camera.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.5
	fill.rotation = Vector3(-0.2, 2.6, 0.0)
	_camera.add_child(fill)

	_model_mat.albedo_color = Color(0.72, 0.74, 0.78)
	_model_mat.metallic = 0.3
	_model_mat.roughness = 0.45
	_model_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_model = MeshInstance3D.new()
	_model.material_override = _model_mat
	_viewport.add_child(_model)

	# The guide line and the facing arrow draw over the part, so the line
	# shows where it passes through the middle.
	for m in [_guide_mat, _arrow_mat]:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.no_depth_test = true
		m.render_priority = 10
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_guide = MeshInstance3D.new()
	var line := CylinderMesh.new()
	line.radial_segments = 8
	line.rings = 1
	_guide.mesh = line
	_guide.material_override = _guide_mat
	_viewport.add_child(_guide)

	_arrow = Node3D.new()
	_viewport.add_child(_arrow)
	var shaft := MeshInstance3D.new()
	shaft.name = "Shaft"
	shaft.mesh = CylinderMesh.new()
	shaft.material_override = _arrow_mat
	_arrow.add_child(shaft)
	var tip := MeshInstance3D.new()
	tip.name = "Tip"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	tip.mesh = cone
	tip.material_override = _arrow_mat
	_arrow.add_child(tip)

	for i in 3:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.render_priority = 11
		l.font_size = 32
		l.outline_size = 8
		l.outline_modulate = Color(0, 0, 0, 0.8)
		_viewport.add_child(l)
		_labels.append(l)
	apply_colours(Color(0.3, 0.8, 0.9), Color(0.9, 0.92, 0.94), Color(0.06, 0.07, 0.08))


## Theme colours: the guide line in the accent, the arrow and labels in the
## text colour, the view background a darker panel colour.
func apply_theme_spec(spec: UiThemeSpec) -> void:
	apply_colours(spec.accent, spec.text, Color(spec.panel_bg.darkened(0.35), 1.0))
	for l in _labels:
		l.font = spec.heading_font


func apply_colours(guide: Color, text: Color, back: Color) -> void:
	_guide_mat.albedo_color = Color(guide, 0.95)
	_arrow_mat.albedo_color = Color(text, 0.9)
	_env.background_color = back
	for l in _labels:
		l.modulate = text
	_labels[0].modulate = guide
	_labels[1].modulate = guide


# --- Opening and saving -----------------------------------------------------

## Opens the dialog for a piece. facing: the way the piece should face in the
## slot frame, shown by the arrow, with its label (for example "Front").
## axis_along_limb: true for limb slots, so the line ends are named for the
## limb rather than up and down.
## A bigger preview in a bigger window: the settings column stays 320 px and
## the view takes what is left, from 540 x 480 up to 900 x 760.
func _fit_view() -> void:
	var room := size - Vector2(320.0 + 120.0, 220.0)
	_view.custom_minimum_size = Vector2(
			clampf(room.x, minf(540.0, maxf(room.x, 300.0)), 900.0),
			clampf(room.y, minf(480.0, maxf(room.y, 260.0)), 760.0))


func open(p: ArmourPiece, facing: Vector3, facing_label: String, axis_along_limb: bool) -> void:
	piece = p
	_title.text = "Realign: %s" % p.display_name()
	_model.mesh = p.mesh
	_extent = maxf(p.size_m.length(), 0.02)
	_layout_guides(facing, facing_label, axis_along_limb)
	var plate := p.fit_type == ArmourSlots.FitType.PLATE
	_hint.text = ("Turn the part until the line runs through its middle the way the %s runs "
			+ "through it, with the %s end at the top. Then turn it around the line until the "
			+ "arrow points out of %s.") % [
			"limb" if axis_along_limb else "body",
			"body" if axis_along_limb else "upper",
			"the outside of the plate" if plate else "the front of the part"]
	_status.text = ""
	_zoom = 1.0
	set_view(0.35, 0.2)
	set_orientation(p.orientation)
	visible = true


func close_dialog() -> void:
	visible = false
	piece = null
	_model.mesh = null


func is_open() -> bool:
	return visible


func save_and_close() -> void:
	if piece == null or not is_instance_valid(piece):
		close_dialog()
		return
	var p := piece
	var b := orientation
	var refit := _refit.button_pressed
	close_dialog()
	saved.emit(p, b, refit)


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_dialog()
		get_viewport().set_input_as_handled()


# --- Orientation ------------------------------------------------------------

func set_orientation(b: Basis) -> void:
	orientation = b.orthonormalized()
	_model.basis = orientation
	_sync_spins()


func _sync_spins() -> void:
	_updating = true
	var e := orientation.get_euler() * (180.0 / PI)
	for i in 3:
		_spins[i].value = snappedf(e[i], 0.1)
	_updating = false


func _on_spin_changed(_v: float) -> void:
	if _updating:
		return
	var e := Vector3(_spins[0].value, _spins[1].value, _spins[2].value) * (PI / 180.0)
	orientation = Basis.from_euler(e)
	_model.basis = orientation


## Turns the part so its longest direction (by principal components of its
## surface) runs along the line, keeping the turn around the line as close
## as it can to the current one.
func guess_from_shape() -> void:
	if piece == null:
		return
	var axis := principal_axis(piece.samples)
	if axis == Vector3.ZERO:
		_status.text = "This part has no clear long direction."
		return
	var w := orientation * axis
	if w.y < 0.0:
		w = -w
	var turn := Basis(Quaternion(w.normalized(), Vector3.UP))
	set_orientation(turn * orientation)
	_status.text = "Turned so the longest direction runs along the line. Check the arrow."


## The direction the points spread out along most, or zero if they do not.
static func principal_axis(points: PackedVector3Array) -> Vector3:
	if points.size() < 3:
		return Vector3.ZERO
	var mean := Vector3.ZERO
	for p in points:
		mean += p
	mean /= points.size()
	var cov := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]  # rows
	for p in points:
		var d := p - mean
		cov[0] += d * d.x
		cov[1] += d * d.y
		cov[2] += d * d.z
	var v := Vector3(1, 1, 1).normalized()
	for _i in 60:
		var n := Vector3(cov[0].dot(v), cov[1].dot(v), cov[2].dot(v))
		if n.length() < 1e-12:
			return Vector3.ZERO
		v = n.normalized()
	return v


# --- View -------------------------------------------------------------------

func _layout_guides(facing: Vector3, facing_label: String, along_limb: bool) -> void:
	# The view is 2 x extent tall: the line runs past its top and bottom, the
	# arrow and labels stay inside it.
	var half := _extent * 0.8
	var line: CylinderMesh = _guide.mesh
	line.height = _extent * 4.0
	line.top_radius = _extent * 0.004
	line.bottom_radius = line.top_radius
	_guide.position = Vector3.ZERO

	var dir := facing.normalized() if facing.length() > 0.01 else Vector3.BACK
	var length := _extent * 0.35
	var shaft: MeshInstance3D = _arrow.get_node("Shaft")
	var tip: MeshInstance3D = _arrow.get_node("Tip")
	var sm: CylinderMesh = shaft.mesh
	sm.height = length * 0.7
	sm.top_radius = _extent * 0.01
	sm.bottom_radius = sm.top_radius
	shaft.position = Vector3(0, length * 0.35, 0)
	var tm: CylinderMesh = tip.mesh
	tm.height = length * 0.3
	tm.bottom_radius = _extent * 0.035
	tip.position = Vector3(0, length * 0.85, 0)
	# The arrow is built along +Y; turn it to the facing direction and stand
	# it at the foot of the line.
	_arrow.basis = Basis(Quaternion(Vector3.UP, dir)) if dir.dot(Vector3.UP) > -0.999 \
			else Basis(Vector3.RIGHT, PI)
	_arrow.position = Vector3(0, -_extent * 0.65, 0)

	for l in _labels:
		l.pixel_size = _extent * 0.0022  # about 7% of the part's size
	_labels[0].text = "Body end" if along_limb else "Up"
	_labels[0].position = Vector3(0, half * 1.1, 0)
	_labels[1].text = "Far end" if along_limb else "Down"
	_labels[1].position = Vector3(0, -_extent * 0.9, 0)
	_labels[2].text = facing_label
	_labels[2].position = _arrow.position + dir * length * 1.1 + Vector3(0, _extent * 0.08, 0)


## yaw: around the line, 0 looks at the front. pitch: above (+) or below.
func set_view(yaw: float, pitch: float) -> void:
	_yaw = yaw
	_pitch = clampf(pitch, -PI / 2.0 + 0.001, PI / 2.0 - 0.001)
	_update_camera()


func _update_camera() -> void:
	var b := Basis.from_euler(Vector3(-_pitch, _yaw, 0.0))
	_camera.basis = b
	_camera.position = b.z * _extent * 3.0
	_camera.size = _extent * 2.0 / _zoom
	_camera.near = 0.001
	_camera.far = _extent * 10.0


func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom = clampf(_zoom * 1.1, 0.3, 6.0)
			_update_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom = clampf(_zoom / 1.1, 0.3, 6.0)
			_update_camera()
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_drag = mb.button_index if mb.pressed else MOUSE_BUTTON_NONE
		_view.accept_event()
	elif event is InputEventMouseMotion and _drag != MOUSE_BUTTON_NONE:
		var rel: Vector2 = (event as InputEventMouseMotion).relative
		if _drag == MOUSE_BUTTON_LEFT:
			drag_rotate(rel)
		else:
			_yaw -= rel.x * DRAG_SPEED
			set_view(_yaw, _pitch + rel.y * DRAG_SPEED)
		_view.accept_event()


## Turns the part as if grabbed: sideways drags turn it around the screen's
## up, vertical drags around the screen's right.
func drag_rotate(rel: Vector2) -> void:
	var up := _camera.basis.y.normalized()
	var right := _camera.basis.x.normalized()
	var turn := Basis(up, rel.x * DRAG_SPEED) * Basis(right, rel.y * DRAG_SPEED)
	set_orientation(turn * orientation)
