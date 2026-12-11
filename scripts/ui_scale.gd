class_name UiScale
extends Node
## Sizes the window and scales the interface to the screen and the window.
##
## The whole UI is laid out in "UI pixels" (the 360 px side panels, the 48 px
## top bar, font sizes) and drawn at `content_scale_factor` real pixels per UI
## pixel, while the 3D view always renders at the window's full resolution.
## The factor is:
##   auto scale for the screen (high-DPI and 4K screens get bigger UI)
##   x the person's own choice (UI size in the top bar, Ctrl +, Ctrl -, Ctrl 0)
##   capped so the panels and the character view still fit in a small window.
## The choice and the window size are kept in user://settings.cfg.

signal scale_changed(effective: float)

## Choices for the UI size picker, relative to the automatic size.
const STEPS: Array[float] = [0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75]
## The smallest layout, in UI pixels, that still shows both side panels
## (360 px each), a usable character view between them and the top bar.
const MIN_LAYOUT := Vector2(1120.0, 640.0)
## Never scale below this, even in a tiny window: text stays readable and the
## panels scroll instead.
const MIN_FACTOR := 0.7
## Window size on first launch, in UI pixels (times the auto scale).
const DEFAULT_WINDOW := Vector2(1600.0, 900.0)

var settings_path := "user://settings.cfg"
## Scale picked for this screen; 1.0 on a 1080p screen at 100% OS scaling.
var auto_scale := 1.0
## The person's own choice, one of STEPS.
var user_scale := 1.0
## The factor in use now (auto x user, capped to fit the window).
var effective := 1.0
## False in tests and when embedded in the editor: leaves the window's size
## and position alone and ignores saved settings.
var manage_window := true


func _ready() -> void:
	manage_window = (DisplayServer.get_name() != "headless" and not Engine.is_embedded_in_editor()
			and get_tree().current_scene != null and get_tree().current_scene == get_parent())
	if manage_window:
		auto_scale = detect_auto_scale()
		user_scale = _load_user_scale()
		_setup_window()
	get_window().size_changed.connect(apply)
	apply()


## The UI scale this screen wants: the OS display scaling where the platform
## reports it, and at least enough that text isn't tiny on 1440p and 4K
## screens.
static func detect_auto_scale() -> float:
	var screen := DisplayServer.window_get_current_screen()
	var px := DisplayServer.screen_get_size(screen)
	if px.x <= 0 or px.y <= 0:
		return 1.0
	var os_scale := DisplayServer.screen_get_scale(screen)  # macOS, Wayland
	if OS.get_name() == "Windows":
		# Windows reports the display scaling (125%, 150%, ...) as DPI / 96.
		var dpi := DisplayServer.screen_get_dpi(screen)
		if dpi >= 72 and dpi <= 480:
			os_scale = maxf(os_scale, dpi / 96.0)
	# By resolution, using the short side so portrait screens work too:
	# 1080p -> 1, 1440p -> 1.25, 4K -> 2.
	var by_res := snappedf(clampf(mini(px.x, px.y) / 1080.0, 1.0, 3.0), 0.25)
	if mini(px.x, px.y) >= 1400 and by_res < 1.25:
		by_res = 1.25
	return clampf(maxf(os_scale, by_res), 0.75, 3.0)


## Works out the factor for the current window size and applies it.
func apply() -> void:
	var win := get_window()
	var size := Vector2(win.size)
	var want := auto_scale * user_scale
	if size.x > 0 and size.y > 0:
		var fit := minf(size.x / MIN_LAYOUT.x, size.y / MIN_LAYOUT.y)
		want = minf(want, fit)
	effective = maxf(snappedf(want, 0.01), MIN_FACTOR)
	if not is_equal_approx(win.content_scale_factor, effective):
		win.content_scale_factor = effective
		scale_changed.emit(effective)


## Sets the person's UI size (one of STEPS) and remembers it.
func set_user_scale(value: float, save := true) -> void:
	user_scale = clampf(value, STEPS[0], STEPS[-1])
	apply()
	scale_changed.emit(effective)
	if save and manage_window:
		_save("ui", "scale", user_scale)


## Moves the UI size one step up (+1) or down (-1).
func step(direction: int) -> void:
	var i := _nearest_step(user_scale)
	set_user_scale(STEPS[clampi(i + direction, 0, STEPS.size() - 1)])


static func _nearest_step(value: float) -> int:
	var best := 0
	for i in STEPS.size():
		if absf(STEPS[i] - value) < absf(STEPS[best] - value):
			best = i
	return best


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or not k.is_command_or_control_pressed():
		return
	match k.keycode:
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			step(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			step(-1)
		KEY_0, KEY_KP_0:
			set_user_scale(1.0)
		_:
			return
	get_viewport().set_input_as_handled()


# --- Window -----------------------------------------------------------------

## First launch: a window sized for the screen, centred. Later launches: the
## size and maximised state from last time. Either way never bigger than the
## screen's usable area.
func _setup_window() -> void:
	var win := get_window()
	var screen := win.current_screen
	var usable := DisplayServer.screen_get_usable_rect(screen)
	if usable.size.x <= 0 or usable.size.y <= 0:
		return
	var room := Vector2(usable.size) * 0.92
	var min_size := (MIN_LAYOUT * 0.8 * auto_scale).min(Vector2(usable.size))
	win.min_size = Vector2i(min_size)
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	var size: Vector2 = cfg.get_value("window", "size", DEFAULT_WINDOW * auto_scale)
	if size.x > room.x or size.y > room.y:
		size *= minf(room.x / size.x, room.y / size.y)
	size = size.max(min_size)
	win.size = Vector2i(size)
	win.position = usable.position + (usable.size - win.size) / 2
	if cfg.get_value("window", "maximized", false):
		win.mode = Window.MODE_MAXIMIZED


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and manage_window:
		var win := get_window()
		var cfg := ConfigFile.new()
		cfg.load(settings_path)
		cfg.set_value("window", "maximized", win.mode == Window.MODE_MAXIMIZED)
		if win.mode == Window.MODE_WINDOWED:
			cfg.set_value("window", "size", Vector2(win.size))
		cfg.save(settings_path)


func _load_user_scale() -> float:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		return 1.0
	return STEPS[_nearest_step(float(cfg.get_value("ui", "scale", 1.0)))]


func _save(section: String, key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value(section, key, value)
	cfg.save(settings_path)
