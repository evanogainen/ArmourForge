class_name Appearance
extends Resource
## Everything about the character that isn't body shape.

signal appearance_changed

const SKIN_TONES := {
	"Porcelain": Color(0.96, 0.82, 0.74),
	"Light": Color(0.91, 0.74, 0.63),
	"Medium": Color(0.80, 0.60, 0.47),
	"Olive": Color(0.70, 0.53, 0.38),
	"Brown": Color(0.53, 0.36, 0.25),
	"Deep": Color(0.33, 0.21, 0.15),
}

## Hair styles. "scene" points at a glTF exported from MPFB's CC0 hair; the
## placeholder shape is used until that file exists.
const HAIR_STYLES := {
	"None": {"scene": "", "placeholder": "none"},
	"Buzz cut": {"scene": "res://assets/hair/buzz.glb", "placeholder": "buzz"},
	"Short": {"scene": "res://assets/hair/short.glb", "placeholder": "short"},
	"Bob": {"scene": "res://assets/hair/bob.glb", "placeholder": "bob"},
	"Long": {"scene": "res://assets/hair/long.glb", "placeholder": "long"},
	"Ponytail": {"scene": "res://assets/hair/ponytail.glb", "placeholder": "ponytail"},
	"Bun": {"scene": "res://assets/hair/bun.glb", "placeholder": "bun"},
}

const HAIR_COLORS := {
	"Black": Color(0.04, 0.03, 0.03),
	"Dark brown": Color(0.15, 0.09, 0.05),
	"Brown": Color(0.30, 0.18, 0.10),
	"Auburn": Color(0.45, 0.17, 0.08),
	"Blonde": Color(0.80, 0.65, 0.40),
	"Platinum": Color(0.92, 0.88, 0.80),
	"Grey": Color(0.60, 0.60, 0.60),
}

## Makeup layers: id -> [label, default colour].
const MAKEUP_LAYERS := {
	"lips": ["Lipstick", Color(0.70, 0.20, 0.25)],
	"eyeshadow": ["Eyeshadow", Color(0.40, 0.30, 0.50)],
	"eyeliner": ["Eyeliner", Color(0.05, 0.04, 0.04)],
	"blush": ["Blush", Color(0.85, 0.45, 0.45)],
}

const UNDERWEAR_COLORS := {
	"Black": Color(0.06, 0.06, 0.07),
	"White": Color(0.92, 0.92, 0.90),
	"Grey": Color(0.45, 0.45, 0.47),
	"Navy": Color(0.10, 0.13, 0.25),
	"Nude": Color(0.80, 0.65, 0.55),
}

@export var skin_tone := "Light"
@export var hair_style := "Short"
@export var hair_color := "Brown"
@export var underwear_color := "Black"
## layer id -> {"color": Color, "amount": float}
@export var makeup: Dictionary = {}


func _init() -> void:
	for id in MAKEUP_LAYERS:
		makeup[id] = {"color": MAKEUP_LAYERS[id][1], "amount": 0.0}


func set_value(property: String, value) -> void:
	set(property, value)
	appearance_changed.emit()


func set_makeup(id: String, color: Color, amount: float) -> void:
	makeup[id] = {"color": color, "amount": clampf(amount, 0.0, 1.0)}
	appearance_changed.emit()
