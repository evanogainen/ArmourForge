extends Camera3D
## Drag with the left mouse button to orbit, scroll to zoom, right-drag to
## move the focus point up and down.

@export var target := Vector3(0, 1.0, 0)
@export var distance := 3.2
@export var min_distance := 0.6
@export var max_distance := 6.0
## Shifts the view sideways (times the distance) to clear side panels.
@export var view_shift := 0.12:
	set(v):
		view_shift = v
		if is_inside_tree():
			_update()

var _yaw := 0.0
var _pitch := -0.08
# Limits as set in the scene; focus() widens them for very large armour.
var _base_max_distance := 6.0
var _base_far := 4000.0
var _max_target_y := 2.1


func _ready() -> void:
	_base_max_distance = max_distance
	_base_far = far
	_update()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_yaw -= event.relative.x * 0.008
			_pitch = clampf(_pitch - event.relative.y * 0.006, -1.2, 1.2)
			_update()
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			target.y = clampf(target.y + event.relative.y * 0.004 * maxf(1.0, distance / 3.2),
					0.1, _max_target_y)
			_update()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(min_distance, distance * 0.9)
			_update()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(max_distance, distance * 1.1)
			_update()


## Looks at height `y` from `dist` away. Zoom-out, pan and the far clip
## plane grow to fit a scaled-up piece, and go back to normal for body parts.
func focus(y: float, dist: float) -> void:
	target.y = y
	distance = maxf(dist, min_distance)
	max_distance = maxf(_base_max_distance, distance * 2.0)
	_max_target_y = maxf(2.1, y + distance)
	far = maxf(_base_far, max_distance * 4.0)
	_update()


func _update() -> void:
	var offset := Vector3(0, 0, distance).rotated(Vector3.RIGHT, _pitch).rotated(Vector3.UP, _yaw)
	position = target + offset
	look_at(target)
	# Shift the view so the character sits to the right of the side panel.
	h_offset = -distance * view_shift
