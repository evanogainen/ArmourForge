class_name ArmourMeshImporter
extends RefCounted
## Runtime loaders for armour files: STL (binary and ASCII), OBJ and 3MF.
##
## Godot has no runtime loader for these formats, so they are parsed here.
## Every loader returns a flat triangle list (three vertices per triangle) in
## the file's own units and axes. `to_godot()` then converts that to metres
## and Godot's Y-up axes.

enum Units { AUTO, MILLIMETRES, CENTIMETRES, METRES, INCHES }
enum UpAxis { Z_UP, Y_UP }

const UNIT_LABELS := ["Auto", "mm", "cm", "m", "inches"]
const UNIT_TO_METRES := [0.0, 0.001, 0.01, 1.0, 0.0254]
const EXTENSIONS := ["stl", "obj", "3mf"]

## 3MF "unit" attribute -> Units.
const _3MF_UNITS := {
	"micron": -1, "millimeter": Units.MILLIMETRES, "centimeter": Units.CENTIMETRES,
	"meter": Units.METRES, "inch": Units.INCHES, "foot": -2,
}


## Loads a file. Returns {ok, error, triangles: PackedVector3Array,
## units: Units (what the file says, or AUTO), up: UpAxis (usual for format)}.
static func load_file(path: String) -> Dictionary:
	var ext := path.get_extension().to_lower()
	var result: Dictionary
	match ext:
		"stl":
			result = load_stl(path)
			result.up = UpAxis.Z_UP
		"obj":
			result = load_obj(path)
			result.up = UpAxis.Y_UP
		"3mf":
			result = load_3mf(path)
			result.up = UpAxis.Z_UP
		_:
			return _fail("Unsupported file type .%s (use STL, OBJ or 3MF)" % ext)
	if result.ok and result.triangles.size() < 3:
		return _fail("No triangles found in %s" % path.get_file())
	return result


static func _fail(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "triangles": PackedVector3Array(),
			"units": Units.AUTO, "up": UpAxis.Z_UP}


static func _ok(tris: PackedVector3Array, units := Units.AUTO) -> Dictionary:
	return {"ok": true, "error": "", "triangles": tris, "units": units, "up": UpAxis.Z_UP}


# --- STL --------------------------------------------------------------------

static func load_stl(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return _fail("Could not read %s" % path.get_file())
	# Binary STL: 80-byte header, uint32 count, 50 bytes per triangle. Some
	# binary files start with "solid" too, so check the size first.
	if bytes.size() >= 84:
		var count := bytes.decode_u32(80)
		if 84 + count * 50 == bytes.size():
			return _ok(_parse_binary_stl(bytes, count))
	return _parse_ascii_stl(bytes.get_string_from_utf8())


static func _parse_binary_stl(bytes: PackedByteArray, count: int) -> PackedVector3Array:
	var tris := PackedVector3Array()
	tris.resize(count * 3)
	var off := 84
	for i in count:
		var p := off + 12  # skip the facet normal
		for k in 3:
			tris[i * 3 + k] = Vector3(bytes.decode_float(p), bytes.decode_float(p + 4),
					bytes.decode_float(p + 8))
			p += 12
		off += 50
	return tris


static func _parse_ascii_stl(text: String) -> Dictionary:
	if not text.strip_edges().begins_with("solid"):
		return _fail("Not a valid STL file")
	var tris := PackedVector3Array()
	for line in text.split("\n", false):
		var s := line.strip_edges()
		if s.begins_with("vertex"):
			var parts := s.substr(6).split_floats(" ", false)
			if parts.size() >= 3:
				tris.append(Vector3(parts[0], parts[1], parts[2]))
	tris.resize(tris.size() - tris.size() % 3)
	return _ok(tris)


# --- OBJ --------------------------------------------------------------------

static func load_obj(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _fail("Could not read %s" % path.get_file())
	var verts := PackedVector3Array()
	var tris := PackedVector3Array()
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line.begins_with("v "):
			var p := line.substr(2).split_floats(" ", false)
			if p.size() >= 3:
				verts.append(Vector3(p[0], p[1], p[2]))
		elif line.begins_with("f "):
			var idx := PackedInt32Array()
			for token in line.substr(2).split(" ", false):
				var n := int(token.get_slice("/", 0))
				# OBJ indices are 1-based; negative ones count from the end.
				idx.append(n - 1 if n > 0 else verts.size() + n)
			for k in range(1, idx.size() - 1):  # fan-triangulate polygons
				if idx[0] < verts.size() and idx[k] < verts.size() and idx[k + 1] < verts.size():
					tris.append(verts[idx[0]])
					tris.append(verts[idx[k]])
					tris.append(verts[idx[k + 1]])
	return _ok(tris)


# --- 3MF --------------------------------------------------------------------

static func load_3mf(path: String) -> Dictionary:
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return _fail("Could not open %s as a 3MF (zip) file" % path.get_file())
	var model_path := ""
	var files := zip.get_files()
	if "_rels/.rels" in files:
		var rels := zip.read_file("_rels/.rels").get_string_from_utf8()
		var m := RegEx.create_from_string("Target=\"/?([^\"]+\\.model)\"").search(rels)
		if m:
			model_path = m.get_string(1)
	if model_path == "" or not model_path in files:
		for f in files:
			if f.to_lower().ends_with(".model"):
				model_path = f
				break
	if model_path == "":
		zip.close()
		return _fail("No 3D model found inside %s" % path.get_file())
	var xml := zip.read_file(model_path)
	zip.close()
	return _parse_3mf_model(xml)


static func _parse_3mf_model(xml: PackedByteArray) -> Dictionary:
	var parser := XMLParser.new()
	if parser.open_buffer(xml) != OK:
		return _fail("Could not read the 3MF model XML")
	var units := Units.MILLIMETRES
	var unit_scale := 1.0
	# object id -> {verts, tris (index triples), components [[id, Transform3D]]}
	var objects := {}
	var build := []  # [[object id, Transform3D]]
	var current: Dictionary = {}
	while parser.read() == OK:
		if parser.get_node_type() != XMLParser.NODE_ELEMENT:
			continue
		var tag := parser.get_node_name()
		if ":" in tag:  # namespaced elements (e.g. p:) are not part of core 3MF
			tag = tag.get_slice(":", 1)
		match tag:
			"model":
				var u := parser.get_named_attribute_value_safe("unit")
				var mapped: int = _3MF_UNITS.get(u, Units.MILLIMETRES)
				if mapped == -1:
					unit_scale = 0.001
				elif mapped == -2:
					units = Units.INCHES
					unit_scale = 12.0
				else:
					units = mapped
			"object":
				current = {"verts": PackedVector3Array(), "tris": PackedInt32Array(),
						"components": []}
				objects[parser.get_named_attribute_value_safe("id")] = current
			"vertex":
				current.verts.append(Vector3(
						parser.get_named_attribute_value_safe("x").to_float(),
						parser.get_named_attribute_value_safe("y").to_float(),
						parser.get_named_attribute_value_safe("z").to_float()) * unit_scale)
			"triangle":
				current.tris.append(parser.get_named_attribute_value_safe("v1").to_int())
				current.tris.append(parser.get_named_attribute_value_safe("v2").to_int())
				current.tris.append(parser.get_named_attribute_value_safe("v3").to_int())
			"component":
				current.components.append([parser.get_named_attribute_value_safe("objectid"),
						_3mf_transform(parser.get_named_attribute_value_safe("transform"))])
			"item":
				build.append([parser.get_named_attribute_value_safe("objectid"),
						_3mf_transform(parser.get_named_attribute_value_safe("transform"))])
	if build.is_empty():  # no build section: take every object once
		for id in objects:
			build.append([id, Transform3D.IDENTITY])
	var tris := PackedVector3Array()
	for item in build:
		_append_3mf_object(objects, item[0], item[1], tris, 0)
	return _ok(tris, units)


static func _append_3mf_object(objects: Dictionary, id: String, xf: Transform3D,
		out: PackedVector3Array, depth: int) -> void:
	if not objects.has(id) or depth > 16:
		return
	var obj: Dictionary = objects[id]
	var verts: PackedVector3Array = obj.verts
	var idx: PackedInt32Array = obj.tris
	for i in idx.size():
		if idx[i] < verts.size():
			out.append(xf * verts[idx[i]])
	for comp in obj.components:
		_append_3mf_object(objects, comp[0], xf * comp[1], out, depth + 1)


## 3MF transforms are 12 numbers, row-major with row vectors:
## [x y z 1] * M, so the first three triples are the basis columns.
static func _3mf_transform(s: String) -> Transform3D:
	var m := s.split_floats(" ", false)
	if m.size() != 12:
		return Transform3D.IDENTITY
	return Transform3D(Vector3(m[0], m[1], m[2]), Vector3(m[3], m[4], m[5]),
			Vector3(m[6], m[7], m[8]), Vector3(m[9], m[10], m[11]))


# --- Conversion -------------------------------------------------------------

## Guesses units from size: armour pieces are tens to hundreds of mm, so
## anything under 3 units across was almost certainly modelled in metres.
static func guess_units(tris: PackedVector3Array) -> Units:
	var aabb := AABB(tris[0], Vector3.ZERO)
	for v in tris:
		aabb = aabb.expand(v)
	var size := aabb.get_longest_axis_size()
	if size < 3.0:
		return Units.METRES
	return Units.MILLIMETRES


## Converts file triangles to metres in Godot axes (Y up, front facing +Z).
## Z-up files are assumed to face -Y, as Blender and most CAD tools do.
static func to_godot(tris: PackedVector3Array, units: Units, up: UpAxis) -> PackedVector3Array:
	if units == Units.AUTO:
		units = guess_units(tris)
	var k: float = UNIT_TO_METRES[units]
	var out := PackedVector3Array()
	out.resize(tris.size())
	for i in tris.size():
		var v := tris[i]
		out[i] = (Vector3(v.x, v.z, -v.y) if up == UpAxis.Z_UP else v) * k
	return out


## Maps a scale vector in Godot axes back to the file's own X/Y/Z axes.
static func scale_in_file_axes(s: Vector3, up: UpAxis) -> Vector3:
	return Vector3(s.x, s.z, s.y) if up == UpAxis.Z_UP else s


# --- Export -----------------------------------------------------------------

## Writes a binary STL. Triangles are in the units you want in the file.
static func save_binary_stl(path: String, tris: PackedVector3Array) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	var header := "ArmourForge scaled export".to_utf8_buffer()
	header.resize(80)
	f.store_buffer(header)
	var count := tris.size() / 3
	f.store_32(count)
	for i in count:
		var a := tris[i * 3]
		var b := tris[i * 3 + 1]
		var c := tris[i * 3 + 2]
		var n := (b - a).cross(c - a).normalized()
		for v in [n, a, b, c]:
			f.store_float(v.x)
			f.store_float(v.y)
			f.store_float(v.z)
		f.store_16(0)
	f.close()
	return OK
