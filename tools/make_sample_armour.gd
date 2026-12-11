extends SceneTree
## Writes simple test armour pieces in each supported format:
##   godot --headless -s res://tools/make_sample_armour.gd -- <output folder>
## Default folder: samples/armour. The shapes are deliberately not sized for
## the character, so auto-fit has something to do. Files are in mm, Z up,
## front facing -Y, like most 3D printing models.

const THICK := 2.5  # mm


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://samples/armour")
	write_all(dir)
	print("Wrote sample armour to ", dir)
	quit()


static func write_all(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	ArmourMeshImporter.save_binary_stl(dir.path_join("vambrace.stl"), vambrace())
	write_ascii_stl(dir.path_join("greave_ascii.stl"), greave())
	write_obj(dir.path_join("helmet.obj"), helmet(), true)
	write_3mf(dir.path_join("chest_plate.3mf"), chest_plate())
	ArmourMeshImporter.save_binary_stl(dir.path_join("pauldron.stl"), pauldron())


## Tube 60 mm inner radius, 220 mm long (too wide for a forearm).
static func vambrace() -> PackedVector3Array:
	return shell(func(u: float, v: float) -> Array:
		var a := u * TAU
		var n := Vector3(cos(a), sin(a), 0)
		return [n * 62.0 + Vector3(0, 0, v * 220.0), n], 48, 12)


## Slightly tapered tube for the lower leg.
static func greave() -> PackedVector3Array:
	return shell(func(u: float, v: float) -> Array:
		var a := u * TAU
		var n := Vector3(cos(a), sin(a) * 0.9, 0).normalized()
		var r := lerpf(45.0, 70.0, v)
		return [n * r + Vector3(0, 0, v * 300.0), n], 40, 10)


## Dome, 150 mm radius, down to 35 degrees below its centre.
static func helmet() -> PackedVector3Array:
	return shell(func(u: float, v: float) -> Array:
		var a := u * TAU
		var e := deg_to_rad(lerpf(-35.0, 89.0, v))
		var n := Vector3(cos(e) * cos(a), cos(e) * sin(a), sin(e))
		return [n * 150.0, n], 40, 16)


## Curved front plate: 120 degrees of a 190 mm radius cylinder, 260 mm tall.
static func chest_plate() -> PackedVector3Array:
	return shell(func(u: float, v: float) -> Array:
		var a := deg_to_rad(lerpf(-150.0, -30.0, u))
		var n := Vector3(cos(a), sin(a), 0)
		return [n * 190.0 + Vector3(0, 0, v * 260.0), n], 24, 12)


## Shoulder cap: part of a sphere, opening downwards and inwards.
static func pauldron() -> PackedVector3Array:
	return shell(func(u: float, v: float) -> Array:
		var a := deg_to_rad(lerpf(-80.0, 80.0, u))
		var e := deg_to_rad(lerpf(-10.0, 80.0, v))
		var n := Vector3(cos(e) * cos(a), cos(e) * sin(a), sin(e))
		return [n * 90.0, n], 24, 12)


## Builds a closed solid of thickness THICK around a mid-surface given by
## f(u, v) -> [point, outward normal], u and v in 0..1. Triangles wind
## anticlockwise seen from outside, as STL expects.
static func shell(f: Callable, nu: int, nv: int) -> PackedVector3Array:
	var inner := []
	var outer := []
	for j in nv + 1:
		var ri := []
		var ro := []
		for i in nu + 1:
			var pn: Array = f.call(float(i) / nu, float(j) / nv)
			ri.append(pn[0] - pn[1] * THICK * 0.5)
			ro.append(pn[0] + pn[1] * THICK * 0.5)
		inner.append(ri)
		outer.append(ro)
	var tris := PackedVector3Array()
	for j in nv:
		for i in nu:
			_quad(tris, outer[j][i], outer[j][i + 1], outer[j + 1][i + 1], outer[j + 1][i])
			_quad(tris, inner[j][i], inner[j + 1][i], inner[j + 1][i + 1], inner[j][i + 1])
	for i in nu:  # bottom and top rims
		_quad(tris, inner[0][i], inner[0][i + 1], outer[0][i + 1], outer[0][i])
		_quad(tris, inner[nv][i], outer[nv][i], outer[nv][i + 1], inner[nv][i + 1])
	for j in nv:  # side rims
		_quad(tris, inner[j][0], outer[j][0], outer[j + 1][0], inner[j + 1][0])
		_quad(tris, inner[j][nu], inner[j + 1][nu], outer[j + 1][nu], outer[j][nu])
	return tris


static func _quad(t: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	t.append_array([a, b, c, a, c, d])


static func write_ascii_stl(path: String, tris: PackedVector3Array) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_line("solid sample")
	for i in range(0, tris.size(), 3):
		var n := (tris[i + 1] - tris[i]).cross(tris[i + 2] - tris[i]).normalized()
		f.store_line("  facet normal %f %f %f" % [n.x, n.y, n.z])
		f.store_line("    outer loop")
		for k in 3:
			f.store_line("      vertex %f %f %f" % [tris[i + k].x, tris[i + k].y, tris[i + k].z])
		f.store_line("    endloop")
		f.store_line("  endfacet")
	f.store_line("endsolid sample")


## OBJ files are usually Y up; with y_up the Z-up shape is turned to match.
static func write_obj(path: String, tris: PackedVector3Array, y_up: bool) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_line("# ArmourForge sample")
	for v in tris:
		var p := Vector3(v.x, v.z, -v.y) if y_up else v
		f.store_line("v %f %f %f" % [p.x, p.y, p.z])
	for i in range(0, tris.size(), 3):
		f.store_line("f %d %d %d" % [i + 1, i + 2, i + 3])


static func write_3mf(path: String, tris: PackedVector3Array) -> void:
	var xml := PackedStringArray()
	xml.append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>")
	xml.append("<model unit=\"millimeter\" xmlns=\"http://schemas.microsoft.com/3dmanufacturing/core/2015/02\">")
	xml.append("<resources><object id=\"1\" type=\"model\"><mesh><vertices>")
	for v in tris:
		xml.append("<vertex x=\"%f\" y=\"%f\" z=\"%f\"/>" % [v.x, v.y, v.z])
	xml.append("</vertices><triangles>")
	for i in range(0, tris.size(), 3):
		xml.append("<triangle v1=\"%d\" v2=\"%d\" v3=\"%d\"/>" % [i, i + 1, i + 2])
	xml.append("</triangles></mesh></object></resources>")
	xml.append("<build><item objectid=\"1\" transform=\"1 0 0 0 1 0 0 0 1 0 0 50\"/></build></model>")
	var zip := ZIPPacker.new()
	zip.open(path)
	zip.start_file("[Content_Types].xml")
	zip.write_file(("<?xml version=\"1.0\" encoding=\"UTF-8\"?><Types xmlns=\"http://schemas."
			+ "openxmlformats.org/package/2006/content-types\"><Default Extension=\"model\" "
			+ "ContentType=\"application/vnd.ms-package.3dmanufacturing-3dmodel+xml\"/></Types>").to_utf8_buffer())
	zip.close_file()
	zip.start_file("_rels/.rels")
	zip.write_file(("<?xml version=\"1.0\" encoding=\"UTF-8\"?><Relationships xmlns=\"http://"
			+ "schemas.openxmlformats.org/package/2006/relationships\"><Relationship "
			+ "Target=\"/3D/3dmodel.model\" Id=\"rel0\" Type=\"http://schemas.microsoft.com/"
			+ "3dmanufacturing/2013/01/3dmodel\"/></Relationships>").to_utf8_buffer())
	zip.close_file()
	zip.start_file("3D/3dmodel.model")
	zip.write_file("\n".join(xml).to_utf8_buffer())
	zip.close_file()
	zip.close()
