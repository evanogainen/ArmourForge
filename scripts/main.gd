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
	_setup_themes()
	_setup_ui_scale()


## Window size and UI scaling for the screen (scripts/ui_scale.gd), with the
## UI size picker in the top bar.
func _setup_ui_scale() -> void:
	var scaler := UiScale.new()
	scaler.name = "UiScale"
	add_child(scaler)
	$UI/TopBar.add_scale_picker(scaler)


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
	# Click-to-select and move/scale handles in the 3D view. Added last so it
	# sees mouse clicks before the orbit camera does.
	var gizmo := ArmourGizmo.new()
	gizmo.name = "ArmourGizmo"
	add_child(gizmo)
	gizmo.setup(armour, camera)
	gizmo.piece_clicked.connect(armour_ui.select)
	armour_ui.selection_changed.connect(gizmo.select)
	# With panels on both sides the character stays in the middle.
	camera.view_shift = 0.0


## Switchable UI themes (scripts/ui_theme/): a top bar with the project and
## armour buttons and the theme switch, the side panels moved below it, and
## HUD brackets for themes that use them.
func _setup_themes() -> void:
	var themes := ThemeManager.new()
	themes.name = "ThemeManager"
	add_child(themes)
	var frame: Control = preload("res://scripts/ui_theme/viewport_frame.gd").new()
	frame.name = "ViewportFrame"
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	$UI.add_child(frame)
	$UI.move_child(frame, 0)
	frame.setup(themes)
	var bar_script := preload("res://scripts/ui_theme/top_bar.gd")
	var bar: PanelContainer = bar_script.new()
	bar.name = "TopBar"
	$UI.add_child(bar)
	bar.setup(themes)
	var projects := ProjectMenu.new()
	projects.name = "ProjectMenu"
	add_child(projects)
	projects.setup(character, character.get_node("Armour"), $UI/ArmourUI, bar)
	bar.add_action("Save Project", projects.ask_save)
	bar.add_action("Load Project", projects.ask_open)
	bar.add_action("Add Armour", $UI/ArmourUI.open_add_dialog)
	bar.add_action("Scale Report", $UI/ArmourUI.open_report_dialog)
	themes.theme_changed.connect($UI/ArmourUI.apply_theme_spec)
	themes.setup(self)
	for panel in [ui, $UI/ArmourUI, frame]:
		panel.offset_top = bar_script.HEIGHT
