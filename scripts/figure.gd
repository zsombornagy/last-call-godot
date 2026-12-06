class_name Figure
extends Node3D
## The caller, standing in the street. It is only ever meant to be seen from a distance,
## backlit, so it will not let you look at it closely: come within `keep_away` metres, or
## put your torch on it, and it is gone.

signal vanished

@export var keep_away := 6.0
var watch := true          # off while a scripted shot needs it to stay
var walk_to := Vector3.INF # set to stalk towards a point
var walk_speed := 0.9
var _t := 0.0
var _base := Transform3D.IDENTITY


func show_at(pos: Vector3, face: Vector3) -> void:
	global_position = pos
	var d := face - pos
	rotation.y = atan2(d.x, d.z)
	_base = transform
	visible = true
	walk_to = Vector3.INF


func vanish() -> void:
	if not visible:
		return
	visible = false
	walk_to = Vector3.INF
	vanished.emit()


func _process(dt: float) -> void:
	if not visible:
		return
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
		if torch.visible:
			var l := global_position + Vector3(0, 1.2, 0) - torch.global_position
			if l.length() < torch.spot_range and l.normalized().dot(-torch.global_basis.z) > cos(deg_to_rad(torch.spot_angle * 0.8)):
				vanish()
