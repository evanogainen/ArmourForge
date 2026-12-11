extends Control
## HUD corner brackets around the character view, for themes that want them
## (UiThemeSpec.hud_brackets). Sits behind the side panels.

## Width of the side panels, so the brackets frame the space between them.
var side_inset := 360.0
var _spec: UiThemeSpec


func setup(themes: ThemeManager) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	themes.theme_changed.connect(func(s: UiThemeSpec) -> void:
		_spec = s
		queue_redraw())
	_spec = themes.current
	resized.connect(queue_redraw)


func _draw() -> void:
	if _spec == null or not _spec.hud_brackets:
		return
	var r := Rect2(Vector2(side_inset + 60.0, 50.0),
			size - Vector2(2.0 * side_inset + 120.0, 100.0))
	if r.size.x < 100.0 or r.size.y < 100.0:
		return
	var c := Color(_spec.accent, 0.55)
	var arm := minf(40.0, r.size.x * 0.1)
	for corner in [[r.position, Vector2(1, 1)], [Vector2(r.end.x, r.position.y), Vector2(-1, 1)],
			[r.end, Vector2(-1, -1)], [Vector2(r.position.x, r.end.y), Vector2(1, -1)]]:
		var p: Vector2 = corner[0]
		var d: Vector2 = corner[1]
		draw_polyline([p + Vector2(arm * d.x, 0), p, p + Vector2(0, arm * d.y)], c, 2.0, true)
	# Small ticks at the middle of each side.
	var mid := r.get_center()
	var t := Color(_spec.accent, 0.3)
	draw_line(Vector2(r.position.x, mid.y), Vector2(r.position.x + 14, mid.y), t, 1.5, true)
	draw_line(Vector2(r.end.x, mid.y), Vector2(r.end.x - 14, mid.y), t, 1.5, true)
