class_name Passage
extends Node3D
## A covered passage through a building, with two bends: in at A, along B, out at C.
##
##        A (origin, opening faces +Z)
##        |
##        +-------B-------+
##                        |
##                        C (opening at OUT, faces -Z)
##
## Every passage is built identically, so two of them make a seamless portal: crossing the
## middle of leg B in one puts you at the same spot in the other. From anywhere in B neither
## opening can be seen, only lit brick and the bends. Portal pairs are always built with the
## same rotation, so the jump is a pure translation.

const W := 1.8          # clear width; fits the large door cell of the facade kit
const H := 2.5
const LEG := 3.0
const OFFSET := 3.8     # A to C, across
const OUT := Vector3(OFFSET, 0, -(LEG * 2 + W))
const MID_X := OFFSET * 0.5

static var _wall_mat: StandardMaterial3D
static var _floor_mat: StandardMaterial3D
static var _ceil_mat: StandardMaterial3D

var close_a := false
var close_c := false
var _body: StaticBody3D


## True if local point p is inside leg B, where the jump happens.
static func in_b(p: Vector3) -> bool:
	return p.z < -LEG + 0.1 and p.z > -LEG - W - 0.1 and p.x > -W * 0.5 and p.x < OFFSET + W * 0.5


func _ready() -> void:
	_materials()
	_body = StaticBody3D.new()
	add_child(_body)
	var h := W * 0.5
	# [from, to, which way is outside]
	var walls := [
		[Vector2(-h, 0), Vector2(-h, -LEG - W), Vector2.LEFT],                     # A west, B west end
		[Vector2(-h, -LEG - W), Vector2(OFFSET - h, -LEG - W), Vector2.UP],        # B south (-z)
		[Vector2(h, 0), Vector2(h, -LEG), Vector2.RIGHT],                          # A east
		[Vector2(h, -LEG), Vector2(OFFSET + h, -LEG), Vector2.DOWN],               # B north (+z)
		[Vector2(OFFSET + h, -LEG), Vector2(OFFSET + h, OUT.z), Vector2.RIGHT],    # B east end, C east
		[Vector2(OFFSET - h, -LEG - W), Vector2(OFFSET - h, OUT.z), Vector2.LEFT], # C west
	]
	if close_a:
		walls.append([Vector2(-h, 0), Vector2(h, 0), Vector2.DOWN])
	if close_c:
		walls.append([Vector2(OFFSET - h, OUT.z), Vector2(OFFSET + h, OUT.z), Vector2.UP])
	for w in walls:
		_wall(w[0], w[1], w[2])
	var lo := Vector3(-h - 0.3, 0, OUT.z - 0.3)
	var hi := Vector3(OFFSET + h + 0.3, 0, 0.0)
	# 5 mm proud of the street, which runs on underneath: level with it, the two flicker
	_slab(Vector3((lo.x + hi.x) * 0.5, -0.095, (lo.z + hi.z) * 0.5), Vector3(hi.x - lo.x, 0.2, hi.z - lo.z), _floor_mat)
	# The roof stops short of each open end, inside the walls' thickness: flush with the
	# opening, its edge lay in the same plane as the wall around it and flickered. A brick
	# header closes the end instead, set just back from the opening and dropped a little
	# below the ceiling, so none of its faces meets another
	var r_lo := Vector3(-h - 0.25, 0, OUT.z - 0.25 if close_c else OUT.z + 0.3)
	var r_hi := Vector3(OFFSET + h + 0.25, 0, -0.25 if close_a else -0.3)
	_slab(Vector3((r_lo.x + r_hi.x) * 0.5, H + 0.15, (r_lo.z + r_hi.z) * 0.5), Vector3(r_hi.x - r_lo.x, 0.3, r_hi.z - r_lo.z), _ceil_mat)
	if not close_a:
		_slab(Vector3(0, H + 0.22, -0.17), Vector3(W + 0.5, 0.74, 0.29), _wall_mat)
	if not close_c:
		_slab(Vector3(OFFSET, H + 0.22, OUT.z + 0.17), Vector3(W + 0.5, 0.74, 0.29), _wall_mat)
	# Concrete beams across legs A and C (B has the pipe). Each runs into both walls and up
	# into the ceiling slab, so no face lies flush with another
	for z in [-0.8, -2.1]:
		_slab(Vector3(0, H - 0.05, z), Vector3(W + 0.2, 0.2, 0.25), _ceil_mat)
	for z in [-LEG - W - 1.0, -LEG - W - 2.3]:
		_slab(Vector3(OFFSET, H - 0.05, z), Vector3(W + 0.2, 0.2, 0.25), _ceil_mat)
	# A pipe along the ceiling of B, and a caged bulb over the middle
	var pipe := MeshInstance3D.new()
	pipe.mesh = CylinderMesh.new()
	pipe.mesh.top_radius = 0.05
	pipe.mesh.bottom_radius = 0.05
	pipe.mesh.height = OFFSET + W + 0.2      # into the walls: ends flush with them flicker
	pipe.rotation_degrees.z = 90
	pipe.position = Vector3(MID_X, H - 0.12, -LEG - 0.25)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.12, 0.1, 0.08)
	pm.metallic = 0.7
	pm.roughness = 0.4
	pipe.material_override = pm
	add_child(pipe)
	var bulb := MeshInstance3D.new()
	bulb.mesh = SphereMesh.new()
	bulb.mesh.radius = 0.05
	bulb.mesh.height = 0.1
	var bm := StandardMaterial3D.new()
	bm.emission_enabled = true
	bm.emission = Color(1.0, 0.7, 0.4)
	bm.emission_energy_multiplier = 8.0
	bm.albedo_color = Color.BLACK
	bulb.material_override = bm
	bulb.position = Vector3(MID_X, H - 0.22, -LEG - W * 0.5)
	add_child(bulb)
	var l := OmniLight3D.new()
	l.position = bulb.position + Vector3(0, -0.08, 0)
	l.omni_range = 5.5
	l.omni_attenuation = 1.4
	l.light_color = Color(1.0, 0.68, 0.38)
	l.light_energy = 1.1
	l.light_size = 0.05
	add_child(l)
	# Somebody counted
	Alley.chalk(self, Transform3D(Basis.IDENTITY, Vector3(1.0, 1.45, -LEG - W + 0.01)), "passage", 0.32)      # clear of the bend at x 2.9


func _materials() -> void:
	if _wall_mat:
		return
	var tex := func(path: String) -> Texture2D: return load(path)
	_wall_mat = StandardMaterial3D.new()
	_wall_mat.albedo_texture = tex.call("res://assets/polyhaven/modular_factory_facade/textures/modular_factory_facade_brick_diff_2k.jpg")
	_wall_mat.normal_enabled = true
	_wall_mat.normal_texture = tex.call("res://assets/polyhaven/modular_factory_facade/textures/modular_factory_facade_brick_nor_gl_2k.jpg")
	_wall_mat.albedo_color = Color(0.55, 0.5, 0.48)
	_wall_mat.roughness = 0.55
	_wall_mat.uv1_triplanar = true
	_wall_mat.uv1_world_triplanar = false     # local, so every copy is the same
	_wall_mat.uv1_scale = Vector3(0.33, 0.33, 0.33)
	_floor_mat = StandardMaterial3D.new()
	_floor_mat.albedo_texture = tex.call("res://assets/polyhaven/asphalt_02/asphalt_02_diff.jpg")
	_floor_mat.normal_enabled = true
	_floor_mat.normal_texture = tex.call("res://assets/polyhaven/asphalt_02/asphalt_02_nor_gl.jpg")
	_floor_mat.albedo_color = Color(0.4, 0.4, 0.4)
	_floor_mat.roughness = 0.3
	_floor_mat.uv1_triplanar = true
	_floor_mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	# The same old brick overhead, sooted darker
	_ceil_mat = StandardMaterial3D.new()
	_ceil_mat.albedo_texture = _wall_mat.albedo_texture
	_ceil_mat.normal_enabled = true
	_ceil_mat.normal_texture = _wall_mat.normal_texture
	_ceil_mat.albedo_color = Color(0.3, 0.26, 0.24)
	_ceil_mat.roughness = 0.75
	_ceil_mat.uv1_triplanar = true
	_ceil_mat.uv1_world_triplanar = false     # local, so every copy is the same
	_ceil_mat.uv1_scale = Vector3(0.5, 0.5, 0.5)


## A slab whose inner face lies on the line a-b; `out` (x, z) points away from the passage.
func _wall(a: Vector2, b: Vector2, out: Vector2) -> void:
	var c := (a + b) * 0.5 + out * 0.15
	var d := (b - a).abs()
	var size := Vector3(d.x + 0.3 if d.x > 0.0 else 0.3, H + 0.6, d.y + 0.3 if d.y > 0.0 else 0.3)
	_slab(Vector3(c.x, H * 0.5, c.y), size, _wall_mat)


func _slab(centre: Vector3, size: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.mesh.size = size
	m.position = centre
	m.material_override = mat
	add_child(m)
	var s := CollisionShape3D.new()
	s.shape = BoxShape3D.new()
	s.shape.size = size
	s.position = centre
	_body.add_child(s)
