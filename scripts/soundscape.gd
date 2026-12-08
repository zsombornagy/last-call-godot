class_name Soundscape
extends Node
## Loops, one-shots and positional sources.

var rain: AudioStreamPlayer
var city: AudioStreamPlayer
var dread: AudioStreamPlayer
var phone: AudioStreamPlayer3D
var neon: AudioStreamPlayer3D
var line: AudioStreamPlayer


static func stream(name: String, loop := false) -> AudioStreamWAV:
	var s: AudioStreamWAV = load("res://audio/%s.wav" % name)
	if loop:
		s = s.duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	return s


func setup(phone_pos: Vector3, neon_pos: Vector3) -> void:
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, lim)
	rain = _flat("rain_loop", -13, true)
	city = _flat("city_loop", -17, true)
	dread = _flat("dread", -5, false)
	line = _flat("call_picked_up", -4, false)
	phone = _placed("phone_ring", phone_pos, -5.0, 5.0)
	neon = _placed("neon_buzz", neon_pos, -14.0, 2.0)
	rain.play()
	city.play()
	neon.play()


func _flat(name: String, db: float, loop: bool) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream(name, loop)
	p.volume_db = db
	add_child(p)
	return p


func _placed(name: String, pos: Vector3, db: float, unit: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(name, true)
	p.volume_db = db
	p.unit_size = unit
	p.attenuation_filter_cutoff_hz = 7000
	add_child(p)
	p.global_position = pos
	return p


func one_shot(name: String, db := 0.0, pitch := 1.0) -> void:
	var p := _flat(name, db, false)
	p.pitch_scale = pitch
	p.finished.connect(p.queue_free)
	p.play()


func one_shot_at(name: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(name)
	p.volume_db = db
	p.pitch_scale = pitch
	p.unit_size = 8.0
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


## Plays one of the caller's recorded lines (audio/call_<key>.wav) and returns its length.
func speak(key: String) -> float:
	line.stream = load("res://audio/call_%s.wav" % key)
	line.pitch_scale = 1.0
	line.play()
	return line.stream.get_length()


func set_rain(v: float) -> void:
	rain.volume_db = linear_to_db(maxf(v, 0.001)) - 13.0
