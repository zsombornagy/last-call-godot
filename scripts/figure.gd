class_name Figure
extends Node3D
## The caller, standing in the street. It is only ever meant to be seen from a distance,
## backlit, so it will not let you look at it closely: come within `keep_away` metres, or
## put your torch on it, and it is gone.
##
## Even while it is there (`present`) it cannot be seen: it only shows while a lightning
## flash lasts, and only if you were already looking its way when the flash began. When
## the sky goes dark again it is gone, until the next one.

signal vanished

@export var keep_away := 6.0
var watch := true          # off while a scripted shot needs it to stay
var torch_proof := false   # on the phone your torch can't chase it off: it has to be seen
var walk_to := Vector3.INF # set to stalk towards a point
var walk_speed := 0.9
var present := false       # in the world, stalking; drawn only in a flash you saw it in
var weather: Weather
var reveal_cone := 0.8     # how squarely you must face it (cosine) when the bolt strikes
var _seen := false         # this flash caught you looking
var _t := 0.0
var _base := Transform3D.IDENTITY


func show_at(pos: Vector3, face: Vector3) -> void:
	global_position = pos
	var d := face - pos
	rotation.y = atan2(d.x, d.z)
	_base = transform
	present = true
	visible = false
	_seen = false
	walk_to = Vector3.INF


func vanish() -> void:
	if not present:
		return
	present = false
	visible = false
	_seen = false
	walk_to = Vector3.INF
	vanished.emit()


## A bolt has struck: you see it in the flash only if you are facing it now. Returns
## whether you did.
func glimpse() -> bool:
	var cam := get_viewport().get_camera_3d()
	if not present or cam == null:
		return false
	var to := (global_position + Vector3(0, 1.2, 0) - cam.global_position).normalized()
	_seen = to.dot(-cam.global_basis.z) > reveal_cone
	return _seen


## In the dark between flashes it closes most of the distance to `toward`, but stops
## `keep` metres short: each time the lightning comes it is nearer.
func lunge(toward: Vector3, keep: float, frac := 0.6) -> void:
	var d := toward - _base.origin
	d.y = 0
	var nd := maxf(d.length() * frac, keep)
	if nd >= d.length():
		return
	_base.origin += d.normalized() * (d.length() - nd)
	_base.basis = Basis(Vector3.UP, atan2(d.x, d.z))


func _process(dt: float) -> void:
	if not present:
		return
	var lit := weather != null and weather.lit
	if _seen and not lit:
		_seen = false
	visible = _seen and lit
	_t += dt
	if walk_to != Vector3.INF:
		var d := walk_to - global_position
		d.y = 0
		if d.length() > 0.1:
			_base.origin += d.normalized() * minf(walk_speed * dt, d.length())
			_base.basis = Basis(Vector3.UP, atan2(d.x, d.z))
	# Barely moving: a slow sway and breath, never a walk cycle you could study
	transform = _base
	rotate_object_local(Vector3.FORWARD, sin(_t * 0.6) * 0.012)
	scale = Vector3(1.0, 1.0 + sin(_t * 1.3) * 0.004, 1.0)
	if watch:
		_check()


func _check() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var to := global_position + Vector3(0, 1.2, 0) - cam.global_position
	if to.length() < keep_away:
		vanish()
		return
	# Torch on it: the light reaches it inside the cone
	for p in get_tree().get_nodes_in_group("player"):
		var torch: SpotLight3D = p.flashlight
		if torch.visible and not torch_proof:
			var l := global_position + Vector3(0, 1.2, 0) - torch.global_position
			if l.length() < torch.spot_range and l.normalized().dot(-torch.global_basis.z) > cos(deg_to_rad(torch.spot_angle * 0.8)):
				vanish()
