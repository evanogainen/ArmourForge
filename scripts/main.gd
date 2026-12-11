extends Node3D

@onready var character: Character = $Character
@onready var ui = $UI/CreatorUI
@onready var camera = $Camera3D


func _ready() -> void:
	var m := BodyMeasurements.new()
	var a := Appearance.new()
	character.setup(m, a)
	ui.setup(m, a)
	ui.focus_requested.connect(camera.focus)
	_setup_armour()


## Armour import and fitting: a layer on the character and a panel on the
## right (see scripts/armour/).
func _setup_armour() -> void:
	var armour := ArmourLayer.new()
	armour.name = "Armour"
	character.add_child(armour)
	armour.setup(character)
	var armour_ui: Control = preload("res://scripts/armour/armour_ui.gd").new()
	armour_ui.name = "ArmourUI"
	armour_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	armour_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$UI.add_child(armour_ui)
	armour_ui.setup(armour)
	armour_ui.focus_requested.connect(camera.focus)
	# With panels on both sides the character stays in the middle.
	camera.view_shift = 0.0
