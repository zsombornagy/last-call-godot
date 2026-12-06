extends Control
## The loading screen: a slow slideshow of the game with a real progress bar.
##
## 1. Everything heavy (models, textures, sounds, the main scene) loads on worker threads,
##    so the slideshow keeps moving and the bar shows how much has arrived.
## 2. The main scene is built underneath this screen.
## 3. Main.warm_up() flies the camera through every viewpoint so the GPU compiles the shaders
##    it will need before you can move, rather than in stutters while you play. On a first
##    launch that is the slow part; afterwards the driver's cache makes it quick.
##
## Command-line modes (stills, trailer, tests, bench) skip all this and start directly.

const MAIN := "res://scenes/main.tscn"
const SLIDES := "res://art/loading"
const LIGHT := preload("res://fonts/BarlowCondensed-Light.ttf")
const MEDIUM := preload("res://fonts/BarlowCondensed-Medium.ttf")
const INK := Color(0.93, 0.92, 0.88)
const HOLD := 6.0           # seconds per slide
const FADE := 1.4
const LOAD_SHARE := 0.4     # of the bar: loading; the rest is shader warm-up

var _slides: Array[Texture2D] = []
var _pics: Array[TextureRect] = []
var _front := 0
var _slide := 0
var _slide_t := 0.0
var _status: Label
var _percent: Label
var _note: Label
var _fill: ColorRect
var _track: ColorRect
var _shown := 0.0           # bar position drawn, eased towards _target
var _target := 0.0
var _keep: Array[Resource] = []
var _layer: CanvasLayer
var _done := false     # hold preloads so the level build finds them cached


func _ready() -> void:
	print("boot screen at ", Time.get_ticks_msec(), " ms")
	var snaps := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--loadshots="):
			snaps = a.get_slice("=", 1)
		elif a == "--loadtimes":
			pass
		elif a.begins_with("--"):
			_direct()
			return
	_build_ui()
	if snaps != "":
		_snapshots(snaps)
	_run()


## --loadshots=DIR: save the loading screen every two seconds, to check it without watching.
func _snapshots(dir: String) -> void:
	var k := 0
	while is_inside_tree() and k < 200:
		await get_tree().create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/load_%02d.jpg" % [dir, k], 0.8)
		k += 1


## Tools and tests: no loading screen, the old way.
func _direct() -> void:
	for i in 2:
		await get_tree().process_frame
	get_tree().change_scene_to_file(MAIN)


func _build_ui() -> void:
	for f in ResourceLoader.list_directory(SLIDES):
		if f.get_extension() in ["jpg", "png", "webp"]:
			_slides.append(load(SLIDES + "/" + f))
	_slides.shuffle()
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_layer = layer
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_preset(PRESET_FULL_RECT)
	layer.add_child(back)
	for i in 2:
		var t := TextureRect.new()
		t.set_anchors_preset(PRESET_FULL_RECT)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.modulate.a = 0.0
		layer.add_child(t)
		_pics.append(t)
	# Darken the bottom so the type reads over any picture
	var shade := TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(0, 0, 0, 0))
	g.gradient.set_color(1, Color(0, 0, 0, 0.92))
	g.fill_from = Vector2(0, 0.35)
	g.fill_to = Vector2(0, 1)
	shade.texture = g
	shade.set_anchors_preset(PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.add_child(shade)

	var title := _label("LAST CALL", LIGHT, 96, layer)
	var spaced := FontVariation.new()
	spaced.base_font = LIGHT
	spaced.spacing_glyph = 10
	title.add_theme_font_override("font", spaced)
	_pin(title, Vector2(104, -316))
	_status = _label("Loading", MEDIUM, 30, layer)
	_pin(_status, Vector2(108, -186))
	_note = _label("First launch: your graphics driver is compiling every shader once. Later launches take seconds.", MEDIUM, 24, layer)
	_note.modulate.a = 0.0
	_pin(_note, Vector2(108, -108))
	_track = ColorRect.new()
	_track.color = Color(INK, 0.18)
	layer.add_child(_track)
	_fill = ColorRect.new()
	_fill.color = INK
	layer.add_child(_fill)
	_percent = _label("0%", MEDIUM, 30, layer)
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_percent.anchor_left = 1.0
	_percent.anchor_right = 1.0
	_percent.anchor_top = 1.0
	_percent.anchor_bottom = 1.0
	_percent.offset_left = -300
	_percent.offset_right = -104
	_percent.offset_top = -186
	if not _slides.is_empty():
		_show_slide(0, 0.0)


func _label(text: String, font: Font, size: int, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(l)
	return l


func _pin(c: Control, off: Vector2) -> void:
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = off.x
	c.offset_top = off.y


func _show_slide(i: int, fade: float) -> void:
	_front = 1 - _front
	var pic := _pics[_front]
	var old := _pics[1 - _front]
	pic.texture = _slides[i % _slides.size()]
	# The incoming picture goes over the outgoing one, still under the shade and the type
	pic.get_parent().move_child(old, 1)
	pic.get_parent().move_child(pic, 2)
	# Ken Burns: a slow push in, drifting a little to one side
	pic.pivot_offset = get_viewport_rect().size * Vector2(randf_range(0.35, 0.65), randf_range(0.4, 0.6))
	pic.scale = Vector2.ONE
	var tw := create_tween().set_parallel()
	tw.tween_property(pic, "modulate:a", 1.0, fade)
	tw.tween_property(pic, "scale", Vector2.ONE * 1.09, HOLD + FADE * 2.0)
	if fade > 0.0:
		tw.tween_property(old, "modulate:a", 0.0, fade).set_delay(fade * 0.5)


func _process(dt: float) -> void:
	if _slides.is_empty() or _fill == null or _done:
		return
	_slide_t += dt
	if _slide_t > HOLD:
		_slide_t = 0.0
		_slide += 1
		_show_slide(_slide, FADE)
	_shown = lerpf(_shown, _target, 1.0 - exp(-6.0 * dt))
	var vp := get_viewport_rect().size
	# Under the status line (which ends ~146 px up), above the note (from 108 px up)
	_track.position = Vector2(104, vp.y - 128)
	_track.size = Vector2(vp.x - 208, 3)
	_fill.position = _track.position
	_fill.size = Vector2(_track.size.x * _shown, 3)
	_percent.text = "%d%%" % roundi(_shown * 100.0)


func _set_progress(v: float, status := "") -> void:
	_target = maxf(_target, clampf(v, 0.0, 1.0))
	if status != "":
		_status.text = status


func _run() -> void:
	# Let the first slide reach the screen before any work starts
	for i in 3:
		await get_tree().process_frame
	var paths := _heavy_resources()
	paths.append(MAIN)
	for p in paths:
		ResourceLoader.load_threaded_request(p, "", true)
	_set_progress(0.0, "Loading the alley")
	var pending := paths.duplicate()
	while not pending.is_empty():
		var sum := 0.0
		for p in paths:
			var prog := []
			var st := ResourceLoader.load_threaded_get_status(p, prog)
			sum += 1.0 if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS else (prog[0] if prog.size() > 0 else 0.0)
			if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS and p in pending:
				pending.erase(p)
				var r := ResourceLoader.load_threaded_get(p)
				if r:
					_keep.append(r)
		_set_progress(LOAD_SHARE * 0.85 * sum / paths.size())
		await get_tree().process_frame

	print("loaded at ", Time.get_ticks_msec(), " ms")
	_set_progress(LOAD_SHARE * 0.88, "Building the streets")
	for i in 2:
		await get_tree().process_frame
	var scene: PackedScene = ResourceLoader.load(MAIN)      # finished above, so this is the cached copy
	var main: Node = scene.instantiate()
	main.set_meta("deferred_start", true)
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	_set_progress(LOAD_SHARE)
	print("built at ", Time.get_ticks_msec(), " ms")

	# Shader warm-up: a first launch is slow here, so say why
	var t0 := Time.get_ticks_msec()
	_status.text = "Preparing shaders"
	var worst := [0, Time.get_ticks_msec()]
	await main.warm_up(func(fraction: float, compiled: int):
		_set_progress(LOAD_SHARE + (1.0 - LOAD_SHARE) * fraction)
		var now := Time.get_ticks_msec()
		worst[0] = maxi(worst[0], now - worst[1])
		worst[1] = now
		if compiled > 20 and now - t0 > 2500 and _note.modulate.a == 0.0:
			create_tween().tween_property(_note, "modulate:a", 0.75, 0.8))
	if OS.get_cmdline_user_args().has("--loadtimes"):
		print("longest frame during warm-up: ", worst[0], " ms")
	_set_progress(1.0, "Ready")
	print("loading screen done at ", Time.get_ticks_msec(), " ms")
	if OS.get_cmdline_user_args().has("--loadtimes"):
		get_tree().quit()
		return
	await get_tree().create_timer(0.6).timeout
	_done = true      # no more slides: the next one would fade itself back in over the game
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 0.0, 0.8)
	for k in _layer.get_children():
		tw.tween_property(k, "modulate:a", 0.0, 0.8)
	main.begin()
	await tw.finished
	_layer.visible = false
	_keep.clear()
	if "--loadshots" in " ".join(OS.get_cmdline_user_args()):
		await get_tree().create_timer(3.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_cmdline_user_args()[0].get_slice("=", 1) + "/after.jpg", 0.8)
		get_tree().quit()
	queue_free()


## Models, textures and sounds that the level would otherwise load one by one on the main
## thread while building itself.
func _heavy_resources() -> Array:
	var out := []
	for dir in ResourceLoader.list_directory("res://assets/polyhaven/"):
		if not dir.ends_with("/"):
			continue
		var base := "res://assets/polyhaven/" + dir
		for f in ResourceLoader.list_directory(base):
			if f.get_extension() in ["gltf", "jpg", "png"]:
				out.append(base + f)
			elif f == "textures/":
				for t in ResourceLoader.list_directory(base + f):
					if t.get_extension() in ["jpg", "png"]:
						out.append(base + f + t)
	for f in ResourceLoader.list_directory("res://audio/"):
		if f.get_extension() == "wav":
			out.append("res://audio/" + f)
	return out
