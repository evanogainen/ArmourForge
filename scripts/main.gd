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
