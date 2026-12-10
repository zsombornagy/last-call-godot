class_name Hud
extends CanvasLayer
## Title card, subtitles, prompts, pause menu. Built in code; no theme files.

signal resume
signal quality_changed(level: int)
signal rain_changed(v: float)
signal volume_changed(v: float)
signal fullscreen_changed(on: bool)
signal resolution_changed(i: int)

const LIGHT := preload("res://fonts/BarlowCondensed-Light.ttf")
const MEDIUM := preload("res://fonts/BarlowCondensed-Medium.ttf")
const INK := Color(0.93, 0.92, 0.88)
## Render resolution, as a fraction of the window. Auto adjusts it to hold the frame rate.
const RESOLUTIONS := [["Auto", 0.0], ["100%", 1.0], ["85%", 0.85], ["70%", 0.7], ["50%", 0.5]]

var title: Control
var subtitle: Label
var prompt: Label
var fps: Label
var menu: Control
var fade: ColorRect
var quality: OptionButton
var resolution: OptionButton
var rain: HSlider
var volume: HSlider
var fullscreen: Button
var dot: ColorRect
var _sub_tween: Tween


func _ready() -> void:
	layer = 10
	fade = ColorRect.new()
	fade.color = Color.BLACK
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)

	title = Control.new()
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)
	var big := _label("LAST CALL", LIGHT, 148, title)
	var spaced := FontVariation.new()
	spaced.base_font = LIGHT
	spaced.spacing_glyph = 14
	big.add_theme_font_override("font", spaced)
	_pin(big, 0, 1, Vector2(104, -300))
	var hint := _label("Press any key", MEDIUM, 32, title)
	hint.modulate.a = 0.75
	_pin(hint, 0, 1, Vector2(114, -118))

	subtitle = _label("", MEDIUM, 38, self)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	subtitle.offset_top = -170
	subtitle.offset_bottom = -110
	subtitle.modulate.a = 0

	prompt = _label("", MEDIUM, 30, self)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	prompt.offset_top = -330
	prompt.offset_bottom = -290

	dot = ColorRect.new()
	dot.color = Color(INK, 0.55)
	dot.size = Vector2(4, 4)
	dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.visible = false
	add_child(dot)

	fps = _label("", MEDIUM, 24, self)
	_pin(fps, 0, 0, Vector2(28, 20))
	fps.visible = false
	_build_menu()


func _label(text: String, font: Font, size: int, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _pin(c: Control, ax: float, ay: float, off: Vector2) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = off.x
	c.offset_top = off.y


func _build_menu() -> void:
	menu = ColorRect.new()
	menu.color = Color(0.01, 0.013, 0.016, 0.78)
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.visible = false
	menu.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(menu)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 20)
	col.custom_minimum_size.x = 560
	menu.add_child(col)
	_pin(col, 0, 0.5, Vector2(112, -370))
	_label("Paused", LIGHT, 84, col)

	quality = OptionButton.new()
	for q in ["Low", "Medium", "High", "Ultra"]:
		quality.add_item(q)
	quality.item_selected.connect(func(i): quality_changed.emit(i))
	_row(col, "Graphics", quality)
	resolution = OptionButton.new()
	for r in RESOLUTIONS:
		resolution.add_item(r[0])
	resolution.item_selected.connect(func(i): resolution_changed.emit(i))
	_row(col, "Resolution", resolution)
	rain = HSlider.new()
	rain.max_value = 1.0
	rain.step = 0.05
	rain.value = 1.0
	rain.value_changed.connect(func(v): rain_changed.emit(v))
	_row(col, "Rain", rain)
	volume = HSlider.new()
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = 1.0
	volume.value_changed.connect(func(v): volume_changed.emit(v))
	_row(col, "Volume", volume)
	# A plain On / Off button: the stock switch was near invisible on the dark menu when off
	fullscreen = Button.new()
	fullscreen.toggle_mode = true
	fullscreen.alignment = HORIZONTAL_ALIGNMENT_LEFT
	fullscreen.text = "Off"
	fullscreen.toggled.connect(func(on): fullscreen.text = "On" if on else "Off"; fullscreen_changed.emit(on))
	_row(col, "Fullscreen", fullscreen)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	col.add_child(buttons)
	for b in [["Resume", func(): resume.emit()], ["Quit", func(): get_tree().quit()]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.custom_minimum_size = Vector2(170, 60)
		_style(btn)
		btn.pressed.connect(b[1])
		buttons.add_child(btn)
	var keys := _label("WASD move    Shift run    E use    F flashlight\nP photo mode    F3 frame rate    F11 fullscreen    Esc pause", MEDIUM, 26, col)
	keys.modulate.a = 0.6


func _style(c: Control) -> void:
	c.add_theme_font_override("font", MEDIUM)
	c.add_theme_font_size_override("font_size", 30)


func _row(parent: Node, text: String, c: Control) -> void:
	var h := HBoxContainer.new()
	var l := _label(text, MEDIUM, 32, h)
	l.custom_minimum_size.x = 220
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style(c)
	h.add_child(c)
	parent.add_child(h)


func say(text: String, hold: float) -> void:
	if _sub_tween:
		_sub_tween.kill()
	subtitle.text = text
	_sub_tween = create_tween()
	_sub_tween.tween_property(subtitle, "modulate:a", 1.0, 0.2)
	_sub_tween.tween_interval(hold)
	_sub_tween.tween_property(subtitle, "modulate:a", 0.0, 0.4)


func fade_to(a: float, sec: float) -> Signal:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", a, sec)
	return tw.finished


func _process(_dt: float) -> void:
	if fps.visible:
		fps.text = "%d fps   %.1f ms   %d draw calls" % [Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
