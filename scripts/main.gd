extends Node3D
## Director: title cinematic, play, the phone call, photo mode, quality settings.
##
## Command line (after `--`):
##   --shots=DIR[:name,name]   render named stills and quit
##   --trailer                 run the scripted trailer, then quit (use with --write-movie)
##   --selftest=DIR            walk to the phone, take the call, save stills, quit
##   --quality=0..3            start at a quality level
##   --night=N                 start on night N (2 and on: the second caller)
##   --docs=DIR                render the before/after pairs for the README, and quit
##   --gif                     the README's clip: lights out, then the lightning (use with --write-movie)

enum State { TITLE, PLAY, CALL, CHASE, MAZE, LAST_CALL, ENDING, PHOTO, SCRIPTED }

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
	"edge": [Vector3(400 + 6 * 7.5 - 1.5, 1.6, -30 + 6 * 1.6), Vector3(400 + 6 * 7.5, 2.4, -30.5), 70.0],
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
## The caller's lines, keyed as audio/call_<key>.wav. She sounds like someone in trouble,
## and she is: whoever holds the phone is followed by something that moves only in the dark,
## and the only way to be rid of it is to get someone else to answer. She does not ask for
## help. She tells you the other phone is the way out. Keep in step with tools/make_voice.py.
const LINES := {
	# In the alley
	"hello": "Oh, thank God. Someone picked up.",
	"stay": "Please, don't hang up. Stay on the line with me.",
	"lights": "The lights are going to go out. It always starts with the lights.",
	"look": "Look at the street. Don't let it get close.",
	"run": "Run.",
	"shutter": "The shutter behind you, it's open. Go!",
	"way_out": "There's another phone in there. Find it. It's the way out.",
	# The phone in the maze
	"found": "You found it. Okay. Just... listen to me.",
	"sorry": "I'm sorry. Someone did this to me on the twenty-eighth of November, and I've been in here ever since.",
	"posters": "Did you see the posters on the walls? Every one of them answered this phone. Someone always has to stay.",
	"yours": "I can't stay here any longer. I have to get out. It's you now.",
}
## From the second night the caller is whoever answered the night before (audio/call_b_*.wav):
## Alex Moran, who was where you are only last night. Same beats, his own words.
const LINES_NEXT := {
	"hello": "Hello? Oh God, you picked up. Okay. Okay.",
	"stay": "Don't hang up. Please. I need you on the line.",
	"lights": "Any second now the lights go out. That's how it starts.",
	"look": "Look down the street. Do you see it?",
	"run": "Go. Now.",
	"shutter": "Behind you, the shutter. Get through it.",
	"way_out": "There's a phone ringing in there. Get to it. It's the only way out.",
	"found": "You got there. Good. Just listen.",
	"sorry": "I'm sorry. Last night I was standing where you are. I can't do another night.",
	"posters": "My face is on the wall by the phone already. Yours will be up next to it tomorrow.",
	"yours": "Someone has to stay, and it's not going to be me. It's you now.",
}

const START := Transform3D(Basis.IDENTITY, Vector3(0.2, 0.05, 4.5))

var state := State.TITLE
var night := 1              # each ending hands the phone on, for as long as the game is open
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
var _ring_at := Vector3.ZERO         # the phone that is ringing now (alley or maze)
var _resume := State.PLAY            # what photo mode returns to
var _next_bolt := 14.0
var _portals: Array[Dictionary] = []
var _reveals := 0                    # times you have seen it in the lightning this night
var _tool_run := false               # a command-line mode: fixed settings, none saved
var _resolution := 0                 # index into Hud.RESOLUTIONS
var _dyn := {"t": 0.0, "frames": 0, "scale": 0.85, "calm": 0.0, "cap": 1.0, "raised": false}

const SETTINGS := "user://settings.cfg"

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
	player.global_position = START.origin
	player.face(Vector3(0, 1.7, -20))
	player.teleported.connect(_on_teleported)
	hud = Hud.new()
	add_child(hud)
	hud.resume.connect(_pause.bind(false))
	hud.quality_changed.connect(func(q): set_quality(q); _save_settings())
	hud.rain_changed.connect(func(v): set_rain(v); _save_settings())
	hud.volume_changed.connect(func(v): set_volume(v); _save_settings())
	hud.fullscreen_changed.connect(func(on): set_fullscreen(on); _save_settings())
	hud.resolution_changed.connect(func(i): set_resolution(i); _save_settings())
	sound = Soundscape.new()
	add_child(sound)
	sound.setup(alley.payphone_pos + Vector3(0.2, 0.4, 0), Vector3(2.1, 4.7, -15.2))
	figure = alley.build_figure()
	figure.vanished.connect(_on_figure_vanished)
	figure.weather = weather
	weather.add_backlight(alley.flash_backlight, 14.0)
	_ring_at = alley.payphone_pos + Vector3(0.15, 0, 0)
	maze = Maze.new()
	maze.name = "Maze"
	maze.position = Vector3(400, 0, -30)      # far out of sight of the alley
	add_child(maze)
	maze.process_mode = Node.PROCESS_MODE_PAUSABLE
	maze.build(alley)
	link(alley.back_passage, maze.entry)
	for l in maze.links:
		link(l[0], l[1])
	weather.thunder.connect(_on_thunder)

	for a in OS.get_cmdline_user_args():
		_tool_run = _tool_run or a.begins_with("--shots=") or a == "--trailer" or a.begins_with("--selftest=") or a == "--bench" \
			or a.begins_with("--docs=") or a == "--gif" or a == "--holes" or a.begins_with("--look=")
	set_quality(2)
	set_resolution(1 if _tool_run else 0)
	get_window().size_changed.connect(func(): if _resolution == 0: set_resolution(0))
	if not _tool_run:
		_load_settings()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			set_quality(int(a.get_slice("=", 1)))
		if a.begins_with("--night="):
			_set_night(maxi(int(a.get_slice("=", 1)), 1))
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
		if a.begins_with("--docs="):
			_docs(a.get_slice("=", 1))
			return
		if a == "--gif":
			_gif()
			return
		if a == "--holes":
			_holes()
			return
		if a.begins_with("--look="):
			_look(a.get_slice("=", 1))
			return
	if has_meta("deferred_start"):
		return      # the loading screen warms the shaders up, then calls begin()
	_title()


## Compile shaders behind the loading screen so first sight of each place doesn't stutter.
## `report(fraction, compiled)` is called every frame.
##
## Showing the whole alley at once asks the driver for ~200 pipelines in one frame, which
## freezes the screen for many seconds on a first launch. So everything is hidden, then
## brought back a few materials at a time, as many per frame as keeps frames short, before
## the camera visits every viewpoint to catch what the first one couldn't see.
func warm_up(report: Callable) -> void:
	state = State.SCRIPTED
	hud.visible = false
	cine.make_current()
	var views := SHOTS.keys()
	var first: Array = SHOTS[views[0]]
	cine.fov = first[2]
	cine.look_at_from_position(first[0], first[1])
	var start := _pipelines()

	# Phase 1: reveal by material
	var groups := {}
	for g: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		if not g.is_visible_in_tree():
			continue
		var key: Variant = g.material_override
		if key == null and g is MeshInstance3D and g.mesh:
			key = g.get_surface_override_material(0) if g.get_surface_override_material_count() > 0 and g.get_surface_override_material(0) else g.mesh
		elif key == null and g is MultiMeshInstance3D and g.multimesh:
			key = g.multimesh.mesh
		if key == null:
			key = g.get_class()
		if not groups.has(key):
			groups[key] = []
		groups[key].append(g)
		g.visible = false
	var keys := groups.keys()
	var shown := 0
	var batch := 1
	while shown < keys.size():
		var t0 := Time.get_ticks_msec()
		for k in range(shown, mini(shown + batch, keys.size())):
			for g in groups[keys[k]]:
				g.visible = true
		shown = mini(shown + batch, keys.size())
		await RenderingServer.frame_post_draw
		var ms := Time.get_ticks_msec() - t0
		# Grow the batch while frames are quick; back off when the driver is busy
		batch = clampi(batch * 2 if ms < 50 else (batch / 2 if ms > 150 else batch), 1, 64)
		report.call(0.6 * shown / keys.size(), _pipelines() - start)

	# Phase 2: every viewpoint, with the torch and a lightning flash for some
	for i in views.size():
		var s: Array = SHOTS[views[i]]
		cine.fov = s[2]
		cine.look_at_from_position(s[0], s[1])
		player.flashlight.visible = i % 2 == 1
		var street: bool = views[i] == "mouth"
		weather._set_flash(0.4 if i == 1 or street else 0.0)
		figure.global_position = Vector3(0.75, 0, -32.6)
		figure.visible = street      # so its first flash doesn't stall
		var last := _pipelines()
		var quiet := 0
		var frames := 0
		while quiet < 3 and frames < 300:
			await RenderingServer.frame_post_draw
			frames += 1
			var now := _pipelines()
			quiet = quiet + 1 if now == last else 0
			last = now
			report.call(0.6 + 0.4 * (i + 0.5) / views.size(), _pipelines() - start)
		if OS.get_cmdline_user_args().has("--loadtimes"):
			print("  warm %-10s %3d frames  at %d ms" % [views[i], frames, Time.get_ticks_msec()])
	report.call(1.0, _pipelines() - start)
	player.flashlight.visible = false
	weather._set_flash(0.0)
	figure.visible = false
	print("warm-up compiled ", _pipelines() - start, " pipelines, revealing ", keys.size(), " material groups")


func _pipelines() -> int:
	var n := 0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += RenderingServer.get_rendering_info(k)
	return n


## Called by the loading screen once it is done.
func begin() -> void:
	hud.visible = true
	_title()


func _actions() -> void:
	var keys := {
		"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"run": [KEY_SHIFT], "use": [KEY_E], "flashlight": [KEY_F], "photo": [KEY_P], "pause": [KEY_ESCAPE], "fps": [KEY_F3],
		"fullscreen": [KEY_F11],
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
	weather.rain.amount = [3000, 6000, 9000, 14000][q]
	# Shadow filtering is paid per pixel for every shadowed light: at 4K it adds up
	var soft: RenderingServer.ShadowQuality = [RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_HIGH, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q]
	RenderingServer.positional_soft_shadow_filter_set_quality(soft)
	RenderingServer.directional_soft_shadow_filter_set_quality(soft)
	env.glow_enabled = q >= 1
	# Room in the shadow atlas: at 4096 the payphone's wide lamp got a slot so small its
	# shadows came out in steps
	get_viewport().positional_shadow_atlas_size = 8192 if q >= 2 else 4096


func set_rain(v: float) -> void:
	_rain = v
	hud.rain.set_value_no_signal(v)
	weather.set_rain(v)
	sound.set_rain(v)


func set_volume(v: float) -> void:
	hud.volume.set_value_no_signal(v)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))


func set_fullscreen(on: bool) -> void:
	hud.fullscreen.set_pressed_no_signal(on)
	hud.fullscreen.text = "On" if on else "Off"
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


func set_resolution(i: int) -> void:
	_resolution = clampi(i, 0, Hud.RESOLUTIONS.size() - 1)
	hud.resolution.select(_resolution)
	var auto := _resolution == 0
	if auto:
		_dyn.cap = 1.0
		_dyn.calm = 0.0
		# Start at about 1080 lines inside, whatever the screen: a 4K window begins at half
		var h := maxf(float(get_window().size.y), 1.0)
		_dyn.scale = snappedf(clampf(1080.0 / h, 0.35, 1.0), 0.05)
	_apply_scale(_dyn.scale if auto else Hud.RESOLUTIONS[_resolution][1])


## Below full resolution FSR2 upscales (and brings its own anti-aliasing, so TAA goes
## off). Auto always uses FSR2, so the picture does not change character as it scales.
func _apply_scale(k: float) -> void:
	var vp := get_viewport()
	var fsr := k < 0.999 or _resolution == 0
	vp.use_taa = false      # never overlap the two
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if fsr else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = k
	vp.use_taa = not fsr


## Auto resolution. Metal reports no GPU timings, so it goes by the frame rate: below the
## target it drops a step at once; holding the target for a while, it tries a step up,
## and if that step costs frames it is not tried again for some time.
func _dynamic_resolution(dt: float) -> void:
	_dyn.t += dt
	_dyn.frames += 1
	if _dyn.t < 1.0:
		return
	var fps: float = _dyn.frames / _dyn.t
	_dyn.t = 0.0
	_dyn.frames = 0
	var hz := DisplayServer.screen_get_refresh_rate()
	var target := minf(60.0, hz if hz > 0.0 else 60.0)
	var k: float = _dyn.scale
	if fps < target * 0.9:
		if _dyn.raised:
			_dyn.cap = k - 0.05        # that step was too far
		k = maxf(k - 0.1, 0.35)
		_dyn.calm = 0.0
	else:
		_dyn.calm += 1.0
		if _dyn.calm >= 30.0:
			_dyn.cap = minf(_dyn.cap + 0.05, 1.0)     # conditions change; let it try again
			_dyn.calm = 0.0
		if _dyn.calm >= 4.0 and fps > target * 0.97 and k + 0.05 <= _dyn.cap + 0.001:
			k += 0.05
			_dyn.calm = 0.0
			_dyn.raised = true
			_dyn.scale = k
			_apply_scale(k)
			return
	_dyn.raised = false
	if not is_equal_approx(k, _dyn.scale):
		_dyn.scale = k
		_apply_scale(k)


func _save_settings() -> void:
	if _tool_run:
		return
	var c := ConfigFile.new()
	c.set_value("graphics", "quality", _quality)
	c.set_value("graphics", "resolution", _resolution)
	c.set_value("graphics", "fullscreen", hud.fullscreen.button_pressed)
	c.set_value("game", "rain", _rain)
	c.set_value("audio", "volume", hud.volume.value)
	c.save(SETTINGS)


func _load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(SETTINGS) != OK:
		return
	set_quality(clampi(c.get_value("graphics", "quality", 2), 0, 3))
	set_resolution(c.get_value("graphics", "resolution", 0))
	set_rain(clampf(c.get_value("game", "rain", 1.0), 0.0, 1.0))
	set_volume(clampf(c.get_value("audio", "volume", 1.0), 0.0, 1.0))
	if c.get_value("graphics", "fullscreen", false):
		set_fullscreen(true)


## Dresses the streets for night n: from the second night his posters are up and hers are
## older, and the caller is him.
func _set_night(n: int) -> void:
	night = n
	alley.set_night(n)
	maze.set_night(n)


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


func _input(e: InputEvent) -> void:
	# F11, Alt+Enter, or the Mac's Ctrl+Cmd+F: works anywhere, even on the title
	if e is InputEventKey and e.pressed and not e.echo and (e.is_action_pressed("fullscreen") \
			or (e.physical_keycode == KEY_ENTER and e.alt_pressed) \
			or (e.physical_keycode == KEY_F and e.ctrl_pressed and e.meta_pressed)):
		set_fullscreen(DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN)
		_save_settings()
		get_viewport().set_input_as_handled()
		return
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
	elif e.is_action_pressed("photo") and state in [State.PLAY, State.CHASE, State.MAZE, State.PHOTO]:
		_photo_mode(state != State.PHOTO)
	elif e.is_action_pressed("use") and state == State.PLAY and _can_answer():
		_call()
	elif e.is_action_pressed("use") and state == State.MAZE and _can_answer():
		_last_call()
	elif state == State.PHOTO:
		_photo_input(e)


func _pause(on: bool) -> void:
	get_tree().paused = on
	hud.menu.visible = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _can_answer() -> bool:
	var to := _ring_at + Vector3(0, 0.4, 0) - player.cam.global_position
	return sound.phone.playing and to.length() < 2.0 and to.normalized().dot(-player.cam.global_basis.z) > 0.8


func _process(dt: float) -> void:
	if get_tree().paused:
		return
	if _resolution == 0 and not _tool_run:
		_dynamic_resolution(dt)
	var cam := get_viewport().get_camera_3d()
	if cam:
		# Drops land on the lens when you look up into the rain
		var up := clampf((-cam.global_basis.z.y - 0.4) * 2.5, 0, 1)
		var wet := up * _rain
		var want := _lens_drops if wet > 0.001 else _lens_plain
		if lens.shader != want:
			lens.shader = want
		lens.set_shader_parameter("lens_rain", wet)
	if state in [State.PLAY, State.MAZE]:
		hud.prompt.text = "E   Answer" if _can_answer() else ""
		if _ring_in > 0.0:
			_ring_in -= dt
			if _ring_in <= 0.0:
				sound.phone.play()
	var stalked := figure.present and state in [State.CALL, State.CHASE]
	if state in [State.TITLE, State.PLAY, State.CHASE, State.MAZE] or stalked:
		_next_bolt -= dt
		# While it is out there the lightning is the only way to see it, so it comes often,
		# rain or not, and lingers a couple of seconds
		if _next_bolt < 0.0 and (_rain > 0.3 or stalked):
			if stalked:
				_next_bolt = randf_range(4, 7) if night >= 2 else randf_range(5, 9)
				_stalk_bolt()
			else:
				_next_bolt = randf_range(16, 38)
				weather.strike(randf_range(0.25, 0.6))


# --- the figure in the lightning ----------------------------------------------

func _on_thunder(delay: float) -> void:
	if figure.glimpse():
		# Seen: a sting on the flash itself, the first time the hardest
		_reveals += 1
		if _reveals == 1:
			sound.one_shot("stinger", 0.0)
		else:
			sound.one_shot("stinger_%d" % randi_range(2, 3), -3.0, randf_range(0.95, 1.05))
	if figure.present:
		return      # its bolts are close: the crack comes with the flash, from the caller
	await get_tree().create_timer(delay).timeout
	sound.one_shot("thunder_far", -4.0, randf_range(0.9, 1.08))


## A bolt while it is out there. In the dark before it, it has come most of the way
## towards you; on the phone it creeps in but keeps its distance, in the chase it does not.
func _stalk_bolt() -> void:
	var me := player.global_position
	var to := figure.global_position - me
	to.y = 0.0
	if state == State.CHASE and to.length() < 11.0:      # already as near as it stops
		_last_lunge()
		return
	# On the phone it creeps in a step at a time but stops short of where it would vanish
	# (you can't leave the phone); once you run it comes most of the way each time
	if state == State.CALL:
		figure.lunge(me, 7.5, 0.8)
	else:
		figure.lunge(me, 9.0 - (2.0 if night >= 2 else 0.0))
	weather.strike(randf_range(0.6, 0.85), randf_range(1.6, 2.4))
	sound.one_shot("thunder_near", -5.0, randf_range(0.9, 1.1))


## It has caught up: the next flash shows it right in front of you, whichever way you look.
func _last_lunge() -> void:
	state = State.SCRIPTED
	player.enabled = false
	var cam := player.cam
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var from := cam.global_position
	var reach := 2.3
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 3.0)
	q.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		reach = clampf(from.distance_to(hit.position) - 0.6, 1.0, 2.3)
	figure.watch = false
	figure.show_at(Vector3(from.x, player.global_position.y, from.z) + fwd * reach, player.global_position)
	_reveals = 0      # the big sting again
	weather.strike(1.0)
	sound.one_shot("thunder_near", 2.0)
	await _wait(0.8)
	figure.watch = true
	_caught()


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
	var sec := sound.speak(("b_" if night >= 2 else "") + key)
	hud.say(LINES_NEXT.get(key, LINES[key]) if night >= 2 else LINES[key], sec - 0.3)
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
	for k in ["hello", "stay", "lights"]:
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
	alley.phone_light.power = 0.18
	sound.dread.play()
	await _say("look", -0.4)

	# Someone is standing in the dark street, unseen until you look that way and the
	# lightning shows them for a moment
	figure.show_at(Vector3(0.75, 0, -32.6), alley.payphone_pos)
	figure.torch_proof = true
	await _wait(1.5)
	var held := 0.0
	var beat := randf_range(0.8, 2.2)       # staring into the dark, never knowing when
	while held < beat:
		await get_tree().process_frame
		var cam := get_viewport().get_camera_3d()
		var to := (figure.global_position + Vector3(0, 1.2, 0) - cam.global_position).normalized()
		held = held + get_process_delta_time() if to.dot(-cam.global_basis.z) > 0.9 and not get_tree().paused else 0.0
	weather.strike(1.0, 2.2)
	sound.one_shot("thunder_near", 0.0)
	_next_bolt = randf_range(5, 7)      # and again, while you are still on the line
	await _wait(0.55)
	await _say("run", -0.6)
	# The cord goes slack; behind you, the shutter goes up. Your torch only starts to
	# matter once you are off the phone and running
	player.speed_scale = 1.0
	player.tether_point = Vector3.INF
	sound.one_shot_at("shutter", Vector3(-1.5, 1.5, 9.0), 6.0)
	alley.open_shutter()
	await _say("shutter")
	await _say("way_out")
	sound.one_shot("phone_hangup", -2)
	figure.torch_proof = false
	if state == State.CALL:
		state = State.CHASE
		_next_bolt = randf_range(3, 6)
		hud.prompt.text = ""
		await _wait(1.5)
		if state == State.CHASE and not player.flashlight.visible:
			hud.say("F   Flashlight", 2.5)


## The figure has gone. In the chase that means it reached you (or your torch found it).
func _on_figure_vanished() -> void:
	if state != State.CHASE:
		return
	var near := figure.global_position.distance_to(player.global_position) < figure.keep_away + 1.0
	if near:
		_caught()
		return
	# Your torch found it. That buys you a few seconds, once: it is back further down the
	# street, the lightning keeps coming, and this time the light doesn't move it
	figure.torch_proof = true
	await _wait(randf_range(2.5, 4.0))
	if state != State.CHASE or figure.present:
		return
	var z := clampf(player.global_position.z - 15.0, -36.0, -6.0)
	figure.show_at(Vector3(0.75, 0, z), player.global_position)
	_next_bolt = randf_range(1.5, 3.0)


## It caught you: black, and the night starts over.
func _caught() -> void:
	state = State.SCRIPTED
	player.enabled = false
	hud.fade.color.a = 1.0
	sound.one_shot("thunder_near", 2.0, 0.8)
	sound.dread.stop()
	await _wait(2.5)
	_reset_alley()
	player.global_transform = START
	player.face(Vector3(0, 1.7, -20))
	player.enabled = true
	state = State.PLAY
	hud.fade_to(0.0, 2.0)
	await _wait(1.5)
	sound.phone.play()


## Back to how the night began: power on, shutter down, figure gone, phone on the wall.
func _reset_alley() -> void:
	figure.torch_proof = false
	alley.phone_light.power = 1.0
	figure.watch = false
	figure.vanish()
	figure.watch = true
	_reveals = 0
	alley.mouth_light.power = 0.0
	alley.close_shutter()
	var mains := get_tree().get_nodes_in_group("mains")
	for m in mains:
		m.power = 1.0
	_set_mains(1.0)
	sound.neon.play()
	sound.city.volume_db = -17.0
	sound.phone.global_position = alley.payphone_pos + Vector3(0.2, 0.4, 0)
	_ring_at = alley.payphone_pos + Vector3(0.15, 0, 0)


func _on_teleported(_by: Transform3D) -> void:
	var in_maze := player.global_position.x > 200.0
	if in_maze and state in [State.CHASE, State.PLAY]:
		_enter_maze()
	elif not in_maze and state == State.MAZE:
		state = State.PLAY      # wandered back to the alley; the maze phone keeps ringing


## Through the passage. Behind you the alley quietly puts itself back; ahead, a phone rings.
func _enter_maze() -> void:
	var first := state == State.CHASE
	state = State.MAZE
	if first:
		_reset_alley()
		sound.phone.stop()
	_ring_at = maze.phone_pos
	sound.phone.global_position = maze.phone_pos + Vector3(0, 0.4, 0)
	sound.phone.unit_size = 9.0
	await _wait(2.0)
	if state == State.MAZE:
		sound.phone.play()


## The phone at the end of the maze, and the end of the night.
func _last_call() -> void:
	state = State.LAST_CALL
	hud.prompt.text = ""
	player.speed_scale = 0.25
	player.tether_point = maze.phone_pos
	sound.phone.stop()
	sound.one_shot("phone_pickup", -2)
	await _wait(1.1)
	# The maze goes dark lamp by lamp while he talks
	var lamps := get_tree().get_nodes_in_group("fog_lights").filter(func(l): return l.global_position.x > 200.0 and l.get_parent() is Practical and l.get_parent() != maze.phone_light)
	var keys := ["found", "sorry", "posters", "yours"]
	for i in keys.size():
		await _say(keys[i], 1.2 if i == 0 else 0.6)      # a breath after "You found it": the voice changes
		if i >= 1 and not lamps.is_empty():
			var l: Light3D = lamps.pop_back()
			l.get_parent().power = 0.0
			sound.one_shot_at("power_down", l.global_position, 0.0, randf_range(0.85, 1.0))
	sound.one_shot("phone_hangup", -2)
	maze.phone_light.power = 0.0
	sound.dread.play()
	await _wait(3.0)
	# And then, of course
	sound.phone.play()
	await _wait(2.6)
	_ending()


func _ending() -> void:
	state = State.ENDING
	player.enabled = false
	await hud.fade_to(1.0, 2.5)
	sound.phone.stop()
	hud.dot.visible = false
	hud.title.visible = true
	hud.title.get_child(1).text = "Thank you for playing"
	night += 1
	_save_settings()
	await _wait(7.0)
	_new_night()


## The night again, from the title. Put back in place rather than reloading the scene,
## which would rebuild the whole street and leave the window grey for seconds.
func _new_night() -> void:
	_set_night(night)
	_reset_alley()
	for p in maze.find_children("*", "Practical", true, false):
		p.power = 1.0
	sound.dread.stop()
	sound.phone.stop()
	sound.phone.unit_size = 5.0
	player.tether_point = Vector3.INF
	player.speed_scale = 1.0
	player.enabled = false
	player.global_transform = START
	player.face(Vector3(0, 1.7, -20))
	_ring_in = 0.0
	_next_bolt = 14.0
	hud.prompt.text = ""
	hud.title.get_child(1).text = "Press any key"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_title()


# --- photo mode -------------------------------------------------------------

func _photo_mode(on: bool) -> void:
	if on:
		_resume = state
	state = State.PHOTO if on else _resume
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
	if state in [State.PLAY, State.CALL, State.CHASE, State.MAZE] and not get_tree().paused:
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
	# As a player would: torch on, pointed down the street, for the whole call and chase
	player.flashlight.visible = true
	var torched := [0]
	var count_torched := func() -> void:
		if state == State.CHASE and figure.global_position.distance_to(player.global_position) > figure.keep_away + 1.0:
			torched[0] += 1
	figure.vanished.connect(count_torched)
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
	await get_tree().process_frame
	await _snap(dir + "/t5_figure.png")
	# Each flash while you're still on the phone shows it a little nearer
	var on_call := []
	var shown := true
	while state == State.CALL:
		await get_tree().process_frame
		player.face(figure.global_position + Vector3(0, 1.5, 0))
		if figure.visible and not shown:
			on_call.append(snappedf(figure.global_position.distance_to(player.global_position), 0.1))
		shown = figure.visible
	print("on the phone it was seen at: ", on_call, " m (and it's still there: ", figure.present, ")")
	await _wait(1.0)
	await _snap(dir + "/t6_after.png")
	print("chased: ", state == State.CHASE, ", shutter open: ", alley._shutter_body.get_child(0).disabled)
	# Stand and let it come
	player.global_position = Vector3(0.5, 0.05, -12)
	player.face(figure.global_position + Vector3(0, 1.5, 0))
	guard = 0.0
	var sightings := 0
	var was_seen := false
	while state in [State.CHASE, State.SCRIPTED] and guard < 30.0 and hud.fade.color.a < 1.0:
		await get_tree().process_frame
		guard += get_process_delta_time()
		if figure.visible and not was_seen:
			sightings += 1
			print("seen it ", snappedf(figure.global_position.distance_to(player.global_position), 0.1), " m away at ", snappedf(guard, 0.1), " s")
			await _snap(dir + "/t6_closer_%d.png" % sightings)
		was_seen = figure.visible
	figure.vanished.disconnect(count_torched)
	print("torch drove it off ", torched[0], " time(s), then it came anyway (", sightings, " sightings)")
	while state != State.PLAY:
		await get_tree().process_frame
	await _wait(2.0)
	player.flashlight.visible = false
	print("caught and reset: ", player.global_position.distance_to(START.origin) < 0.5, ", ringing again: ", sound.phone.playing)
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
	set_quality(2)
	await _selftest_maze(dir)
	get_tree().quit()


## Walk the route `points` (world, ground level) by steering the real controls.
func _walk(points: PackedVector3Array, run := true, limit := 60.0) -> bool:
	var t := 0.0
	Input.action_press("forward")
	if run:
		Input.action_press("run")
	for p in points:
		var start := player.global_position
		while Vector2(player.global_position.x - p.x, player.global_position.z - p.z).length() > 0.35 and t < limit:
			player.face(Vector3(p.x, player.cam.global_position.y, p.z))
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			# A portal jump moves us on: re-aim from wherever we came out
			if player.global_position.distance_to(start) > 30.0:
				break
	Input.action_release("forward")
	Input.action_release("run")
	return t < limit


func _selftest_maze(dir: String) -> void:
	# Through the shutter into the passage, and out in the maze
	alley.open_shutter()
	await _wait(2.6)
	player.global_position = Vector3(-1.5, 0.05, 7.0)
	var bp := alley.back_passage.global_transform
	await _walk(PackedVector3Array([bp * Vector3(0, 0, -1.5), bp * Vector3(0, 0, -3.9), bp * Vector3(Passage.OFFSET, 0, -3.9)]))
	print("in the maze: ", state == State.MAZE, " at ", player.global_position)
	var ep := maze.entry.global_transform
	await _walk(PackedVector3Array([ep * Vector3(Passage.OFFSET, 0, -6.0), ep * (Passage.OUT + Vector3(0, 0, -1.0))]))
	await _wait(0.5)
	await _snap(dir + "/m1_maze.png")
	# Run east out of the maze: we should come back in at the west edge
	var row := maze._ew_row
	player.global_position = maze.square(maze.size.x - 2, row) + Vector3(0, 0.05, 0)
	var x0 := player.global_position.x
	var far := maze.square(maze.size.x - 1, row) + Vector3(maze.S * 0.5 + 1.5, 0, 0)
	var pe: Passage = maze.links[0][0]
	await _walk(PackedVector3Array([far, pe.global_transform * Vector3(0, 0, -3.9), pe.global_transform * Vector3(Passage.OFFSET, 0, -3.9)]))
	var qw: Passage = maze.links[0][1]
	await _walk(PackedVector3Array([qw.global_transform * Vector3(Passage.OFFSET, 0, -6.0), maze.square(1, row)]))
	print("wrapped east to west: ", player.global_position.x < x0 - 30.0, " (", snappedf(x0, 0.1), " -> ", snappedf(player.global_position.x, 0.1), ")")
	await _snap(dir + "/m2_wrapped.png")
	# Back to the way in, then walk to the ringing phone
	player.global_position = maze.path_to_phone[0] + Vector3(0, 0.05, 0)
	var ok := await _walk(maze.path_to_phone)
	player.face(maze.phone_pos + Vector3(0, 0.4, 0))
	await _wait(0.6)
	print("reached the maze phone: ", ok, ", ringing: ", sound.phone.playing, ", can answer: ", _can_answer())
	await _snap(dir + "/m3_phone.png")
	var use := InputEventAction.new()
	use.action = "use"
	use.pressed = true
	Input.parse_input_event(use)
	await _wait(1.0)
	print("last call: ", state == State.LAST_CALL)
	while state != State.ENDING:
		await get_tree().process_frame
	await _wait(3.5)
	await _snap(dir + "/m4_end.png")
	print("ending: ", hud.title.visible)
	# And the night begins again, without a reload
	var t0 := Time.get_ticks_msec()
	while state != State.TITLE and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame
	await _wait(2.0)
	await _snap(dir + "/m5_again.png")
	print("back at the title: ", state == State.TITLE, ", ringing: ", sound.phone.playing, ", player at start: ", player.global_position.distance_to(START.origin) < 0.5)
	var his: Texture2D = alley._first[1].material_override.albedo_texture
	var lines_ok := LINES.keys().all(func(k): return ResourceLoader.exists("res://audio/call_%s.wav" % k) and ResourceLoader.exists("res://audio/call_b_%s.wav" % k))
	print("night ", night, ": his poster up: ", his.resource_path.contains("alex_moran"), ", both callers' lines present: ", lines_ok)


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
	while not figure.present:
		await get_tree().process_frame
	create_tween().tween_property(cine, "fov", 24.0, 5.5).set_trans(Tween.TRANS_SINE)
	await _wait(4.7)
	# "Run." Cut to the shutter behind, rolling up on the lit passage
	cine.fov = 44
	cine.look_at_from_position(Vector3(1.4, 1.25, 0.5), Vector3(-1.5, 1.4, 9.0))
	var push := create_tween()
	push.tween_method(func(k: float): cine.look_at_from_position(Vector3(1.4, 1.25, 0.5).lerp(Vector3(0.6, 1.3, 3.0), k), Vector3(-1.5, 1.4, 9.0)), 0.0, 1.0, 3.6)
	await _wait(3.6)
	# And where it leads
	hud.fade.color.a = 1.0
	_reset_alley()
	var route := maze.path_to_phone
	var eye := Vector3(0, 1.6, 0)
	cine.fov = 58
	hud.fade_to(0.0, 0.6)
	var walk := create_tween()
	walk.tween_method(func(k: float): cine.look_at_from_position(route[0].lerp(route[1], k) + eye, route[2] + eye + Vector3(0, 0.3, 0)), 0.0, 1.0, 5.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _wait(4.4)
	await hud.fade_to(1.0, 0.6)
	await _wait(0.6)
	hud.title.visible = true
	hud.title.get_child(1).visible = false
	await _wait(3.0)
	get_tree().quit()


## Before/after pairs for the README's "How it works": each feature off, then on, from
## the same viewpoint. tools/make_docs.py puts them side by side.
func _docs(dir: String) -> void:
	state = State.SCRIPTED
	hud.visible = false
	cine.make_current()
	var view := func(k: String) -> void:
		var v: Array = SHOTS[k]
		cine.fov = v[2]
		cine.look_at_from_position(v[0], v[1])
	var settle := func() -> void:
		for i in 90:
			await get_tree().process_frame
	var pairs := [
		["scatter", "neon", func(on: bool): $Scatter.visible = on],
		["wet", "hero", func(on: bool): weather.set_wetness(1.0 if on else 0.0); set_rain(1.0 if on else 0.0)],
		["ssr", "puddles", func(on: bool): env.ssr_enabled = on],
		["gi", "yard", func(on: bool): env.sdfgi_enabled = on; env.ssil_enabled = on],
	]
	for p in pairs:
		if p[1] == "puddles":
			cine.fov = 55
			cine.look_at_from_position(Vector3(-0.6, 0.35, -8.0), Vector3(1.5, 1.2, -17.5))
		else:
			view.call(p[1])
		for on in [false, true]:
			p[2].call(on)
			await settle.call()
			await _snap("%s/%s_%s.png" % [dir, p[0], "on" if on else "off"])
	# The rooms behind the windows, from two places: the depth shifts like a real room
	for i in 2:
		cine.fov = 28
		cine.look_at_from_position(Vector3(-1.8, 1.8, -5.5 + i * 7.0), Vector3(3.0, 4.4, -2.0))
		await settle.call()
		await _snap("%s/rooms_%d.png" % [dir, i])
	# The maze from above, with the passages that wrap it
	var top := Camera3D.new()
	top.projection = Camera3D.PROJECTION_ORTHOGONAL
	top.size = 80
	top.far = 200
	add_child(top)
	top.look_at_from_position(maze.global_position + Vector3(27, 90, 27), maze.global_position + Vector3(27, 0, 27), Vector3.FORWARD)
	top.make_current()
	set_rain(0.0)
	weather.set_wetness(0.0)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-70, 30, 0)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	add_child(sun)
	await settle.call()
	await _snap("%s/maze_top.png" % dir)
	get_tree().quit()


## The README's clip: down the alley as the lights die one by one from the street end,
## then a long flash of lightning, and someone standing there. Record with --write-movie.
func _gif() -> void:
	state = State.SCRIPTED
	hud.visible = false
	cine.make_current()
	cine.fov = 46
	var from := Vector3(0.4, 1.6, -17.0)
	var at := Vector3(0.6, 1.9, -40.0)
	create_tween().tween_method(func(k: float): cine.look_at_from_position(from + Vector3(0, 0, -3.0) * k, at), 0.0, 1.0, 11.0)
	await _wait(1.2)
	var mains := get_tree().get_nodes_in_group("mains")
	mains.sort_custom(func(a, b): return a.global_position.distance_to(alley.payphone_pos) > b.global_position.distance_to(alley.payphone_pos))
	for i in mains.size():
		mains[i].power = 0.0
		_set_mains(1.0 - float(i + 1) / mains.size())
		await _wait(lerpf(0.6, 0.35, float(i) / mains.size()))
	await _wait(1.6)
	figure.show_at(Vector3(0.75, 0, -32.6), from)
	figure.watch = false
	weather.strike(1.0, 2.2)
	figure.glimpse()
	await _wait(4.0)
	get_tree().quit()


## Walks the whole level on a 0.3 m grid from the start, as a 0.3 m sphere at chest
## height, and reports every reachable place with no floor under it.
func _holes() -> void:
	for i in 10:
		await get_tree().physics_frame
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.collision_layer = 0
	alley.open_shutter()
	for i in 200:
		await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var ball := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.3
	ball.shape = sph
	var STEP := 0.3
	var floor_at := func(x: float, z: float, y: float) -> float:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, y + 0.6, z), Vector3(x, y - 3.0, z))
		var h := space.intersect_ray(q)
		return h.position.y if h else -INF
	var passages: Array[Passage] = []
	for pr in _portals:
		passages.append_array([pr.from, pr.to])
	var free := func(p: Vector3) -> bool:
		# Each passage's midline is a wall here: crossing it is a portal jump in play
		for ps in passages:
			var lp: Vector3 = ps.global_transform.affine_inverse() * p
			if Passage.in_b(lp) and absf(lp.x - Passage.MID_X) < 0.25:
				return false
		ball.transform = Transform3D(Basis.IDENTITY, p)
		return space.intersect_shape(ball, 1).is_empty()
	var o := START.origin
	var seen := {}
	# Every passage too: a portal jump carries you into its twin, which a walk can't follow
	var seeds: Array[Vector3] = [o]
	for pr in _portals:      # you arrive in `to` on its C side of the middle
		seeds.append(pr.to.global_transform * Vector3(Passage.MID_X + 0.6, 0, -Passage.LEG - Passage.W * 0.5))
	var todo := []
	for sd in seeds:
		var k0 := Vector2i(roundi((sd.x - o.x) / STEP), roundi((sd.z - o.z) / STEP))
		seen[k0] = true
		todo.append([k0.x, k0.y, floor_at.call(o.x + k0.x * STEP, o.z + k0.y * STEP, sd.y + 0.5)])
	print("seeds: ", seeds)
	var holes := []
	var n := 0
	while not todo.is_empty() and n < 400000:
		var c: Array = todo.pop_back()
		n += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var k: Vector2i = Vector2i(c[0], c[1]) + d
			if seen.has(k):
				continue
			var x: float = o.x + k.x * STEP
			var z: float = o.z + k.y * STEP
			if not free.call(Vector3(x, c[2] + 1.0, z)):
				continue
			seen[k] = Vector2i(c[0], c[1])
			var fy: float = floor_at.call(x, z, c[2])
			if fy == -INF or fy < c[2] - 1.5:
				holes.append(Vector3(x, c[2], z))
				continue
			todo.append([k.x, k.y, fy])
	var lo := Vector2i(9999, 9999)
	var hi := -lo
	for k in seen:
		lo = Vector2i(mini(lo.x, k.x), mini(lo.y, k.y))
		hi = Vector2i(maxi(hi.x, k.x), maxi(hi.y, k.y))
	print("reached x %.1f..%.1f  z %.1f..%.1f" % [o.x + lo.x * STEP, o.x + hi.x * STEP, o.z + lo.y * STEP, o.z + hi.y * STEP])
	print("holes: visited %d cells, %d holes" % [n, holes.size()])
	# Where the walk first got out: the reachable cell nearest to each run of holes
	var shown := {}
	for h in holes:
		var key := Vector2i(int(h.x / 6.0), int(h.z / 6.0))
		if shown.has(key):
			continue
		shown[key] = true
	print("hole areas (6 m cells): ", shown.keys().slice(0, 40))
	print("maze at ", maze.global_position, " size ", maze.get("N") if maze.get("N") != null else "?")
	if not holes.is_empty():
		var h: Vector3 = holes[0]
		var k := Vector2i(roundi((h.x - o.x) / STEP), roundi((h.z - o.z) / STEP))
		var path := []
		var guard := 0
		while seen.get(k) is Vector2i and guard < 5000:
			path.append(Vector2(o.x + k.x * STEP, o.z + k.y * STEP).snappedf(0.1))
			k = seen[k]
			guard += 1
		path.reverse()
		# The step where it left the maze's footprint
		var mz: Vector3 = maze.global_position
		var ext: Vector2 = Vector2(maze.size) * Maze.S
		for i in path.size():
			var q: Vector2 = path[i]
			var in_passage := false
			for ps in passages:
				var lp: Vector3 = ps.global_transform.affine_inverse() * Vector3(q.x, 0, q.y)
				in_passage = in_passage or (lp.x > -1.3 and lp.x < Passage.OFFSET + 1.3 and lp.z < 0.3 and lp.z > Passage.OUT.z - 0.3)
			if not in_passage and (q.x < mz.x or q.y < mz.z or q.x > mz.x + ext.x or q.y > mz.z + ext.y):
				print("left the maze at ", q, " from ", path.slice(maxi(i - 8, 0), i))
				break
	for pr in _portals:
		print("portal from ", pr.from.global_position.snappedf(0.1), " rot ", pr.from.global_rotation_degrees.y, "  to ", pr.to.global_position.snappedf(0.1), " rot ", pr.to.global_rotation_degrees.y, " close_a/c ", [pr.to.close_a, pr.to.close_c])
	get_tree().quit()


## Debug: --look=DIR;name,x,y,z,tx,ty,tz[,lit];... renders each view (lit: with a flat work
## light, to see into the dark) and, for each, the frame-to-frame change over 12 frames.
func _look(arg: String) -> void:
	var parts := arg.split(";")
	var dir := parts[0]
	state = State.SCRIPTED
	hud.visible = false
	cine.make_current()
	for pa: Passage in find_children("*", "Passage", true, false):
		print("passage ", pa.name, " A ", pa.global_position, " C ", pa.to_global(Passage.OUT), " closed ", pa.close_a, pa.close_c)
	var work := DirectionalLight3D.new()
	work.rotation_degrees = Vector3(-60, 30, 0)
	work.light_energy = 0.0
	add_child(work)
	for p in parts.slice(1):
		var v := p.split(",")
		cine.fov = 70
		cine.look_at_from_position(Vector3(float(v[1]), float(v[2]), float(v[3])), Vector3(float(v[4]), float(v[5]), float(v[6])))
		work.light_energy = 1.2 if v.size() > 7 else 0.0
		# "fig…": the figure stands at the target, held in a lightning flash
		var fig := v[0].begins_with("fig")
		if fig:
			figure.watch = false
			figure.show_at(Vector3(float(v[4]), 0, float(v[6])), Vector3(float(v[1]), 0, float(v[3])))
			figure.present = false
			figure.visible = true
			cine.look_at_from_position(Vector3(float(v[1]), float(v[2]), float(v[3])), Vector3(float(v[4]), 1.4, float(v[6])))
		weather._set_flash(0.85 if fig else 0.0)
		figure.visible = fig
		if fig:      # as in play: it only shows once the power is out
			for m in get_tree().get_nodes_in_group("mains"):
				m.power = 0.0
			_set_mains(0.0)
			alley.phone_light.power = 0.18
		figure.get_node("Haze").visible = not v[0].contains("nohaze")
		env.glow_enabled = not v[0].contains("noglow")
		hud.visible = v[0].begins_with("menu")
		hud.menu.visible = hud.visible
		$Post.visible = not v[0].contains("nopost") if has_node("Post") else true
		for i in 60:
			await get_tree().process_frame
		var prev: Image = null
		var diff := Image.create(get_viewport().size.x, get_viewport().size.y, false, Image.FORMAT_L8)
		for f in 12:
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			if prev:
				for y in range(0, im.get_height(), 2):
					for x in range(0, im.get_width(), 2):
						var d := absf(im.get_pixel(x, y).get_luminance() - prev.get_pixel(x, y).get_luminance())
						if d > diff.get_pixel(x, y).r:
							diff.set_pixel(x, y, Color(d * 4.0, d * 4.0, d * 4.0))
			prev = im
		prev.save_png("%s/%s.png" % [dir, v[0]])
		diff.save_png("%s/%s_flicker.png" % [dir, v[0]])
	get_tree().quit()
