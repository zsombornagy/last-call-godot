@tool
class_name Alley
extends Node3D
## Assembles the whole set from modular pieces. Runs in the editor too, so the scene is
## visible there, but nothing generated is saved: this script is the level.
##
## Axes: the alley runs along -Z. Walls at x = -3 and x = +3. Street mouth at z = -39.

const FACTORY := "modular_factory_facade"
const FLATS := "modular_urban_apartments_facade"
const SODIUM := Color(1.0, 0.56, 0.2)
const TUBE := Color(0.78, 1.0, 0.9)
const NEON_RED := Color(1.0, 0.07, 0.035)
const FENCE_LAYER := 1 << 10     # render layer 11: things the lightning backlight leaves dark

var kit := Kit.new()
var payphone_pos := Vector3(-2.82, 1.0, -21.2)
var phone_light: Practical
var back_passage: Passage
var _first: Array[MeshInstance3D] = []      # the caller's posters in the alley
var _shutter: Node3D
var _shutter_body: StaticBody3D
var mouth_light: Practical
var flash_backlight: SpotLight3D
var _solid: StaticBody3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7
	for c in get_children():
		c.free()
	_solid = StaticBody3D.new()
	_solid.name = "Colliders"
	add_child(_solid)
	_ground()
	_buildings()
	_fire_escapes()
	_services()
	_props()
	_payphone()
	_back_door()
	_lights()
	_neon_sign()
	_shop()
	_steam()
	_street_closed()
	_posters()
	_probes()


# --- helpers ---------------------------------------------------------------

func _at(x: float, y: float, z: float, yaw := 0.0, s := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)).scaled(Vector3.ONE * s), Vector3(x, y, z))


func _collider(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var s := CollisionShape3D.new()
	s.shape = BoxShape3D.new()
	s.shape.size = size
	s.transform = _at(center.x, center.y, center.z, yaw)
	_solid.add_child(s, true)


func _box(center: Vector3, size: Vector3, mat: Material, parent: Node = self, shadows := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.mesh.size = size
	m.position = center
	m.material_override = mat
	if not shadows:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m, true)
	return m


func _metal(c: Color, rough := 0.35, metallic := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metallic
	return m


func _tex(id: String, suffix: String) -> Texture2D:
	return load("res://assets/polyhaven/%s/%s_%s.jpg" % [id, id, suffix])


## Round tube along a polyline. Used for neon, conduit and sagging cables.
func _tube(points: PackedVector3Array, radius: float, sides := 8) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ref := Vector3.UP
	for i in points.size():
		var dir := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		if absf(dir.dot(ref)) > 0.95:
			ref = Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.BACK
		var u := dir.cross(ref).normalized()
		var v := dir.cross(u).normalized()
		ref = v.cross(dir).normalized() if absf(dir.dot(v)) < 0.5 else ref
		for s in sides + 1:
			var a := TAU * s / sides
			var n := u * cos(a) + v * sin(a)
			st.set_normal(n)
			st.set_uv(Vector2(float(s) / sides, i))
			st.add_vertex(points[i] + n * radius)
	var w := sides + 1
	for i in points.size() - 1:
		for s in sides:
			var a := i * w + s
			for idx in [a, a + w, a + 1, a + 1, a + w, a + w + 1]:
				st.add_index(idx)
	return st.commit()


func _cable(a: Vector3, b: Vector3, sag: float, radius := 0.012) -> void:
	var pts := PackedVector3Array()
	for i in 21:
		var t := i / 20.0
		pts.append(a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
	var m := MeshInstance3D.new()
	m.name = "Cable"
	m.mesh = _tube(pts, radius, 5)
	m.material_override = _metal(Color(0.015, 0.015, 0.017), 0.3, 0.0)
	m.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_child(m, true)


# --- set -------------------------------------------------------------------

func _ground() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ground.gdshader")
	for pair in [["asphalt", "asphalt_02"], ["cobble", "cobblestone_embedded_asphalt"]]:
		for m in [["d", "diff"], ["n", "nor_gl"], ["arm", "arm"], ["h", "disp"]]:
			mat.set_shader_parameter("%s_%s" % [pair[0], m[0]], _tex(pair[1], m[1]))
	var g := MeshInstance3D.new()
	g.name = "Ground"
	g.mesh = PlaneMesh.new()
	g.mesh.size = Vector2(70, 70)
	g.mesh.subdivide_width = 20
	g.mesh.subdivide_depth = 20
	g.position = Vector3(0, 0, -20)
	g.material_override = mat
	add_child(g)
	_collider(Vector3(0, -0.5, -20), Vector3(70, 1, 70))


## One wall run. `rows` is bottom to top; each row lists cell names, repeated to fill `cols`.
## Local +X runs along the wall and the facade faces local +Z.
func _facade(id: String, origin: Vector3, yaw: float, cols: int, rows: Array, skip := [], open := []) -> void:
	facade_into(self, id, origin, yaw, cols, rows, skip, open)


func facade_into(parent: Node, id: String, origin: Vector3, yaw: float, cols: int, rows: Array, skip := [], open := []) -> void:
	var root := Node3D.new()
	root.name = "Facade"
	root.transform = _at(origin.x, origin.y, origin.z, yaw)
	parent.add_child(root, true)
	for r in rows.size():
		var row: Array = rows[r]
		for c in cols:
			if [c, r] in skip:
				continue
			kit.cell(root, id, row[c % row.size()], _at(c * 3.0, r * 3.0, 0), not [c, r] in open)
	var crown := "crown_standard_standard_01"
	var cornice := "cornice01_standard_standard_01" if id == FACTORY else "cornice_standard_standard_01"
	for c in cols:
		kit.trim(root, id, crown, _at(c * 3.0, rows.size() * 3.0 - (0.2 if id == FACTORY else 0.6), 0))
		kit.trim(root, id, cornice, _at(c * 3.0, 2.95, 0))


func _buildings() -> void:
	var solid := _metal(Color(0.03, 0.03, 0.03), 1.0, 0.0)
	var f_low := ["wall_standard_standard_01"]
	var f_mid := ["wall_window_centered_medium_01", "wall_window_centered_large_01", "wall_window_centered_medium_01"]
	var f_arch := ["wall_window_centered_medium_02", "wall_window_centered_large_02", "wall_window_centered_medium_02"]
	var a_mid := ["wall_window_centered_double_01", "wall_window_centered_small_01", "wall_window_centered_large_01"]
	var a_up := ["wall_window_centered_double_02", "wall_window_centered_small_02", "wall_window_centered_large_02"]

	# Left, near: brick, z = 9 .. -9
	_facade(FACTORY, Vector3(-3, 0, 9), 90, 6, [
		["wall_standard_standard_01", "wall_door_recessed_small_01", "wall_standard_standard_01", "wall_window_centered_double_01", "wall_door_centered_large_01", "wall_standard_standard_01"],
		f_mid, f_arch, f_mid])
	# Yard recess, z = -9 .. -15
	_facade(FACTORY, Vector3(-9, 0, -9), 90, 2, [["wall_window_centered_double_02", "wall_door_centered_small_01"], f_mid, f_arch, f_mid])
	_facade(FACTORY, Vector3(-3, 0, -9), 180, 2, [f_low, ["wall_window_centered_small_01"], f_low, ["wall_window_centered_small_02"]])
	_facade(FLATS, Vector3(-9, 0, -15), 0, 2, [["wall_standard_standard_01"], ["wall_window_centered_small_01", "wall_standard_standard_01"], a_up, a_up])
	# Left, far: plaster flats, z = -15 .. -39. The payphone hangs on this wall.
	_facade(FLATS, Vector3(-3, 0, -15), 90, 8, [
		["wall_door_centered_small_01", "wall_standard_standard_01", "wall_standard_standard_01", "wall_window_centered_double_03", "wall_door_centered_large_01", "wall_window_centered_small_03", "wall_standard_standard_01", "wall_window_centered_double_03"],
		a_mid, a_up, a_mid, a_up])
	# Right, near: plaster flats with the late-night shop, z = -12 .. 9
	_facade(FLATS, Vector3(3, 0, -12), -90, 7, [
		["wall_standard_standard_01", "wall_window_centered_large_03", "wall_window_centered_large_03", "wall_door_centered_small_02", "wall_standard_standard_01", "wall_window_centered_double_03", "wall_door_centered_small_01"],
		a_mid, a_up, a_mid])
	# Right, far: brick warehouse, z = -39 .. -12
	_facade(FACTORY, Vector3(3, 0, -39), -90, 9, [
		["wall_standard_standard_01", "wall_window_centered_double_01", "wall_door_centered_small_01", "wall_standard_standard_01", "wall_window_centered_medium_01", "wall_door_recessed_large_01", "wall_standard_standard_01", "wall_window_centered_large_01", "wall_standard_standard_01"],
		f_mid, f_arch, f_mid, f_arch])
	# Across the street, seen through the fog
	_facade(FACTORY, Vector3(-18, 0, -50), 0, 12, [
		["wall_door_centered_large_01", "wall_window_centered_large_01"], ["wall_window_centered_large_01"], ["wall_window_centered_large_02"], ["wall_window_centered_large_01"], ["wall_window_centered_large_02"]])
	# Dead end behind the player, with a shuttered doorway into the passage (x -2.4 .. -0.6)
	_facade(FACTORY, Vector3(3, 0, 9), 180, 2, [["wall_standard_standard_01", "wall_door_centered_large_01"], ["wall_window_centered_medium_01"], f_arch, f_mid], [], [[1, 0]])

	# Opaque cores stop light and GI leaking through one-sided facades.
	for b in [
		[Vector3(-9.7, 6, 3), Vector3(12, 12, 11.2)],
		[Vector3(-15.8, 6, -12), Vector3(12, 12, 8)],
		[Vector3(-9.7, 7.5, -27), Vector3(12, 15, 22.6)],
		[Vector3(9.7, 6, -1.5), Vector3(12, 12, 20.6)],
		[Vector3(9.7, 7.5, -25.5), Vector3(12, 15, 26.6)],
		[Vector3(0, 7.5, -56.7), Vector3(44, 15, 12)],
		# Behind the dead end, carved round the passage (x -6.5 .. -0.3, z 9 .. 17.4, 2.8 high)
		[Vector3(0, 6, 19.55), Vector3(18, 12, 4.3)], [Vector3(4.35, 6, 13.55), Vector3(9.3, 12, 7.7)],
		[Vector3(-7.75, 6, 13.55), Vector3(2.5, 12, 7.7)], [Vector3(-3.4, 7.45, 13.55), Vector3(6.2, 9.1, 7.7)],
	]:
		_box(b[0], b[1], solid)
	for c in [
		[Vector3(-4, 4, 0), Vector3(2, 8, 18)], [Vector3(-10, 4, -12), Vector3(2, 8, 8)],
		[Vector3(-6, 4, -8), Vector3(6, 8, 2)], [Vector3(-6, 4, -16), Vector3(6, 8, 2)],
		[Vector3(-4, 4, -27), Vector3(2, 8, 24)], [Vector3(4, 4, -15), Vector3(2, 8, 48)],
		# The street mouth is set dressing: stop at the kerb, across the whole width, so
		# there is no way round the end of the side walls into the street.
		[Vector3(0, 4, -40.0), Vector3(40, 8, 1.2)], [Vector3(-3.2, 4, 10), Vector3(1.6, 8, 2)], [Vector3(1.7, 4, 10), Vector3(4.6, 8, 2)],
		[Vector3(-1.5, 5.2, 10), Vector3(1.8, 5.6, 2)],
		# Belt and braces: walls round the edge of the ground
		[Vector3(0, 10, -55.5), Vector3(72, 20, 1)], [Vector3(0, 10, 15.5), Vector3(72, 20, 1)],
		[Vector3(-35.5, 10, -20), Vector3(1, 20, 72)], [Vector3(35.5, 10, -20), Vector3(1, 20, 72)],
	]:
		_collider(c[0], c[1])


func _fire_escapes() -> void:
	for spec in [[Vector3(-3, 0, -27.5), 90.0, 4], [Vector3(3, 0, -27), -90.0, 4], [Vector3(-3, 0, 2.5), 90.0, 3]]:
		var root := Node3D.new()
		root.name = "FireEscape"
		root.transform = _at(spec[0].x, 0, spec[0].z, spec[1])
		add_child(root, true)
		var id := "modular_fire_escape"
		for level in range(1, spec[2]):
			var y: float = level * 3.0 + 0.1
			var z := 0.8
			kit.spawn(root, id, _at(0, y + 2.88, z), "platform_bottom")
			kit.spawn(root, id, _at(0, y + 1.9, z), "railing_bottom")
			if level < spec[2] - 1:
				var t := _at(0, y + 0.7, z)
				t.basis = t.basis.scaled(Vector3(1, 0.77, 1))
				kit.spawn(root, id, t, "stairs")
		kit.spawn(root, id, _at(-3.9 + 1.7, 3.3, 0.9), "ladder_bottom")


func _services() -> void:
	# Air-con units and their drip stains make the upper walls read as lived in.
	for a in [[-2.98, 4.6, -17.6, 90, "rusted"], [-2.98, 7.7, -23.3, 90, "unit"], [-2.98, 4.6, -35.8, 90, "unit"],
			[2.98, 4.5, -9.6, -90, "rusted"], [2.98, 7.6, -3.4, -90, "unit"], [2.98, 4.5, 2.6, -90, "unit"], [2.98, 7.6, -20.8, -90, "rusted"]]:
		var rusted: bool = a[4] == "rusted"
		kit.spawn(self, "exterior_aircon_unit", _at(a[0], a[1], a[2], a[3]) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.2)), "rusted" if rusted else "", true, "" if rusted else "rusted")
	# Downpipes
	for p in [[-2.9, -14.85 - 0.3], [-2.9, -30.1], [2.9, -12.2], [2.9, -33.1], [-2.9, 5.9]]:
		var pts := PackedVector3Array([Vector3(p[0], 13, p[1]), Vector3(p[0], 6, p[1]), Vector3(p[0], 0.32, p[1]), Vector3(p[0] * 0.985, 0.2, p[1]), Vector3(p[0] * 0.94, 0.14, p[1])])
		var m := MeshInstance3D.new()
		m.name = "Downpipe"
		m.mesh = _tube(pts, 0.055, 12)
		m.material_override = _metal(Color(0.09, 0.1, 0.1), 0.32, 0.6)
		m.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
		add_child(m, true)
		for y in [1.4, 4.2, 7.0, 9.8]:
			_box(Vector3(p[0], y, p[1]), Vector3(0.15, 0.05, 0.15), _metal(Color(0.07, 0.07, 0.07), 0.4))
	# Overhead cables, bunched the way they really are
	for i in 16:
		var za := _rng.randf_range(4, -36)
		var zb := za + _rng.randf_range(-7, 7)
		_cable(Vector3(-2.95, _rng.randf_range(5.2, 9.5), za), Vector3(2.95, _rng.randf_range(5.2, 9.5), zb), _rng.randf_range(0.3, 0.9), _rng.randf_range(0.007, 0.016))
	for i in 5:
		_cable(Vector3(2.9, 5.6 + i * 0.07, 8), Vector3(2.85, 5.5 + i * 0.07, -11.9), 0.15 + i * 0.04)
		_cable(Vector3(2.85, 5.5 + i * 0.07, -11.9), Vector3(2.85, 6.2 + i * 0.07, -38), 0.35 + i * 0.05)
	kit.spawn(self, "power_box_01", _at(-2.96, 1.5, -19.2, 90))
	kit.spawn(self, "security_camera_01", _at(2.97, 3.4, -13.2, -120))
	kit.spawn(self, "water_manhole_cover", _at(0.5, 0.0, -10.5))
	kit.spawn(self, "water_manhole_cover", _at(-0.6, 0.0, -29.0, 40))


func _props() -> void:
	var car := kit.spawn(self, "covered_car", _at(-6.1, 0, -12.1, 84))
	car.name = "CoveredCar"
	_collider(Vector3(-6.1, 0.7, -12.1), Vector3(4.4, 1.4, 1.8), -6)
	kit.spawn(self, "metal_trash_can", _at(-2.5, 0, -8.2, 70), "rust", true)
	kit.spawn(self, "metal_trash_can", _at(2.45, 0, -16.9, -80), "", true, "rust")
	for t in [[2.5, -17.8, 10], [2.2, -18.3, 130], [2.62, -18.7, 220], [-2.5, -7.5, 60], [-2.6, -6.9, 190], [2.5, -30.4, 15], [2.3, -30.9, 100], [-2.55, -34.2, 45]]:
		kit.spawn(self, "trashbag", _at(t[0], 0, t[1], t[2], _rng.randf_range(0.95, 1.25)))
	for b in [[2.55, 0, -14.4, 8], [2.6, 0.33, -14.42, 22], [2.55, 0, -15.0, 80], [-2.6, 0, -16.9, 12], [2.5, 0, -8.6 - 22.9, 33]]:
		kit.spawn(self, "cardboard_box_01", _at(b[0], b[1], b[2], b[3], 1.15))
	for c in [["plastic_crate_02", 2.6, 0, 0.4, 3], ["plastic_crate_02", 2.6, 0.25, 0.42, 8], ["plastic_crate_03", 2.62, 0, 1.0, 95], ["plastic_crate_03", 2.6, 0.5, 0.4, -6], ["plastic_crate_03", -2.6, 0, -25.6, 84], ["plastic_crate_02", -2.6, 0.26, -25.6, 99]]:
		kit.spawn(self, c[0], _at(c[1], c[2], c[3], c[4]))
	kit.spawn(self, "plastic_monobloc_chair_01", _at(2.3, 0, -1.7, -110))
	kit.spawn(self, "plastic_monobloc_chair_01", _at(2.35, 0, -0.75, -70))
	kit.spawn(self, "barrel_stove", _at(-4.1, 0, -14.3))
	kit.spawn(self, "Barrel_01", _at(2.5, 0, -35.6, 40))
	kit.spawn(self, "old_tyre", _at(-3.6, 0.0, -9.6, 20))
	kit.spawn(self, "utility_box_02", _at(-2.72, 0, -31.2, 90))
	kit.spawn(self, "utility_box_01", _at(2.75, 0, -24.1, -90))
	kit.spawn(self, "concrete_road_barrier", _at(-1.7, 0, -38.4, 6))
	kit.spawn(self, "fire_hydrant", _at(2.2, 0, -38.2, -60), "aged", true)
	kit.spawn(self, "potted_plant_04", _at(2.65, 0, -11.3, 0, 1.9))
	kit.spawn(self, "potted_plant_04", _at(2.6, 0, -10.9, 90, 1.5))
	kit.spawn(self, "metal_stool_01", _at(-2.5, 0, -22.6, 15))
	kit.spawn(self, "rollershutter_door", _at(2.84, 0, -25.6, -90), "graffiti", true)
	kit.spawn(self, "street_rat", _at(1.7, 0, -18.1, 130, 1.4))
	for c in [[Vector3(2.5, 0.5, -17.8), Vector3(0.9, 1, 2.6)], [Vector3(2.55, 0.5, -14.7), Vector3(0.7, 1, 1.2)],
			[Vector3(-2.55, 0.5, -7.6), Vector3(0.8, 1, 2)], [Vector3(2.5, 0.5, 0.6), Vector3(0.8, 1, 1.4)],
			[Vector3(2.35, 0.5, -1.2), Vector3(0.8, 1, 1.7)], [Vector3(-2.7, 0.6, -31.2), Vector3(0.6, 1.2, 1)],
			[Vector3(2.7, 0.6, -24.1), Vector3(0.6, 1.2, 0.7)], [Vector3(-1.7, 0.5, -38.4), Vector3(1.6, 1, 0.7)],
			[Vector3(2.4, 0.5, -30.7), Vector3(0.9, 1, 1.2)], [Vector3(2.5, 0.5, -35.6), Vector3(0.7, 1, 0.7)],
			[Vector3(-2.5, 0.5, -22.6), Vector3(0.4, 1, 0.4)], [Vector3(-2.6, 0.4, -25.6), Vector3(0.6, 0.8, 0.6)]]:
		_collider(c[0], c[1])


func _payphone() -> void:
	var root := build_payphone(self, _at(-3, 0, payphone_pos.z, 90))
	phone_light = root.get_node("PhoneLight")
	_collider(Vector3(-2.65, 1.2, payphone_pos.z), Vector3(0.7, 2.4, 1.2))


## A half booth against a wall. `xform` sits at the wall face, facing out along +Z.
func build_payphone(parent: Node, xform: Transform3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Payphone"
	root.transform = xform
	parent.add_child(root, true)
	var steel := _metal(Color(0.3, 0.34, 0.33), 0.42, 0.55)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.55, 0.72, 0.7, 0.13)
	glass.roughness = 0.06
	glass.metallic_specular = 0.8
	# Half booth: back plate, two glazed wings, canopy with a tube light under it
	_box(Vector3(0, 1.45, 0.03), Vector3(1.1, 1.7, 0.04), steel, root)
	for s in [-1, 1]:
		_box(Vector3(s * 0.54, 1.45, 0.36), Vector3(0.02, 1.5, 0.6), glass, root, false)
		_box(Vector3(s * 0.54, 1.45, 0.68), Vector3(0.045, 1.7, 0.045), steel, root)
		_box(Vector3(s * 0.54, 0.64, 0.36), Vector3(0.045, 0.045, 0.66), steel, root)
	_box(Vector3(0, 2.36, 0.38), Vector3(1.22, 0.13, 0.82), steel, root)
	_box(Vector3(0, 0.98, 0.2), Vector3(0.8, 0.03, 0.34), steel, root)
	# Lit header panel
	var panel := _metal(Color(0.8, 0.85, 0.8), 0.4, 0.0)
	_box(Vector3(0, 2.36, 0.8), Vector3(1.1, 0.115, 0.012), panel, root, false)
	var txt := MeshInstance3D.new()
	txt.mesh = TextMesh.new()
	txt.mesh.text = "TELEPHONE"
	txt.mesh.font = load("res://fonts/BarlowCondensed-Medium.ttf")
	txt.mesh.font_size = 64
	txt.mesh.pixel_size = 0.0016
	txt.mesh.depth = 0.004
	txt.position = Vector3(0, 2.36, 0.809)
	txt.material_override = _metal(Color(0.01, 0.03, 0.035), 0.5, 0.0)
	root.add_child(txt)
	kit.spawn(root, "korean_public_payphone_01", _at(0.05, 1.0, 0.17))

	var lamp := Practical.new()
	lamp.name = "PhoneLight"
	lamp.flicker = Practical.Flicker.FLUORESCENT
	lamp.on_mains = false
	lamp.position = Vector3(0, 2.27, 0.38)
	root.add_child(lamp)
	var tube_mat := _metal(Color.WHITE, 0.3, 0.0)
	_box(Vector3.ZERO, Vector3(0.95, 0.03, 0.12), tube_mat, lamp, false)
	lamp.add_glow_material(tube_mat, TUBE, 7.0)
	lamp.add_glow_material(panel, TUBE, 0.9)
	var sp := SpotLight3D.new()
	sp.position = Vector3(0, 0, 0.12)
	sp.rotation_degrees = Vector3(-80, 180, 0)
	sp.spot_angle = 68
	sp.spot_range = 6.5
	sp.light_color = TUBE
	sp.light_energy = 6.0
	sp.light_size = 0.5        # a metre-long tube: soft shadows, not hard pixel steps
	sp.shadow_enabled = true
	sp.shadow_blur = 1.5
	sp.light_volumetric_fog_energy = 0.9
	lamp.add_light(sp)
	var om := OmniLight3D.new()
	om.position = Vector3(0, -0.45, 0.35)
	om.omni_range = 3.2
	om.light_color = TUBE
	om.light_energy = 0.5
	om.light_specular = 0.1
	lamp.add_light(om)
	return root


## The way out at the dead end: a roller shutter, and behind it the passage. The shutter
## only goes up when the caller says run.
func _back_door() -> void:
	_shutter = kit.spawn(self, "rollershutter_door", Transform3D(Basis.IDENTITY.scaled(Vector3(1.72, 0.99, 1.0)), Vector3(-1.5, 0, 8.98)), "", false, "graffiti")
	_shutter.name = "Shutter"
	_shutter_body = StaticBody3D.new()
	var s := CollisionShape3D.new()
	s.shape = BoxShape3D.new()
	s.shape.size = Vector3(1.8, 2.4, 0.3)
	_shutter_body.add_child(s)
	_shutter_body.position = Vector3(-1.5, 1.2, 9.15)
	add_child(_shutter_body)
	# A bulkhead over the shutter on its own supply: when the power goes, it is the light
	# you run for
	var b := Practical.new()
	b.name = "ShutterLamp"
	b.flicker = Practical.Flicker.FLUORESCENT
	b.on_mains = false
	b.transform = _at(-1.5, 2.85, 8.85, 180)
	add_child(b)
	var lamp := kit.spawn(b, "industrial_wall_lamp", Transform3D.IDENTITY)
	for mi in lamp.get_children():
		for i in mi.get_surface_override_material_count():
			var m: Material = mi.get_surface_override_material(i)
			if m is BaseMaterial3D:
				m = m.duplicate()
				mi.set_surface_override_material(i, m)
				b.add_glow_material(m, Color(1.0, 0.82, 0.6), 2.2)
	var o := OmniLight3D.new()
	o.position = Vector3(0, -0.1, 0.35)
	o.omni_range = 6.0
	o.light_color = Color(1.0, 0.82, 0.6)
	o.light_energy = 0.7
	o.shadow_enabled = true
	b.add_light(o)
	if Engine.is_editor_hint():
		return
	back_passage = Passage.new()
	back_passage.name = "BackPassage"
	back_passage.close_c = true
	back_passage.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(-1.5, 0, 9.0))
	add_child(back_passage)


func open_shutter() -> Tween:
	_shutter_body.process_mode = Node.PROCESS_MODE_DISABLED
	_shutter_body.get_child(0).disabled = true
	# Rolls up into itself under the lintel
	var tw := create_tween().set_parallel()
	tw.tween_property(_shutter, "position:y", 2.2, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_shutter, "scale:y", 0.06, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tw


func close_shutter() -> void:
	_shutter.position.y = 0.0
	_shutter.scale.y = 0.99
	_shutter_body.get_child(0).disabled = false


func _wall_lamp(x: float, y: float, z: float, yaw: float, colour: Color, energy: float, rng := 12.0, parent: Node = self, mains := true) -> Practical:
	var p := Practical.new()
	p.name = "BarnLight"
	p.flicker = Practical.Flicker.SODIUM
	p.on_mains = mains
	p.transform = _at(x, y, z, yaw)
	parent.add_child(p, true)
	_box(Vector3(0, 0.1, 0.25), Vector3(0.05, 0.05, 0.55), _metal(Color(0.04, 0.04, 0.04)), p)
	var model := kit.spawn(p, "security_light", _at(0, 0, 0.6, 180))
	for mi in model.get_children():
		for i in mi.get_surface_override_material_count():
			var m: Material = mi.get_surface_override_material(i)
			if m is BaseMaterial3D:
				m = m.duplicate()
				mi.set_surface_override_material(i, m)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				p.add_glow_material(m, colour, 5.0)
	var l := SpotLight3D.new()
	l.position = Vector3(0, -0.36, 0.6)
	l.rotation_degrees = Vector3(-84, 180, 0)
	l.spot_angle = 64
	l.spot_angle_attenuation = 0.8
	l.spot_range = rng
	l.light_color = colour
	l.light_energy = energy
	l.light_size = 0.12
	l.shadow_enabled = true
	l.light_volumetric_fog_energy = 1.3
	p.add_light(l)
	return p


func _lights() -> void:
	# Low enough that you see the lamp the first wall is lit by, from where you start
	_wall_lamp(-3, 3.8, -2.0, 90, SODIUM, 11)
	_wall_lamp(3, 5.2, -29.6, -90, SODIUM, 24)
	_wall_lamp(-9, 4.2, -13.4, 90, Color(0.75, 0.88, 1.0), 9, 9.0)
	# Bulkhead lamp over the warehouse door
	var b := Practical.new()
	b.name = "Bulkhead"
	b.flicker = Practical.Flicker.FLUORESCENT
	b.transform = _at(2.97, 2.95, -22.5, -90)
	add_child(b)
	var lamp := kit.spawn(b, "industrial_wall_lamp", Transform3D.IDENTITY)
	for mi in lamp.get_children():
		for i in mi.get_surface_override_material_count():
			var m: Material = mi.get_surface_override_material(i)
			if m is BaseMaterial3D:
				m = m.duplicate()
				mi.set_surface_override_material(i, m)
				b.add_glow_material(m, Color(1.0, 0.8, 0.55), 2.2)
	var o := OmniLight3D.new()
	o.position = Vector3(0, -0.1, 0.35)
	o.omni_range = 5.5
	o.light_color = Color(1.0, 0.8, 0.55)
	o.light_energy = 1.6
	o.shadow_enabled = true
	b.add_light(o)

	# Street beyond the mouth: the big backlight everything is silhouetted against
	mouth_light = Practical.new()
	mouth_light.name = "StreetLight"
	mouth_light.position = Vector3(1.4, 0, -44)
	add_child(mouth_light)
	var post := kit.spawn(mouth_light, "street_lamp_01", _at(0, 0, 0, 0, 1.45))
	for mi in post.get_children():
		for i in mi.get_surface_override_material_count():
			var m: Material = mi.get_surface_override_material(i)
			if m is BaseMaterial3D:
				m = m.duplicate()
				mi.set_surface_override_material(i, m)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mouth_light.add_glow_material(m, Color(0.75, 0.9, 1.0), 9.0)
	var s := SpotLight3D.new()
	s.position = Vector3(-0.6, 7.5, -3.5)
	s.rotation_degrees = Vector3(-24, 180, 0)
	s.spot_angle = 42
	s.spot_range = 46
	s.spot_attenuation = 0.7
	s.light_color = Color(0.55, 0.78, 1.0)
	s.light_energy = 13
	s.light_specular = 0.35
	s.light_size = 0.3
	s.shadow_enabled = true
	s.light_volumetric_fog_energy = 2.4
	mouth_light.add_light(s)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 5.2, 0)
	fill.omni_range = 15
	fill.light_color = Color(0.75, 0.9, 1.0)
	fill.light_energy = 5
	fill.light_volumetric_fog_energy = 1.5
	mouth_light.add_light(fill)
	# Lightning on the open street beyond the mouth, which the sky reaches and the alley
	# does not: it puts the figure against a bright wet road when the lightning comes
	flash_backlight = SpotLight3D.new()
	flash_backlight.name = "FlashBacklight"
	flash_backlight.position = Vector3(0.8, 9.0, -50.0)
	add_child(flash_backlight)
	flash_backlight.look_at_from_position(flash_backlight.position, Vector3(0.75, 0.0, -37.0))      # the road behind it, not where it stands
	flash_backlight.spot_angle = 24
	flash_backlight.spot_range = 34
	flash_backlight.spot_attenuation = 0.5
	flash_backlight.light_color = Color(0.7, 0.8, 1.0)
	flash_backlight.light_energy = 0.0
	flash_backlight.light_specular = 0.6
	flash_backlight.shadow_enabled = true
	flash_backlight.light_volumetric_fog_energy = 0.5
	flash_backlight.light_specular = 0.08
	flash_backlight.light_cull_mask = 0xFFFFF & ~FENCE_LAYER      # its glint in the wet road sat right in front of the figure
	flash_backlight.visible = false


## The street beyond the mouth is closed off: a temporary site fence across the whole
## width, striped boards in front of it. It is what stops you, and you can see that it is.
func _street_closed() -> void:
	var root := Node3D.new()
	root.name = "StreetClosed"
	root.position = Vector3(0, 0, -39.45)
	add_child(root)
	var steel := _metal(Color(0.2, 0.2, 0.2), 0.6, 0.6)
	var concrete := _metal(Color(0.2, 0.19, 0.18), 0.9, 0.0)
	var mesh := ShaderMaterial.new()
	mesh.shader = load("res://shaders/chainlink.gdshader")
	var stripes := StandardMaterial3D.new()
	stripes.albedo_texture = load("res://art/posters/barrier_stripes.png")
	stripes.roughness = 0.8
	stripes.albedo_color = Color(0.45, 0.45, 0.45)
	stripes.cull_mode = BaseMaterial3D.CULL_DISABLED
	var panels := 3
	var pw := 6.4 / panels
	mesh.set_shader_parameter("panel", Vector2(pw - 0.06, 1.94))
	for i in panels:
		var x := -3.2 + pw * (i + 0.5)
		var lean := Basis(Vector3.RIGHT, deg_to_rad(_rng.randf_range(-1.5, 1.5))) * Basis(Vector3.UP, deg_to_rad(_rng.randf_range(-2, 2)))
		var panel := Node3D.new()
		panel.transform = Transform3D(lean, Vector3(x, 0, _rng.randf_range(-0.05, 0.05)))
		root.add_child(panel)
		# Frame: two uprights, top and bottom rails
		for sx in [-1, 1]:
			var post := MeshInstance3D.new()
			post.mesh = CylinderMesh.new()
			post.mesh.top_radius = 0.02
			post.mesh.bottom_radius = 0.02
			post.mesh.height = 2.0
			post.position = Vector3(sx * (pw * 0.5 - 0.03), 1.1, 0)
			post.material_override = steel
			panel.add_child(post)
			# Concrete foot the upright stands in
			_box(Vector3(sx * (pw * 0.5 - 0.03), 0.07, 0), Vector3(0.22, 0.14, 0.62), concrete, panel)
		for y in [0.12, 2.08]:
			var rail := MeshInstance3D.new()
			rail.mesh = CylinderMesh.new()
			rail.mesh.top_radius = 0.017
			rail.mesh.bottom_radius = 0.017
			rail.mesh.height = pw - 0.06
			rail.rotation_degrees.z = 90
			rail.position = Vector3(0, y, 0)
			rail.material_override = steel
			panel.add_child(rail)
		var wire := MeshInstance3D.new()
		wire.mesh = QuadMesh.new()
		wire.mesh.size = Vector2(pw - 0.06, 1.94)
		wire.position = Vector3(0, 1.1, 0)
		wire.material_override = mesh
		panel.add_child(wire)
		# A striped board clipped across the front of each panel
		var board := MeshInstance3D.new()
		board.mesh = QuadMesh.new()
		board.mesh.size = Vector2(pw - 0.2, 0.22)
		board.material_override = stripes
		board.position = Vector3(0, 0.95, 0.04)
		board.rotation_degrees.z = _rng.randf_range(-2, 2)
		panel.add_child(board)
	# The fence only has to say "no further": keep the lightning's backlight off it, which
	# lit it up white behind the figure
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		g.layers = FENCE_LAYER


## Blade sign reading 여관 ("inn"), bent from real tube geometry stroke by stroke.
func _neon_sign() -> void:
	var sign := Practical.new()
	sign.name = "NeonSign"
	sign.flicker = Practical.Flicker.NEON
	sign.position = Vector3(2.15, 4.75, -15.2)
	add_child(sign)
	var body := _metal(Color(0.035, 0.03, 0.03), 0.3, 0.7)
	_box(Vector3.ZERO, Vector3(1.05, 2.3, 0.16), body, sign)
	for y in [-0.85, 0.85]:
		_box(Vector3(0.68, y, 0), Vector3(0.36, 0.05, 0.05), body, sign)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/neon.gdshader")
	mat.set_shader_parameter("gas", NEON_RED)
	var trim_mat: ShaderMaterial = mat.duplicate()
	trim_mat.set_shader_parameter("gas", Color(1.0, 0.36, 0.1))
	trim_mat.set_shader_parameter("energy", 5.0)
	var circle := func(c: Vector2, r: float) -> PackedVector2Array:
		var a := PackedVector2Array()
		for i in 33:
			a.append(c + Vector2(cos(TAU * i / 32.0), sin(TAU * i / 32.0)) * r)
		return a
	# Strokes in sign space: x right, y up, centred
	var strokes: Array = [
		# 여
		circle.call(Vector2(-0.17, 0.58), 0.155),
		PackedVector2Array([Vector2(0.27, 0.94), Vector2(0.27, 0.2)]),
		PackedVector2Array([Vector2(0.06, 0.67), Vector2(0.25, 0.67)]),
		PackedVector2Array([Vector2(0.06, 0.48), Vector2(0.25, 0.48)]),
		# 관
		PackedVector2Array([Vector2(-0.33, -0.16), Vector2(0.04, -0.16), Vector2(0.03, -0.36)]),
		PackedVector2Array([Vector2(-0.16, -0.36), Vector2(-0.16, -0.53)]),
		PackedVector2Array([Vector2(-0.37, -0.55), Vector2(0.09, -0.53)]),
		PackedVector2Array([Vector2(0.24, -0.1), Vector2(0.24, -0.7)]),
		PackedVector2Array([Vector2(0.26, -0.4), Vector2(0.39, -0.4)]),
		PackedVector2Array([Vector2(-0.24, -0.68), Vector2(-0.24, -0.92), Vector2(0.3, -0.92)]),
	]
	var frame := PackedVector2Array([Vector2(-0.47, -1.08), Vector2(-0.47, 1.08), Vector2(0.47, 1.08), Vector2(0.47, -1.08), Vector2(-0.47, -1.08)])
	for face in [1.0, -1.0]:
		for i in strokes.size() + 1:
			var border := i == strokes.size()
			var src: PackedVector2Array = frame if border else strokes[i]
			var pts := PackedVector3Array()
			for j in src.size():
				pts.append(Vector3(src[j].x * face, src[j].y, 0.125 * face))
			var tube := MeshInstance3D.new()
			tube.name = "Tube"
			tube.mesh = _tube(_dense(pts), 0.011 if border else 0.02, 10)
			tube.material_override = trim_mat if border else mat
			tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sign.add_child(tube, true)
			sign.add_neon(tube)
		var a := AreaLight3D.new()
		a.area_size = Vector2(0.9, 2.1)
		a.area_range = 11.0
		a.position.z = 0.17 * face
		a.rotation_degrees.y = 180.0 if face > 0.0 else 0.0
		a.light_color = Color(1.0, 0.12, 0.06)
		a.light_energy = 4.0
		a.light_volumetric_fog_energy = 1.8
		sign.add_light(a)


func _dense(src: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in src.size() - 1:
		for k in 4:
			out.append(src[i].lerp(src[i + 1], k / 4.0))
	out.append(src[-1])
	return out


## Late-night shop: warm windows at street level spilling onto the wet ground.
func _shop() -> void:
	var shop := Practical.new()
	shop.name = "Shop"
	shop.position = Vector3(2.9, 1.35, -6.0)
	add_child(shop)
	for z in [-1.5, 1.5]:
		var a := AreaLight3D.new()
		a.area_size = Vector2(1.7, 1.6)
		a.area_range = 7.5
		a.position = Vector3(-0.05, 0, z)
		a.rotation_degrees.y = 90
		a.light_color = Color(1.0, 0.63, 0.3)
		a.light_energy = 3.4
		a.light_volumetric_fog_energy = 0.3
		shop.add_light(a)
	# Both shop windows use the stocked-shelves interior. Match on the part name stored by
	# Kit, since Godot renames duplicate nodes.
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mi.get_meta("part", "") != "window_centered_large_03":
			continue
		for i in mi.get_surface_override_material_count():
			var m: Material = mi.get_surface_override_material(i)
			if m is ShaderMaterial and m.shader == Kit.WINDOW:
				m = m.duplicate()
				m.set_shader_parameter("shop", 1.0)
				m.set_shader_parameter("glow", 1.5)
				mi.set_surface_override_material(i, m)
	# Awning
	var awning := _metal(Color(0.2, 0.035, 0.03), 0.4, 0.0)
	var aw := _box(Vector3(2.5, 2.72, -6.0), Vector3(1.15, 0.03, 6.2), awning)
	aw.rotation_degrees.z = 20
	_box(Vector3(1.97, 2.43, -6.0), Vector3(0.02, 0.2, 6.2), awning)


func _steam() -> void:
	for e in [[Vector3(0.5, 0.05, -10.5), 0.22, 1.0], [Vector3(2.1, 0.05, -25.0), 0.2, 0.8], [Vector3(2.5, 3.1, -9.2), 0.12, 0.7]]:
		var g := GPUParticles3D.new()
		g.name = "Steam"
		g.position = e[0]
		g.amount = 26
		g.lifetime = 4.2
		g.preprocess = 4.0
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visibility_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5, 6, 5))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = e[1]
		pm.direction = Vector3(0.12, 1, 0.05)
		pm.spread = 9.0
		pm.initial_velocity_min = 0.55
		pm.initial_velocity_max = 0.9
		pm.gravity = Vector3(0.05, 0.02, 0.06)
		pm.anim_offset_max = 1.0
		pm.angle_max = 360.0
		var grow := Curve.new()
		grow.max_value = 3.0
		grow.add_point(Vector2(0, 0.35))
		grow.add_point(Vector2(1, 2.4))
		var gt := CurveTexture.new()
		gt.curve = grow
		pm.scale_curve = gt
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 0))
		ramp.set_color(1, Color(1, 1, 1, 0))
		ramp.add_point(0.12, Color.WHITE)
		ramp.add_point(0.5, Color(1, 1, 1, 0.55))
		var rt := GradientTexture1D.new()
		rt.gradient = ramp
		pm.color_ramp = rt
		g.process_material = pm
		var q := QuadMesh.new()
		q.size = Vector2(0.75, 0.75)
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/steam.gdshader")
		m.set_shader_parameter("opacity", 0.3 * e[2])
		q.material = m
		g.draw_pass_1 = q
		g.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
		add_child(g, true)


## The caller. Only ever seen backlit through rain, so a lathed silhouette is enough.
func build_figure() -> Figure:
	var root := Figure.new()
	root.name = "Figure"
	# Taller and thinner than a person, with arms too long. Its own node, as the Figure
	# sways its root's scale.
	var body := Node3D.new()
	body.name = "Body"
	body.scale = Vector3(0.94, 1.12, 0.94)
	root.add_child(body)
	# Soaked black oilcloth whose outline never holds still (shaders/figure.gdshader)
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://shaders/figure.gdshader")
	var lathe := func(profile: Array, squash: float, pos: Vector3, parent: Node3D) -> void:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var seg := 48
		for i in profile.size():
			for k in seg + 1:
				var a := TAU * k / seg
				var r: float = profile[i].x
				st.add_vertex(Vector3(cos(a) * r, profile[i].y, sin(a) * r * squash))
		for i in profile.size() - 1:
			for k in seg:
				var q := i * (seg + 1) + k
				for idx in [q, q + 1, q + seg + 1, q + 1, q + seg + 2, q + seg + 1]:
					st.add_index(idx)
		st.generate_normals()
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		m.material_override = cloth
		m.position = pos
		parent.add_child(m, true)
	# Long coat, legs, and a head hung to one side on its neck
	lathe.call([Vector2(0.29, 0.42), Vector2(0.27, 0.7), Vector2(0.215, 1.02), Vector2(0.235, 1.28), Vector2(0.25, 1.4), Vector2(0.2, 1.48), Vector2(0.075, 1.53), Vector2(0.06, 1.6)], 0.62, Vector3.ZERO, body)
	var neck := Node3D.new()
	neck.position = Vector3(0, 1.56, 0)
	neck.rotation = Vector3(0.12, 0, 0.38)
	body.add_child(neck)
	lathe.call([Vector2(0.0, 0.0), Vector2(0.06, 0.02), Vector2(0.083, 0.1), Vector2(0.088, 0.17), Vector2(0.07, 0.24), Vector2(0.0, 0.27)], 1.1, Vector3.ZERO, neck)
	for x in [-0.09, 0.09]:
		lathe.call([Vector2(0.055, 0.0), Vector2(0.05, 0.1), Vector2(0.075, 0.5)], 1.0, Vector3(x, 0, 0), body)
		lathe.call([Vector2(0.06, 0.0), Vector2(0.05, 0.07), Vector2(0.0, 0.08)], 2.2, Vector3(x, 0, 0.06), body)
	# Both arms straight down, past where hands should stop
	for arm in [[Vector3(0.21, 1.4, 0), Vector3(0.26, 1.0, 0.02), Vector3(0.25, 0.45, 0.05), Vector3(0.24, 0.3, 0.07)], [Vector3(-0.22, 1.4, 0), Vector3(-0.27, 1.0, 0), Vector3(-0.27, 0.5, 0.03), Vector3(-0.25, 0.34, 0.06)]]:
		var m := MeshInstance3D.new()
		m.mesh = _tube(_dense(PackedVector3Array(arm)), 0.05, 12)
		m.material_override = cloth
		body.add_child(m, true)
	# Shadow coming off its back and shoulders in ribbons (shaders/tendril.gdshader)
	var smoke := ShaderMaterial.new()
	smoke.shader = preload("res://shaders/tendril.gdshader")
	var rng := RandomNumberGenerator.new()
	rng.seed = 666
	for i in 10:
		var side := -1.0 if i % 2 == 0 else 1.0
		var base := Vector3(rng.randf_range(0.0, 0.2) * side, rng.randf_range(1.15, 1.6), -0.08)
		var dir := Vector3(side * rng.randf_range(0.3, 1.0), rng.randf_range(0.1, 0.9), -rng.randf_range(0.3, 0.9)).normalized()
		var bend := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6), rng.randf_range(-1, 0.3))
		var length := rng.randf_range(0.8, 1.7)
		var across := dir.cross(Vector3.FORWARD).normalized()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var n := 16
		for k in n + 1:
			var t := float(k) / n
			var p := base + dir * length * t + bend * t * t * length * 0.4
			var w := 0.08 * (1.0 - t) + 0.006
			for e in [0.0, 1.0]:
				st.set_color(Color(float(i) / 10.0, 0, 0))
				st.set_uv(Vector2(e, t))
				st.add_vertex(p + across * (e - 0.5) * w * 2.0)
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		m.material_override = smoke
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(m, true)
	# The air around it bends (shaders/haze.gdshader)
	var haze := MeshInstance3D.new()
	haze.name = "Haze"
	haze.mesh = QuadMesh.new()
	haze.mesh.size = Vector2(2.4, 3.2)
	haze.position = Vector3(0, 1.4, 0)
	var hm := ShaderMaterial.new()
	hm.shader = preload("res://shaders/haze.gdshader")
	hm.render_priority = 1
	haze.material_override = hm
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(haze)
	root.position = Vector3(0.75, 0, -32.6)
	root.visible = false
	add_child(root)
	return root


## Chalk writing on a wall, half washed down (art/chalk/`piece`.png, from
## tools/make_chalk.py). `xf` faces out of the wall, +Y up, at about the writing's middle;
## at `scale` 1 the letters are about 37 cm high.
static func chalk(parent: Node, xf: Transform3D, piece: String, scale := 1.0) -> Decal:
	var tex: Texture2D = load("res://art/chalk/%s.png" % piece)
	var d := Decal.new()
	d.name = "Chalk"
	d.texture_albedo = tex
	d.size = Vector3(tex.get_width(), 0.0, tex.get_height()) * (scale / 400.0)   # 400 px a metre
	d.size.y = 0.3
	d.modulate = Color(1, 1, 1, 0.85)
	d.upper_fade = 0.0
	d.lower_fade = 0.0
	d.normal_fade = 0.5        # the wall only, not the ground below it
	parent.add_child(d)
	# A decal projects down its -Y and lays the image's top along -Z
	var b := Basis(xf.basis.x, xf.basis.z, -xf.basis.y)
	d.transform = Transform3D(b, xf.origin - xf.basis.y * d.size.z * 0.2)
	return d


## A poster or sticker printed by tools/make_posters.py (art/posters/`key`.png, at 2000 px
## a metre), pasted flat on a wall. `xform` faces out of the wall.
func poster(parent: Node, xform: Transform3D, key: String) -> MeshInstance3D:
	var tex: Texture2D = load("res://art/posters/%s.png" % key)
	var m := MeshInstance3D.new()
	m.name = "Poster"
	m.mesh = QuadMesh.new()
	m.mesh.size = Vector2(tex.get_width(), tex.get_height()) / 2000.0
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR      # torn-off tabs
	mat.alpha_scissor_threshold = 0.5
	mat.roughness = 0.5            # soaked paper has a sheen
	mat.albedo_color = Color(0.72, 0.72, 0.7)      # grey, wet paper; white glows in the dark
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.transform = xform.translated_local(Vector3(0, 0, 0.004))
	parent.add_child(m)
	return m


## From the second night, whoever answered last night is missing too: his poster goes up
## by the phone over one of hers, and hers are a few weeks older.
func set_night(n: int) -> void:
	if _first.is_empty():
		return
	var mine: StandardMaterial3D = _first[1].material_override
	mine.albedo_texture = load("res://art/posters/%s.png" % ("alex_moran_phone" if n >= 2 else "hanna_oh_phone"))
	mine.albedo_color = Color(0.72, 0.72, 0.7)
	for i in [0, 2]:
		_first[i].material_override.albedo_color = Color(0.52, 0.5, 0.46) if n >= 2 else Color(0.72, 0.72, 0.7)


## Everyone who answered the phone, newest first: [name, "HIM"/"HER", last seen, their
## poster in the maze]. The first is the caller. Keep in step with tools/make_posters.py.
const ANSWERED := [["HANNA OH", "HER", "28 November", "hanna_oh_street"], ["PETER LANG", "HIM", "19 August 2023", "peter_lang_street"],
	["MINA SEO", "HER", "3 March 2019", "mina_seo_street"], ["ANNA REYES", "HER", "11 January 2016", "anna_reyes_street"],
	["DAVID PARK", "HIM", "2 October 2012", "david_park_street"]]


## The story on the walls: everyone who answered this phone, and when. The caller's
## posters, the newest, are by the phone; the older ones, other people, further off.
func _posters() -> void:
	var left := func(z: float, y: float, tilt: float) -> Transform3D:
		return Transform3D(Basis(Vector3.UP, PI / 2).rotated(Vector3.RIGHT, 0) * Basis(Vector3.BACK, deg_to_rad(tilt)), Vector3(-2.955, y, z))
	var right := func(z: float, y: float, tilt: float) -> Transform3D:
		return Transform3D(Basis(Vector3.UP, -PI / 2) * Basis(Vector3.BACK, deg_to_rad(tilt)), Vector3(2.955, y, z))
	# The newest: right by the phone
	_first = [poster(self, left.call(-23.35, 1.55, -2.0), "hanna_oh_sister"),
		poster(self, left.call(-24.0, 1.45, 3.0), "hanna_oh_phone"),
		poster(self, left.call(-35.2, 1.5, 2.5), "hanna_oh_street")]
	poster(self, right.call(-19.6, 1.6, 1.5), "peter_lang_inn")
	poster(self, right.call(-0.3, 1.5, -1.0), "mina_seo_work")
	# On the phone itself
	poster(get_node("Payphone"), _at(-0.36, 1.62, 0.06), "phone_sticker")


func _probes() -> void:
	for p in [[0.0, 18.0], [-18.0, 18.0], [-34.0, 14.0]]:
		var r := ReflectionProbe.new()
		r.name = "Probe"
		r.size = Vector3(6.4, 13, p[1] + 2.0)
		r.position = Vector3(0, 6.4, p[0])
		r.origin_offset = Vector3(0, -4.6, 0)
		r.box_projection = true
		r.interior = false
		r.max_distance = 45
		r.enable_shadows = false
		r.intensity = 0.8
		r.add_to_group("probes")
		add_child(r, true)
