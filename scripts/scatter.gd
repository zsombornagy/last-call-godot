class_name Scatter
extends MeshInstance3D
## Feeds every light in the "fog_lights" group to the analytic scattering pass.

const MAX_LIGHTS := 16
var mat := ShaderMaterial.new()
var _pos := PackedVector4Array()
var _dir := PackedVector4Array()
var _col := PackedVector4Array()
var _all: Array[Node] = []
var _count := -1


func _ready() -> void:
	mesh = QuadMesh.new()
	mesh.size = Vector2(1, 1)
	mat.shader = load("res://shaders/scatter.gdshader")
	mat.render_priority = -100     # under rain, splashes and steam
	material_override = mat
	extra_cull_margin = 16384.0
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	gi_mode = GI_MODE_DISABLED


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# The group only changes when lights are added or freed; re-fetch then, not every frame
	var n := get_tree().get_node_count_in_group("fog_lights")
	if n != _count:
		_count = n
		_all = get_tree().get_nodes_in_group("fog_lights")
	var eye := cam.global_position
	var lights := _all.filter(func(l: Light3D): return l.visible and l.light_energy > 0.01 and l.is_visible_in_tree())
	if lights.size() > MAX_LIGHTS:
		lights.sort_custom(func(a, b): return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
		lights.resize(MAX_LIGHTS)
	_pos.resize(MAX_LIGHTS)
	_dir.resize(MAX_LIGHTS)
	_col.resize(MAX_LIGHTS)
	var i := 0
	for l: Light3D in lights:
		var p := l.global_position
		var fwd := -l.global_basis.z.normalized()
		var reach := 8.0
		var c := -1.0
		var soft := 0.03
		if l is SpotLight3D:
			reach = l.spot_range
			c = cos(deg_to_rad(l.spot_angle * 0.92))
		elif l is OmniLight3D:
			reach = l.omni_range
		elif l is AreaLight3D:
			reach = l.area_range
			p += fwd * 0.45
			soft = 0.5
		var k := l.light_color.srgb_to_linear() * l.light_energy * l.light_volumetric_fog_energy
		_pos[i] = Vector4(p.x, p.y, p.z, reach)
		_dir[i] = Vector4(fwd.x, fwd.y, fwd.z, c)
		_col[i] = Vector4(k.r, k.g, k.b, soft)
		i += 1
	mat.set_shader_parameter("light_count", i)
	mat.set_shader_parameter("light_pos", _pos)
	mat.set_shader_parameter("light_dir", _dir)
	mat.set_shader_parameter("light_col", _col)
