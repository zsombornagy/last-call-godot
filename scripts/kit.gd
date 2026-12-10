@tool
class_name Kit
extends RefCounted
## Loads the Poly Haven models, converts their materials to the wet-surface shaders,
## and slices the modular facade kits into reusable 3 m cells.

const ROOT := "res://assets/polyhaven/%s/%s.gltf"
const WET := preload("res://shaders/wet_surface.gdshader")
const WET_CUTOUT := preload("res://shaders/wet_surface_cutout.gdshader")
const WINDOW := preload("res://shaders/window_interior.gdshader")

## Per-material art direction. Keys are matched as substrings, first hit wins.
const LOOK := {
	"factory_facade_brick_doors": {"tint": Color(0.58, 0.58, 0.56), "saturation": 0.9, "grime": 1.0, "rust": 0.85, "paint_vary": 1.0, "wet_roughness": 0.3},
	"factory_facade_brick": {"tint": Color(0.66, 0.58, 0.55), "saturation": 0.72, "grime": 1.0, "wet_roughness": 0.4},
	"factory_facade_garage": {"tint": Color(0.5, 0.56, 0.58), "grime": 0.8, "wet_roughness": 0.3},
	"facade_plaster": {"tint": Color(0.62, 0.66, 0.6), "saturation": 0.35, "grime": 1.0, "wet_roughness": 0.5},
	"facade_trim": {"tint": Color(0.7, 0.7, 0.7), "saturation": 0.5, "grime": 0.8, "wet_roughness": 0.35},
	"trashbag": {"wet_roughness": 0.14},
	"covered_car": {"wet_roughness": 0.26},
	"korean_public_payphone": {"wet_response": 0.35},
	"cardboard": {"tint": Color(0.7, 0.66, 0.62)},
	"monobloc": {"tint": Color(0.75, 0.75, 0.72)},
}

var _scenes := {}      # id -> Array[{name, mesh, xform, aabb}]
var _materials := {}   # source material -> converted material


func parts(id: String) -> Array:
	if not _scenes.has(id):
		var list := []
		var inst: Node = load(ROOT % [id, id]).instantiate()
		_collect(inst, Transform3D.IDENTITY, list)
		inst.free()
		_scenes[id] = list
	return _scenes[id]


func _collect(n: Node, x: Transform3D, list: Array) -> void:
	if n is Node3D:
		x = x * n.transform
	if n is MeshInstance3D and n.mesh:
		list.append({"name": String(n.name), "mesh": n.mesh, "xform": x, "aabb": x * n.mesh.get_aabb()})
	for c in n.get_children():
		_collect(c, x, list)


## Spawn parts of a model whose names contain `filter` (empty = everything).
## With `recenter`, the selection is moved so its base centre sits at the origin.
func spawn(parent: Node, id: String, xform: Transform3D, filter := "", recenter := false, exclude := "") -> Node3D:
	var root := Node3D.new()
	root.name = id
	root.transform = xform
	var chosen := parts(id).filter(func(p): return (filter == "" or p.name.contains(filter)) and (exclude == "" or not p.name.contains(exclude)))
	if chosen.is_empty():
		push_warning("Kit: nothing in %s matches '%s'" % [id, filter])
	var off := Vector3.ZERO
	if recenter and not chosen.is_empty():
		var bb: AABB = chosen[0].aabb
		for p in chosen:
			bb = bb.merge(p.aabb)
		off = -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
	for p in chosen:
		_add_mesh(root, p, Transform3D(Basis.IDENTITY, off) * p.xform)
	parent.add_child(root, true)
	return root


## Spawn a facade cell: the named wall piece plus any door or window sitting in it.
## Without `doors` a doorway is left as an open hole.
func cell(parent: Node, id: String, wall: String, xform: Transform3D, doors := true) -> void:
	var full := wall
	var all := parts(id)
	var found := all.filter(func(p): return p.name == full)
	if found.is_empty():
		push_error("Kit: no cell %s" % full)
		return
	var w: Dictionary = found[0]
	var bb: AABB = w.aabb
	var origin := Vector3(roundf(bb.position.x), roundf(bb.position.y), roundf(bb.end.z))
	var inv := Transform3D(Basis.IDENTITY, -origin)
	_add_mesh(parent, w, xform * inv * w.xform)
	var box := AABB(Vector3(bb.position.x, origin.y, origin.z - 0.9), Vector3(bb.size.x, 3.0, 1.5))
	for p in all:
		var tail: String = p.name
		if (tail.begins_with("window_") or (doors and tail.begins_with("door_"))) and box.has_point(p.aabb.get_center()):
			_add_mesh(parent, p, xform * inv * p.xform)


## Overlay trims (dado, cornice, crown): placed by their kit X origin, at the cell's height.
func trim(parent: Node, id: String, piece: String, xform: Transform3D) -> void:
	var full := piece
	for p in parts(id):
		if p.name == full:
			var o := Vector3(roundf(p.aabb.position.x), roundf(p.aabb.position.y * 2.0) / 2.0, 0.0)
			_add_mesh(parent, p, xform * Transform3D(Basis.IDENTITY, -o) * p.xform)
			return
	push_error("Kit: no trim %s" % full)


func _add_mesh(parent: Node, p: Dictionary, x: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = p.name
	mi.set_meta("part", p.name)
	mi.mesh = p.mesh
	mi.transform = x
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	for i in p.mesh.get_surface_count():
		mi.set_surface_override_material(i, restyle(p.mesh.surface_get_material(i)))
	parent.add_child(mi, true)


func restyle(src: Material) -> Material:
	if not src is BaseMaterial3D:
		return src
	if _materials.has(src):
		return _materials[src]
	var n := src.resource_name
	var out: Material
	if n.contains("facade") and n.ends_with("glass"):
		out = ShaderMaterial.new()
		out.shader = WINDOW
	elif n.ends_with("_bulb") or n.ends_with("_glass"):
		out = src.duplicate()      # lamp parts: Practical drives their emission
	else:
		out = ShaderMaterial.new()
		out.shader = WET_CUTOUT if src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or src.cull_mode == BaseMaterial3D.CULL_DISABLED else WET
		out.set_shader_parameter("albedo_tex", src.albedo_texture)
		out.set_shader_parameter("normal_tex", src.normal_texture)
		out.set_shader_parameter("orm_tex", src.roughness_texture)
		out.set_shader_parameter("metallic_mult", src.metallic)
		out.set_shader_parameter("tint", src.albedo_color)
		for key in LOOK:
			if n.contains(key):
				for prop in LOOK[key]:
					out.set_shader_parameter(prop, LOOK[key][prop])
				break
	out.resource_name = n
	_materials[src] = out
	return out
