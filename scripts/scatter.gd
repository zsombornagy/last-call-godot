class_name Scatter
extends MeshInstance3D
## Feeds every light in the "fog_lights" group to the analytic scattering pass.

const MAX_LIGHTS := 16
var mat := ShaderMaterial.new()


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
	var lights := get_tree().get_nodes_in_group("fog_lights").filter(func(l: Light3D): return l.is_visible_in_tree() and l.light_energy > 0.01)
	lights.sort_custom(func(a, b): return a.global_position.distance_squared_to(cam.global_position) < b.global_position.distance_squared_to(cam.global_position))
	var pos := PackedVector4Array()
	var dir := PackedVector4Array()
	var col := PackedVector4Array()
	for l: Light3D in lights.slice(0, MAX_LIGHTS):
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
		pos.append(Vector4(p.x, p.y, p.z, reach))
		dir.append(Vector4(fwd.x, fwd.y, fwd.z, c))
		col.append(Vector4(k.r, k.g, k.b, soft))
	mat.set_shader_parameter("light_count", pos.size())
	pos.resize(MAX_LIGHTS)
	dir.resize(MAX_LIGHTS)
	col.resize(MAX_LIGHTS)
	mat.set_shader_parameter("light_pos", pos)
	mat.set_shader_parameter("light_dir", dir)
	mat.set_shader_parameter("light_col", col)
