class_name Weather
extends Node3D
## Rain around the active camera, ground splashes, and lightning.

var rain: GPUParticles3D
var splash: GPUParticles3D
var _flash := 0.0
var lit := false           # a bolt is lighting the scene, flicker and afterglow included
var _bolt: Tween
var _flash_light: DirectionalLight3D
var backlights: Array[Light3D] = []    # other lights the lightning drives, at full energy at 1.0
var _back_energy: Array[float] = []

signal thunder(delay: float)


func _ready() -> void:
	rain = GPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 9000
	rain.lifetime = 1.15
	rain.preprocess = 1.0
	rain.local_coords = false
	rain.visibility_aabb = AABB(Vector3(-14, -14, -14), Vector3(28, 28, 28))
	# rain.gdshader orients each streak itself
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	# Tall enough that looking up shows rain coming out of the dark, not a ceiling it starts at
	pm.emission_box_extents = Vector3(10, 2.5, 10)
	pm.direction = Vector3(0.06, -1, 0.04)
	pm.spread = 1.5
	pm.initial_velocity_min = 10.5
	pm.initial_velocity_max = 13.0
	pm.gravity = Vector3(0, -2, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	rain.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.007, 0.42)
	q.material = ShaderMaterial.new()
	q.material.shader = load("res://shaders/rain.gdshader")
	rain.draw_pass_1 = q
	add_child(rain)

	var hf := GPUParticlesCollisionHeightField3D.new()
	hf.size = Vector3(24, 16, 24)
	hf.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_256      # re-rendered whenever you move
	hf.follow_camera_enabled = true
	hf.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	hf.position.y = 7.5
	add_child(hf)

	splash = GPUParticles3D.new()
	splash.name = "Splash"
	splash.amount = 1500
	splash.lifetime = 0.32
	splash.local_coords = false
	splash.visibility_aabb = AABB(Vector3(-12, -2, -12), Vector3(24, 4, 24))
	splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ParticleProcessMaterial.new()
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sm.emission_box_extents = Vector3(8, 0, 8)
	sm.gravity = Vector3.ZERO
	sm.anim_offset_min = 0.0
	sm.anim_offset_max = 1.0
	sm.scale_min = 0.6
	sm.scale_max = 1.5
	splash.process_material = sm
	var sq := QuadMesh.new()
	sq.size = Vector2(0.11, 0.11)
	sq.center_offset = Vector3(0, 0.055, 0)
	sq.material = ShaderMaterial.new()
	sq.material.shader = load("res://shaders/splash.gdshader")
	splash.draw_pass_1 = sq
	add_child(splash)

	_flash_light = DirectionalLight3D.new()
	_flash_light.rotation_degrees = Vector3(-62, 24, 0)
	_flash_light.light_color = Color(0.72, 0.82, 1.0)
	_flash_light.light_energy = 0.0
	_flash_light.shadow_enabled = true
	_flash_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_flash_light.directional_shadow_max_distance = 60
	_flash_light.visible = false
	add_child(_flash_light)
	set_rain(1.0)


func set_rain(v: float) -> void:
	RenderingServer.global_shader_parameter_set("rain_amount", v)
	rain.amount_ratio = v
	splash.amount_ratio = v
	rain.emitting = v > 0.01
	splash.emitting = v > 0.01


func set_wetness(v: float) -> void:
	RenderingServer.global_shader_parameter_set("wetness", v)


## A bolt. With `hold` the sky keeps flickering for that many seconds after the first
## strokes, as a long multi-stroke flash does, before it goes dark again.
func strike(strength := 1.0, hold := 0.0) -> void:
	if _bolt:
		_bolt.kill()
	lit = true
	var tw := create_tween()
	_bolt = tw
	tw.tween_method(_set_flash, 0.0, strength, 0.03)
	tw.tween_method(_set_flash, strength, 0.15 * strength, 0.07)
	tw.tween_interval(0.05)
	tw.tween_method(_set_flash, 0.15 * strength, 0.85 * strength, 0.03)
	var v := 0.85 * strength
	var left := hold
	while left > 0.0:
		# Sag towards a dim glow, then a restroke, each weaker than the last
		var low := strength * randf_range(0.22, 0.35)
		var sag := randf_range(0.12, 0.3)
		tw.tween_method(_set_flash, v, low, sag).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		var high := strength * lerpf(0.7, 0.4, 1.0 - left / hold) * randf_range(0.8, 1.1)
		tw.tween_method(_set_flash, low, high, 0.025)
		v = high
		left -= sag + 0.025
	tw.tween_method(_set_flash, v, 0.0, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func(): lit = false)
	thunder.emit(randf_range(0.5, 1.6))


func _set_flash(v: float) -> void:
	_flash = v
	RenderingServer.global_shader_parameter_set("lightning", v)
	_flash_light.light_energy = v * 1.5
	_flash_light.visible = v > 0.001
	for i in backlights.size():
		backlights[i].light_energy = v * _back_energy[i]
		backlights[i].visible = v > 0.001


func add_backlight(l: Light3D, energy: float) -> void:
	backlights.append(l)
	_back_energy.append(energy)


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var ahead := -cam.global_basis.z
		ahead.y = 0.0
		var p := cam.global_position + ahead * 4.0
		rain.global_position = Vector3(p.x, cam.global_position.y + 8.0, p.z)
		splash.global_position = Vector3(p.x, 0.015, p.z)
