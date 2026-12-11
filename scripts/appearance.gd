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

## Hair styles, from MakeHuman's CC0 hair. "file" is the stem of the glTF
## files tools/blender/export_bodies.py writes, fitted to each body:
## res://assets/hair/<file>_female.gltf and <file>_male.gltf. "placeholder"
## is the shape the stand-in body uses when the real bodies are missing.
const HAIR_STYLES := {
	"None": {"file": "", "placeholder": "none"},
	"Short": {"file": "short", "placeholder": "short"},
	"Short tousled": {"file": "short_tousled", "placeholder": "short"},
	"Short layered": {"file": "short_layered", "placeholder": "short"},
	"Short swept": {"file": "short_swept", "placeholder": "short"},
	"Bob": {"file": "bob", "placeholder": "bob"},
	"Straight bob": {"file": "straight_bob", "placeholder": "bob"},
	"Long": {"file": "long", "placeholder": "long"},
	"Ponytail": {"file": "ponytail", "placeholder": "ponytail"},
	"Braid": {"file": "braid", "placeholder": "long"},
	"Afro": {"file": "afro", "placeholder": "bob"},
}
const HAIR_PATH := "res://assets/hair/%s_%s.gltf"


## The hair file for a style and sex, or "" for no hair.
static func hair_path(style: String, sex: BodyMeasurements.Sex) -> String:
	var file: String = HAIR_STYLES[style].file
	if file == "":
		return ""
	return HAIR_PATH % [file, "male" if sex == BodyMeasurements.Sex.MALE else "female"]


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


func to_dict() -> Dictionary:
	return {"skin_tone": skin_tone, "hair_style": hair_style, "hair_color": hair_color,
			"underwear_color": underwear_color, "makeup": makeup.duplicate(true)}


## Restores what to_dict() wrote. Names that are no longer offered (a hair
## style that was removed, say) keep the current choice.
func apply_dict(d: Dictionary) -> void:
	for pair in [["skin_tone", SKIN_TONES], ["hair_style", HAIR_STYLES],
			["hair_color", HAIR_COLORS], ["underwear_color", UNDERWEAR_COLORS]]:
		var v: Variant = d.get(pair[0])
		if v is String and pair[1].has(v):
			set(pair[0], v)
	var saved: Variant = d.get("makeup", {})
	for id in MAKEUP_LAYERS:
		var layer: Variant = saved.get(id) if saved is Dictionary else null
		if layer is Dictionary and layer.get("color") is Color:
			makeup[id] = {"color": layer.color, "amount": clampf(float(layer.get("amount", 0.0)), 0.0, 1.0)}
		else:
			makeup[id] = {"color": MAKEUP_LAYERS[id][1], "amount": 0.0}
	appearance_changed.emit()
