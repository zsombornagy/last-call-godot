extends Node3D
## Director: title cinematic, play, the phone call, photo mode, quality settings.
##
## Command line (after `--`):
##   --shots=DIR[:name,name]   render named stills and quit
##   --trailer                 run the scripted trailer, then quit (use with --write-movie)
##   --selftest=DIR            walk to the phone, take the call, save stills, quit
##   --quality=0..3            start at a quality level

enum State { TITLE, PLAY, CALL, PHOTO, SCRIPTED }

## name: [from, look at, fov]
const SHOTS := {
	"hero": [Vector3(0.9, 1.35, 0.5), Vector3(-0.4, 2.1, -20), 50.0],
	"neon": [Vector3(-1.6, 0.6, -10.0), Vector3(1.6, 3.2, -17.5), 55.0],
	"phone": [Vector3(0.6, 1.55, -19.2), Vector3(-2.7, 1.45, -21.4), 45.0],
	"shop": [Vector3(-1.9, 1.5, -1.5), Vector3(2.4, 1.2, -7.5), 55.0],
	"mouth": [Vector3(0.3, 1.0, -24.0), Vector3(0.2, 2.6, -44), 50.0],
	"up": [Vector3(0.0, 1.5, -26.0), Vector3(0.4, 9.0, -17.0), 65.0],
	"yard": [Vector3(1.8, 1.6, -9.6), Vector3(-6.0, 1.0, -12.5), 55.0],
	"back": [Vector3(0.3, 1.6, -33.0), Vector3(-0.2, 2.4, -10), 50.0],
	"zenith": [Vector3(0.0, 1.6, -12.0), Vector3(0.3, 30.0, -14.0), 68.0],
	"rooms": [Vector3(2.4, 2.2, -27.0), Vector3(-3.0, 4.4, -24.0), 50.0],
	"rooms2": [Vector3(-2.2, 2.0, -5.0), Vector3(3.0, 4.5, -2.0), 55.0],
	"shopfront": [Vector3(0.2, 1.5, -4.0), Vector3(3.0, 1.4, -6.3), 50.0],
	"posters": [Vector3(-1.2, 1.6, -22.4), Vector3(-3.0, 1.45, -23.6), 45.0],
	"backdoor": [Vector3(0.5, 1.6, 4.5), Vector3(-1.5, 1.2, 9.0), 55.0],
	"passage": [Vector3(-1.5, 1.6, 10.0), Vector3(-1.5, 1.4, 13.5), 70.0],
	"maze": [Vector3(400 + 6 * 7.5, 1.6, -30 + 6 * 1.2), Vector3(400 + 6 * 7.5, 1.6, -30 + 6 * 8), 62.0],
	"maze_up": [Vector3(400 + 6 * 7.5, 1.6, -30 + 6 * 1.2), Vector3(400 + 6 * 3, 14, -30 + 6 * 6), 70.0],
	"sign_up": [Vector3(0.0, 1.6, -12.0), Vector3(0.3, 8.0, -18.0), 68.0],
}
## [seconds, from, to, look from, look to, fov]
const CINE := [
	[9.0, Vector3(0.7, 0.9, 1.5), Vector3(0.35, 1.25, -3.0), Vector3(-0.2, 2.2, -20), Vector3(0.0, 2.1, -22), 46.0],
	[8.0, Vector3(-1.5, 0.22, -8.6), Vector3(-0.9, 0.3, -9.8), Vector3(1.4, 2.0, -16), Vector3(1.6, 2.3, -17), 50.0],
	[8.0, Vector3(0.9, 1.5, -18.6), Vector3(-0.5, 1.5, -20.3), Vector3(-2.8, 1.5, -21.3), Vector3(-2.85, 1.45, -21.25), 40.0],
	[9.0, Vector3(-0.5, 0.7, -22.5), Vector3(0.4, 1.3, -25.5), Vector3(0.3, 2.4, -44), Vector3(0.5, 2.8, -44), 46.0],
]
## Subtitles for the caller's lines; the audio is audio/call_<key>.wav (tools/make_voice.py).
const LINES := {
	"picked_up": "You picked up.",
	"dont_talk": "Good. Don't hang up, and don't talk.",
	"power": "They're about to cut the power.",
	"look": "Now look at the street.",
	"run": "Run.",
	"shutter": "The shutter behind you. Go.",
	"still_running": "You're still running. Good.",
	"every_street": "Every street here comes back to a phone. I know. I tried them all.",
	"posters": "The posters on the walls. That's me. The twenty-eighth of November.",
	"same": "I picked up. The same as you.",
	"someone": "Someone has to answer, or it never stops ringing.",
	"thanks": "So, thank you.",
	"yours": "It's your phone now.",
}

var state := State.TITLE
var player: Player
var hud: Hud
var sound: Soundscape
var figure: Figure
var maze: Maze
var _photo: Camera3D
var _photo_rot := Vector2.ZERO
var _quality := 2
var _rain := 1.0
var _ring_in := 0.0
var _next_bolt := 14.0
var _portals: Array[Dictionary] = []

@onready var alley: Alley = $Alley
@onready var weather: Weather = $Weather
@onready var cine: Camera3D = $CineCam
@onready var env: Environment = $WorldEnvironment.environment
@onready var lens: ShaderMaterial = $Post/Lens.material
@onready var _lens_plain: Shader = lens.shader
var _lens_drops: Shader = preload("res://shaders/post_drops.gdshader")


func _ready() -> void:
	print("main scene at ", Time.get_ticks_msec(), " ms")
	_actions()
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in [alley, weather]:
		n.process_mode = Node.PROCESS_MODE_PAUSABLE
	player = Player.new()
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	player.global_position = Vector3(0.2, 0.05, 4.5)
	player.face(Vector3(0, 1.7, -20))
	hud = Hud.new()
	add_child(hud)
	hud.resume.connect(_pause.bind(false))
	hud.quality_changed.connect(set_quality)
	hud.rain_changed.connect(set_rain)
	sound = Soundscape.new()
	add_child(sound)
	sound.setup(alley.payphone_pos + Vector3(0.2, 0.4, 0), Vector3(2.1, 4.7, -15.2))
	figure = alley.build_figure()
	maze = Maze.new()
	maze.name = "Maze"
	maze.position = Vector3(400, 0, -30)      # far out of sight of the alley
	add_child(maze)
	maze.process_mode = Node.PROCESS_MODE_PAUSABLE
	maze.build(alley)
	link(alley.back_passage, maze.entry)
	for l in maze.links:
		link(l[0], l[1])
	weather.thunder.connect(func(delay):
		await get_tree().create_timer(delay).timeout
		sound.one_shot("thunder_far", -4.0, randf_range(0.9, 1.08)))

	set_quality(2)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			set_quality(int(a.get_slice("=", 1)))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots(a.trim_prefix("--shots="))
			return
		if a == "--trailer":
			_trailer()
			return
		if a.begins_with("--selftest="):
			_selftest(a.get_slice("=", 1))
			return
		if a == "--bench":
			_bench()
			return
	_title()


func _actions() -> void:
	var keys := {
		"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"run": [KEY_SHIFT], "use": [KEY_E], "flashlight": [KEY_F], "photo": [KEY_P], "pause": [KEY_ESCAPE], "fps": [KEY_F3],
	}
	for name in keys:
		InputMap.add_action(name)
		for k in keys[name]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(name, e)


# --- settings ---------------------------------------------------------------

func set_quality(q: int) -> void:
	_quality = q
	hud.quality.select(q)
	env.sdfgi_enabled = q >= 2
	env.ssil_enabled = q >= 2
	env.ssr_enabled = q >= 1
	env.ssr_max_steps = [32, 48, 96, 200][q]
	env.ssao_enabled = q >= 1
	env.ambient_light_energy = 0.9 if q >= 2 else 1.3
	var vp := get_viewport()
	vp.use_taa = false      # FSR2 brings its own; never overlap them
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if q < 2 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = [0.6, 0.77, 1.0, 1.0][q]
	vp.use_taa = q >= 2
	weather.rain.amount = [3000, 6000, 9000, 14000][q]


func set_rain(v: float) -> void:
	_rain = v
	weather.set_rain(v)
	sound.set_rain(v)


# --- title and play ---------------------------------------------------------

func _title() -> void:
	state = State.TITLE
	cine.make_current()
	sound.phone.play()
	var i := 0
	while state == State.TITLE:
		await _cine_shot(CINE[i % CINE.size()], true)
		i += 1


func _cine_shot(s: Array, skippable := false) -> void:
	cine.fov = s[5]
	hud.fade_to(0.0, 1.2)
	var t := 0.0
	while t < s[0]:
		if skippable and state != State.TITLE:
			return
		var k: float = smoothstep(0.0, 1.0, t / s[0]) * 0.5 + t / s[0] * 0.5
		var p: Vector3 = s[1].lerp(s[2], k)
		p += Vector3(sin(t * 0.7) * 0.012, sin(t * 0.93 + 1.0) * 0.009, 0)
		cine.look_at_from_position(p, s[3].lerp(s[4], k))
		if t > s[0] - 0.8 and hud.fade.color.a == 0.0:
			hud.fade_to(1.0, 0.7)
		await get_tree().process_frame
		t += get_process_delta_time()


func _start_play() -> void:
	state = State.PLAY
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await hud.fade_to(1.0, 0.5)
	hud.title.visible = false
	player.cam.make_current()
	player.enabled = true
	hud.dot.visible = true
	hud.fade_to(0.0, 1.6)
	hud.say("Someone should get that.", 3.0)


func _input(e: InputEvent) -> void:
	if state == State.TITLE:
		if (e is InputEventKey or e is InputEventMouseButton) and e.is_pressed():
			_start_play()
		return
	if state == State.SCRIPTED:
		return
	if e.is_action_pressed("pause"):
		if state == State.PHOTO:
			_photo_mode(false)
		else:
			_pause(not get_tree().paused)
	elif e.is_action_pressed("fps"):
		hud.fps.visible = not hud.fps.visible
	elif get_tree().paused:
		return
	elif e.is_action_pressed("photo") and state != State.CALL:
		_photo_mode(state != State.PHOTO)
	elif e.is_action_pressed("use") and state == State.PLAY and _can_answer():
		_call()
	elif state == State.PHOTO:
		_photo_input(e)


func _pause(on: bool) -> void:
	get_tree().paused = on
	hud.menu.visible = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _can_answer() -> bool:
	var to := alley.payphone_pos + Vector3(0.15, 0.4, 0) - player.cam.global_position
	return sound.phone.playing and to.length() < 2.0 and to.normalized().dot(-player.cam.global_basis.z) > 0.8


func _process(dt: float) -> void:
	if get_tree().paused:
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		# Drops land on the lens when you look up into the rain
		var up := clampf((-cam.global_basis.z.y - 0.4) * 2.5, 0, 1)
		var wet := up * _rain
		var want := _lens_drops if wet > 0.001 else _lens_plain
		if lens.shader != want:
			lens.shader = want
		lens.set_shader_parameter("lens_rain", wet)
	if state == State.PLAY:
		hud.prompt.text = "E   Answer" if _can_answer() else ""
		if _ring_in > 0.0:
			_ring_in -= dt
			if _ring_in <= 0.0:
				sound.phone.play()
	if state in [State.TITLE, State.PLAY]:
		_next_bolt -= dt
		if _next_bolt < 0.0 and _rain > 0.3:
			_next_bolt = randf_range(16, 38)
			weather.strike(randf_range(0.25, 0.6))


# --- the call ---------------------------------------------------------------

func _wait(sec: float) -> Signal:
	return get_tree().create_timer(sec, false).timeout


func _set_mains(v: float) -> void:
	RenderingServer.global_shader_parameter_set("mains_power", v)
	for p in get_tree().get_nodes_in_group("probes"):
		p.intensity = 0.8 * maxf(v, 0.06)
	env.sdfgi_energy = 1.2 * maxf(v, 0.25)


## Plays a caller line with its subtitle; returns when it has been said (plus `pad` seconds).
func _say(key: String, pad := 0.0) -> void:
	var sec := sound.speak(key)
	hud.say(LINES[key], sec - 0.3)
	await _wait(maxf(sec + pad, 0.1))


func _call() -> void:
	var was := state
	state = State.CALL if was == State.PLAY else was
	hud.prompt.text = ""
	player.speed_scale = 0.25      # the cord is short
	player.tether_point = alley.payphone_pos
	sound.phone.stop()
	sound.one_shot("phone_pickup", -2)
	await _wait(1.1)
	for k in ["picked_up", "dont_talk", "power"]:
		await _say(k)
		await _wait(0.4)

	# Lights die one by one, from the street towards the phone
	var mains := get_tree().get_nodes_in_group("mains")
	mains.sort_custom(func(a, b): return a.global_position.distance_to(alley.payphone_pos) > b.global_position.distance_to(alley.payphone_pos))
	for i in mains.size():
		mains[i].power = 0.0
		sound.one_shot_at("power_down", mains[i].global_position, 2.0, randf_range(0.85, 1.1))
		_set_mains(1.0 - float(i + 1) / mains.size())
		await _wait(lerpf(0.75, 0.4, float(i) / mains.size()))
	sound.neon.stop()
	create_tween().tween_property(sound.city, "volume_db", -50.0, 1.0)
	await _wait(1.4)
	alley.phone_light.power = 0.35
	sound.dread.play()
	await _say("look", -0.4)

	# One light comes back, with someone standing in front of it
	figure.show_at(Vector3(0.75, 0, -32.6), alley.payphone_pos)
	alley.mouth_light.power = 1.0
	sound.one_shot_at("power_up", alley.mouth_light.global_position, 4.0)
	await _wait(3.6)
	weather.strike(1.0)
	sound.one_shot("thunder_near", 0.0)
	await _wait(0.55)
	await _say("run")
	alley.mouth_light.power = 0.0
	figure.vanish()
	sound.one_shot("phone_hangup", -2)
	alley.phone_light.power = 1.0
	await _wait(2.6)

	# Power returns as if nothing happened
	mains.reverse()
	sound.neon.play()
	sound.city.volume_db = -17.0
	for i in mains.size():
		mains[i].power = 1.0
		sound.one_shot_at("power_up", mains[i].global_position, 0.0, randf_range(0.95, 1.1))
		_set_mains(float(i + 1) / mains.size())
		await _wait(0.16)
	player.speed_scale = 1.0
	player.tether_point = Vector3.INF
	_ring_in = 45.0
	if state == State.CALL:
		state = State.PLAY


# --- photo mode -------------------------------------------------------------

func _photo_mode(on: bool) -> void:
	state = State.PHOTO if on else State.PLAY
	player.enabled = not on
	hud.visible = not on
	if not on:
		player.cam.make_current()
		_photo.queue_free()
		return
	_photo = Camera3D.new()
	_photo.fov = player.cam.fov
	_photo.near = 0.05
	_photo.far = 160
	var attr := CameraAttributesPractical.new()
	attr.dof_blur_far_enabled = false
	attr.dof_blur_far_distance = 8.0
	attr.dof_blur_far_transition = 6.0
	attr.dof_blur_amount = 0.08
	_photo.attributes = attr
	add_child(_photo)
	_photo.global_transform = player.cam.global_transform
	_photo_rot = Vector2(_photo.rotation.x, _photo.rotation.y)
	_photo.make_current()


func _photo_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_photo_rot -= Vector2(e.relative.y, e.relative.x) * 0.0016
		_photo_rot.x = clampf(_photo_rot.x, -1.5, 1.5)
	elif e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP: _photo.fov = maxf(_photo.fov - 2, 12)
			MOUSE_BUTTON_WHEEL_DOWN: _photo.fov = minf(_photo.fov + 2, 100)
			MOUSE_BUTTON_RIGHT: _photo.attributes.dof_blur_far_enabled = not _photo.attributes.dof_blur_far_enabled
			MOUSE_BUTTON_LEFT:
				var path := "user://photo_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
				get_viewport().get_texture().get_image().save_png(path)
				print("Saved ", ProjectSettings.globalize_path(path))


## Joins two identical passages: crossing the middle of leg B in `from` (heading towards
## its C end) lands you in `to`, and crossing back in `to` returns you.
func link(from: Passage, to: Passage) -> void:
	_portals.append({"from": from, "to": to, "was": [0.0, 0.0]})


func _portal_step() -> void:
	for pr in _portals:
		var ends: Array = [pr.from, pr.to]
		for i in 2:
			var here: Passage = ends[i]
			var lp := here.global_transform.affine_inverse() * player.global_position
			var was: float = pr.was[i]
			pr.was[i] = lp.x
			if not Passage.in_b(lp):
				continue
			var crossed := (was < Passage.MID_X and lp.x >= Passage.MID_X) if i == 0 else (was > Passage.MID_X and lp.x <= Passage.MID_X)
			if crossed:
				var there: Passage = ends[1 - i]
				player.teleport(there.global_transform * here.global_transform.affine_inverse())
				# Don't let the arrival count as a crossing back
				pr.was[1 - i] = (there.global_transform.affine_inverse() * player.global_position).x
				return


func _physics_process(dt: float) -> void:
	if state in [State.PLAY, State.CALL] and not get_tree().paused:
		_portal_step()
	if state != State.PHOTO or get_tree().paused:
		return
	_photo.rotation = Vector3(_photo_rot.x, _photo_rot.y, 0)
	var i := Input.get_vector("left", "right", "forward", "back")
	var lift := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	_photo.position += (_photo.basis * Vector3(i.x, 0, i.y) + Vector3.UP * lift) * dt * (4.0 if Input.is_action_pressed("run") else 1.4)


# --- capture and tests ------------------------------------------------------

func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


func _shots(arg: String) -> void:
	state = State.SCRIPTED
	hud.visible = false
	var bits := arg.split(":")
	var only := bits[1].split(",") if bits.size() > 1 else PackedStringArray(SHOTS.keys())
	cine.make_current()
	if "passage" in only:
		alley.open_shutter()
	for k in only:
		var s: Array = SHOTS[k]
		cine.fov = s[2]
		cine.look_at_from_position(s[0], s[1])
		for i in 70:
			await get_tree().process_frame
		await _snap("%s/%s.png" % [bits[0], k])
	print("shots done, ", Engine.get_frames_per_second(), " fps")
	get_tree().quit()


## Measures render CPU time and whole-frame time from each still's viewpoint, vsync off.
## (Metal reports no GPU timings, so the frame time is the number to watch.)
func _bench() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--off="):
			for f in a.get_slice("=", 1).split(","):
				match f:
					"sdfgi": env.sdfgi_enabled = false
					"ssil": env.ssil_enabled = false
					"ssr": env.ssr_enabled = false
					"ssao": env.ssao_enabled = false
					"glow": env.glow_enabled = false
					"rain": weather.rain.visible = false; weather.splash.visible = false
					"hf": for c in weather.get_children(): if c is GPUParticlesCollisionHeightField3D: c.queue_free()
					"scatter": $Scatter.visible = false; $Scatter.process_mode = Node.PROCESS_MODE_DISABLED
					"shadows": for l in find_children("*", "Light3D", true, false): l.shadow_enabled = false
					"windows": RenderingServer.global_shader_parameter_set("mains_power", 0.0)
					"post": $Post.visible = false
					"taa": get_viewport().use_taa = false
					"half": get_viewport().scaling_3d_scale = 0.5
					"steam": for g in alley.find_children("Steam*", "GPUParticles3D", true, false): g.visible = false
	state = State.SCRIPTED
	hud.visible = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	cine.make_current()
	var total := Vector2.ZERO
	for k in SHOTS:
		var s: Array = SHOTS[k]
		cine.fov = s[2]
		cine.look_at_from_position(s[0], s[1])
		for i in 60:
			await get_tree().process_frame
		var acc := Vector2.ZERO
		var t0 := Time.get_ticks_usec()
		for i in 120:
			await get_tree().process_frame
			acc.x += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		acc = Vector2(acc.x / 120.0, (Time.get_ticks_usec() - t0) / 120000.0)
		total += acc
		print("%-6s render cpu %5.2f ms  frame %5.2f ms  %4d draws  %4d objects" % [k, acc.x, acc.y,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	total /= SHOTS.size()
	print("process %.2f ms physics %.2f ms" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000])
	print("mean   render cpu %5.2f ms  frame %5.2f ms" % [total.x, total.y])
	get_tree().quit()


## Drives the real input path: title, walk, answer, whole call, back to play.
func _selftest(dir: String) -> void:
	player.ignore_mouse = true
	_title()
	await _wait(3.0)
	await _snap(dir + "/t1_title.png")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.pressed = true
	Input.parse_input_event(key)
	await _wait(3.0)
	await _snap(dir + "/t2_play.png")
	assert(state == State.PLAY)
	Input.action_press("forward")
	Input.action_press("run")
	var guard := 0.0
	while player.global_position.z > -20.6 and guard < 15.0:
		await get_tree().physics_frame
		guard += get_physics_process_delta_time()
	Input.action_release("run")
	Input.action_release("forward")
	print("walked to ", player.global_position, " in ", snappedf(guard, 0.1), " s, ignored ", player.mouse_ignored, " mouse events")
	player.global_position.x = -1.3
	player.face(alley.payphone_pos + Vector3(0, 0.4, 0))
	await _wait(0.8)
	print("can answer: ", _can_answer())
	await _snap(dir + "/t3_prompt.png")
	var use := InputEventAction.new()
	use.action = "use"
	use.pressed = true
	Input.parse_input_event(use)
	await _wait(2.4)
	print("in call: ", state == State.CALL)
	await _snap(dir + "/t4_call.png")
	# Try to walk off towards the street with the handset
	player.face(Vector3(0.3, 1.5, -40))
	Input.action_press("forward")
	Input.action_press("run")
	await _wait(3.0)
	Input.action_release("run")
	Input.action_release("forward")
	var cord := Vector2(player.global_position.x - alley.payphone_pos.x, player.global_position.z - alley.payphone_pos.z).length()
	print("cord held: ", cord < player.tether_length + 0.05, " (", snappedf(cord, 0.01), " m from the phone)")
	while not figure.visible:
		await get_tree().process_frame
		player.face(Vector3(0.3, 1.5, -40))
	await _wait(1.6)
	await _snap(dir + "/t5_figure.png")
	while state == State.CALL:
		await get_tree().process_frame
	await _wait(1.0)
	await _snap(dir + "/t6_after.png")
	print("back in play: ", state == State.PLAY, ", lights on: ", get_tree().get_nodes_in_group("mains").all(func(p): return p.power == 1.0))
	# Run for the street and try to slip round the end of the wall
	player.global_position = Vector3(0, 0.05, -36)
	for aim in [Vector3(-12, 1.6, -41), Vector3(12, 1.6, -41), Vector3(0, 1.6, -60)]:
		player.face(aim)
		Input.action_press("forward")
		Input.action_press("run")
		await _wait(2.5)
	Input.action_release("run")
	Input.action_release("forward")
	print("kept in the alley: ", player.global_position.z > -39.6 and absf(player.global_position.x) < 3.1, " ", player.global_position)
	_pause(true)
	for i in 4:
		await get_tree().process_frame
	await _snap(dir + "/t7_menu.png")
	_pause(false)
	_photo_mode(true)
	for i in 10:
		await get_tree().process_frame
	_photo_mode(false)
	for q in 4:
		set_quality(q)
		for i in 90:
			await get_tree().process_frame
		print("quality ", q, ": ", Engine.get_frames_per_second(), " fps")
		await _snap(dir + "/q%d.png" % q)
	get_tree().quit()


func _trailer() -> void:
	state = State.SCRIPTED
	hud.title.visible = false
	cine.make_current()
	sound.phone.play()
	for i in 4:
		var s: Array = CINE[i].duplicate()
		s[0] = [6.0, 4.5, 5.0, 0.0][i]
		if s[0] > 0.0:
			await _cine_shot(s)
	# Over-the-shoulder on the phone, then the turn to the street
	cine.fov = 42
	var from := Vector3(-0.9, 1.55, -20.2)
	cine.look_at_from_position(from, Vector3(-2.85, 1.42, -21.3))
	hud.fade_to(0.0, 0.8)
	_call()
	await _wait(7.8)      # turn just before the first light goes
	var a := cine.global_basis.get_rotation_quaternion()
	var b := Basis.looking_at(Vector3(0.75, 1.5, -32.6) - from).get_rotation_quaternion()
	var tw := create_tween()
	tw.tween_method(func(k: float): cine.global_basis = Basis(a.slerp(b, k)), 0.0, 1.0, 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	while not figure.visible:
		await get_tree().process_frame
	create_tween().tween_property(cine, "fov", 24.0, 5.5).set_trans(Tween.TRANS_SINE)
	while figure.visible:
		await get_tree().process_frame
	hud.fade.color.a = 1.0
	await _wait(0.8)
	hud.title.visible = true
	hud.title.get_child(1).visible = false
	await _wait(3.0)
	get_tree().quit()
