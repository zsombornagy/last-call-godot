class_name Player
extends CharacterBody3D
## First-person controller: weighty walk, head bob, flashlight with lag, wet footsteps.

signal teleported(by: Transform3D)

const WALK := 2.1
const RUN := 4.0
const SENS := 0.0021

var enabled := false
var ignore_mouse := false      # the self-test steers; a nudged mouse must not
var mouse_ignored := 0
var speed_scale := 1.0
## While on the phone the handset cord holds you within `tether_length` of `tether_point`.
var tether_point := Vector3.INF
var tether_length := 2.2      # you can answer from 2 m away
var _safe := Transform3D.IDENTITY     # last place we stood on solid ground
var cam: Camera3D
var flashlight: SpotLight3D
var _pitch := 0.0
var _yaw := 0.0
var _bob := 0.0
var _walk_steps: Array[AudioStream] = []
var _run_steps: Array[AudioStream] = []
var _last_clip: AudioStream
var _foot: AudioStreamPlayer3D
var _last_step := 0


func _ready() -> void:
	add_to_group("player")
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.28
	shape.shape.height = 1.75
	shape.position.y = 0.875
	add_child(shape)
	cam = Camera3D.new()
	cam.position.y = 1.64
	cam.fov = 68
	cam.near = 0.05
	cam.far = 160
	cam.attributes = CameraAttributesPractical.new()
	add_child(cam)
	flashlight = SpotLight3D.new()
	flashlight.top_level = true
	flashlight.spot_range = 22
	flashlight.spot_angle = 24
	flashlight.spot_angle_attenuation = 0.6
	flashlight.light_color = Color(1.0, 0.93, 0.8)
	flashlight.light_energy = 9
	flashlight.light_volumetric_fog_energy = 0.35
	flashlight.shadow_enabled = true
	flashlight.visible = false
	flashlight.add_to_group("fog_lights")
	add_child(flashlight)
	_foot = AudioStreamPlayer3D.new()
	_foot.volume_db = -9
	add_child(_foot)
	_foot.position.y = 0.05
	_foot.unit_size = 3.0
	for i in 8:
		_walk_steps.append(load("res://audio/step_walk_%d.wav" % (i + 1)))
		_run_steps.append(load("res://audio/step_run_%d.wav" % (i + 1)))


## Move by a rigid transform (a portal jump): position, heading and momentum all carry over.
func teleport(by: Transform3D) -> void:
	global_position = by * global_position
	var turn := by.basis.get_euler().y
	_yaw += turn
	rotation.y = _yaw
	velocity = by.basis * velocity
	_safe = global_transform
	flashlight.global_transform = by * flashlight.global_transform
	teleported.emit(by)


func face(point: Vector3) -> void:
	var d := point - cam.global_position
	_yaw = atan2(-d.x, -d.z)
	_pitch = atan2(d.y, Vector2(d.x, d.z).length())
	rotation.y = _yaw
	cam.rotation.x = _pitch


func _unhandled_input(e: InputEvent) -> void:
	if not enabled:
		return
	if e is InputEventMouseMotion and ignore_mouse:
		mouse_ignored += 1
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= e.relative.x * SENS
		_pitch = clampf(_pitch - e.relative.y * SENS, -1.45, 1.45)
	elif e.is_action_pressed("flashlight"):
		flashlight.visible = not flashlight.visible


func _physics_process(dt: float) -> void:
	var wish := Vector3.ZERO
	if enabled:
		var i := Input.get_vector("left", "right", "forward", "back")
		wish = (Basis(Vector3.UP, _yaw) * Vector3(i.x, 0, i.y)) * (RUN if Input.is_action_pressed("run") else WALK) * speed_scale
	if tether_point != Vector3.INF:
		var out := Vector3(global_position.x - tether_point.x, 0, global_position.z - tether_point.z)
		var over := out.length() - tether_length
		if over > -0.15 and wish.dot(out) > 0.0:
			# Pulling away: the cord takes the outward part of the step
			var n := out.normalized()
			wish -= n * wish.dot(n)
		if over > 0.0:
			global_position -= out.normalized() * over
	var h := Vector3(velocity.x, 0, velocity.z).lerp(wish, 1.0 - exp(-9.0 * dt))
	velocity = Vector3(h.x, velocity.y - 14.0 * dt, h.z)
	move_and_slide()

	# Should anything ever let us through the floor, put us back where we last stood
	if is_on_floor():
		_safe = global_transform
	elif global_position.y < -6.0:
		global_transform = _safe
		velocity = Vector3.ZERO

	rotation.y = _yaw
	var v := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if is_on_floor():
		# Half a bob cycle per step. Strides lengthen as you speed up: about two steps a
		# second walking, under three running, which is what feet actually do.
		var stride := lerpf(1.0, 1.45, clampf((v - WALK) / (RUN - WALK), 0, 1))
		_bob += v * dt * PI / stride
	var amt := clampf(v / RUN, 0, 1)
	cam.rotation.x = _pitch + sin(_bob * 2.0) * 0.0035 * amt
	cam.rotation.z = sin(_bob) * 0.004 * amt
	cam.position = Vector3(sin(_bob) * 0.028 * amt, 1.64 - absf(sin(_bob)) * 0.045 * amt, 0)
	var step := int((_bob - 0.4 * PI) / PI)      # land just before the head dips lowest
	if step != _last_step:
		_last_step = step
		if v > 0.3:
			var pool := _run_steps if v > (WALK + RUN) * 0.5 else _walk_steps
			var clip: AudioStream = pool.pick_random()
			while clip == _last_clip:
				clip = pool.pick_random()
			_last_clip = clip
			_foot.stream = clip
			_foot.pitch_scale = randf_range(0.93, 1.07)
			_foot.volume_db = -13.0 + 6.0 * clampf(v / RUN, 0, 1) + randf_range(-1.5, 1.5)
			_foot.play()


func _process(dt: float) -> void:
	# The torch trails the view slightly, as if held
	var target := cam.global_transform
	target.origin += target.basis * Vector3(0.18, -0.22, -0.1)
	flashlight.global_position = target.origin
	flashlight.global_basis = flashlight.global_basis.orthonormalized().slerp(target.basis.orthonormalized(), 1.0 - exp(-13.0 * dt))
