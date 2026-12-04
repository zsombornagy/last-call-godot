@tool
class_name Practical
extends Node3D
## A light fixture that exists in the world: one or more Light3Ds plus whatever glows.
## Registers with the "mains" group so the blackout can take it out.

enum Flicker { NONE, FLUORESCENT, NEON, SODIUM }

@export var flicker := Flicker.NONE
@export var on_mains := true

var power := 1.0: set = set_power
var _lights: Array[Light3D] = []
var _energy: Array[float] = []
var _glow: Array[Dictionary] = []     # {mat, energy} or {geo}
var _t := 0.0
var _seed := 0.0
var _level := 1.0


func _ready() -> void:
	_seed = fposmod(global_position.x * 12.9 + global_position.z * 78.2, 10.0)
	if on_mains:
		add_to_group("mains")


func add_light(l: Light3D) -> void:
	_lights.append(l)
	_energy.append(l.light_energy)
	l.add_to_group("fog_lights")
	add_child(l, true)


func add_glow_material(m: BaseMaterial3D, colour: Color, energy: float) -> void:
	m.emission_enabled = true
	m.emission = colour
	m.emission_texture = null
	m.emission_energy_multiplier = energy
	_glow.append({"mat": m, "energy": energy})


func add_neon(g: GeometryInstance3D) -> void:
	_glow.append({"geo": g})


func set_power(v: float) -> void:
	power = v
	_apply()


func _process(dt: float) -> void:
	if flicker == Flicker.NONE:
		return
	_t += dt
	match flicker:
		Flicker.SODIUM:
			_level = 0.96 + 0.04 * sin(_t * 1.7 + _seed)
		Flicker.FLUORESCENT:
			var w := fposmod(_t + _seed, 9.0)
			_level = 1.0
			if w < 0.5:
				_level = 0.25 + 0.75 * float(hash(int(_t * 24.0)) % 100 > 45)
		Flicker.NEON:
			var w := fposmod(_t + _seed, 13.0)
			_level = 0.97 + 0.03 * sin(_t * 47.0)
			if w < 0.35 or (w > 0.9 and w < 1.05):
				_level = 0.12
	_apply()


func _apply() -> void:
	var v := power * _level
	for i in _lights.size():
		_lights[i].light_energy = _energy[i] * v
		_lights[i].visible = v > 0.002
	for g in _glow:
		if g.has("mat"):
			g.mat.emission_energy_multiplier = g.energy * v
		else:
			g.geo.set_instance_shader_parameter("power", v)
