class_name Maze
extends Node3D
## Where the shutter leads: a block of back alleys that never lets you out.
##
## A grid of 6 m squares, each open (alley) or solid (building). The open squares form a
## seeded maze with a few loops. Its east and west edges are joined by a pair of passages,
## and so are its north and south edges, so running in any straight line brings you back in
## at the opposite side: the maze repeats forever. A third passage joins it to the alley.
## Solid squares wear facades from the same kit as the alley, merged into MultiMeshes so the
## whole block costs a few dozen draw calls.

const S := 6.0              # square size
const NODES := Vector2i(4, 4)
const STOREYS := 3
const SEED := 1128

var alley: Alley
var grid: Array = []        # grid[i][j] = true if open
var size := Vector2i.ZERO
var entry: Passage          # pairs with the alley's back passage
var links: Array = []       # [from, to] passage pairs that wrap the maze
var phone: Node3D
var phone_light: Practical
var phone_pos := Vector3.ZERO
var _first: Array[MeshInstance3D] = []      # the first caller's posters; every other one is his from night 2
var path_to_phone: PackedVector3Array   # walking route from the entry, for the self-test
var _rng := RandomNumberGenerator.new()
var _solid: StaticBody3D
var _ew_row := 0
var _ns_col := 0
var _entry_col := 0
var _plain: Array = []      # [centre, outward normal] of each plain ground-floor wall cell, maze-local


func build(a: Alley) -> void:
	alley = a
	_rng.seed = SEED
	size = NODES * 2 + Vector2i.ONE
	_carve()
	_solid = StaticBody3D.new()
	_solid.name = "Colliders"
	add_child(_solid)
	_ground()
	_blocks()
	_passages()
	_lamps()
	_phone()
	_story()


# --- layout -----------------------------------------------------------------

func is_open(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < size.x and j < size.y and grid[i][j]


## World centre of square (i, j), at ground level. +i is +X, +j is +Z.
func square(i: int, j: int) -> Vector3:
	return global_position + Vector3((i + 0.5) * S, 0, (j + 0.5) * S)


func _carve() -> void:
	grid = []
	for i in size.x:
		grid.append([])
		for j in size.y:
			grid[i].append(false)
	# Depth-first maze over the node squares (odd, odd)
	var stack: Array[Vector2i] = [Vector2i(1, 1)]
	grid[1][1] = true
	while not stack.is_empty():
		var c: Vector2i = stack.back()
		var next: Array[Vector2i] = []
		for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			var n: Vector2i = c + d
			if n.x > 0 and n.y > 0 and n.x < size.x - 1 and n.y < size.y - 1 and not grid[n.x][n.y]:
				next.append(n)
		if next.is_empty():
			stack.pop_back()
			continue
		var n: Vector2i = next[_rng.randi() % next.size()]
		grid[(c.x + n.x) / 2][(c.y + n.y) / 2] = true
		grid[n.x][n.y] = true
		stack.append(n)
	# A few loops, so it is a place and not a puzzle
	var tries := 0
	var added := 0
	while added < 3 and tries < 200:
		tries += 1
		var i := _rng.randi_range(1, size.x - 2)
		var j := _rng.randi_range(1, size.y - 2)
		if grid[i][j] or (i % 2) == (j % 2):
			continue
		grid[i][j] = true
		added += 1
	# Openings through the edge for the passages
	_ew_row = 2 * _rng.randi_range(0, NODES.y - 1) + 1
	_ns_col = 1
	_entry_col = size.x - 2
	grid[0][_ew_row] = true
	grid[size.x - 1][_ew_row] = true
	grid[_ns_col][0] = true
	grid[_ns_col][size.y - 1] = true
	grid[_entry_col][0] = true


# --- geometry -----------------------------------------------------------------

func _ground() -> void:
	var g := MeshInstance3D.new()
	g.name = "Ground"
	g.mesh = PlaneMesh.new()
	var span := Vector2(size) * S + Vector2(40, 40)
	g.mesh.size = span
	g.mesh.subdivide_width = 16
	g.mesh.subdivide_depth = 16
	g.position = Vector3(size.x * S * 0.5, 0, size.y * S * 0.5)
	g.material_override = alley.get_node("Ground").material_override
	add_child(g)
	_box_collider(Vector3(size.x * S * 0.5, -0.5, size.y * S * 0.5), Vector3(span.x, 1, span.y))


func _box_collider(centre: Vector3, extent: Vector3) -> void:
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = extent
	c.position = centre
	_solid.add_child(c)


func _blocks() -> void:
	var temp := Node3D.new()
	temp.name = "Facades"
	add_child(temp)
	var core := []
	for i in size.x:
		for j in size.y:
			if grid[i][j]:
				continue
			_box_collider(Vector3((i + 0.5) * S, 5, (j + 0.5) * S), Vector3(S, 10, S))
			var h := hash(Vector2i(i, j) + Vector2i(SEED, 0))
			var flats := h % 3 == 0
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if is_open(i + d.x, j + d.y):
					_face(temp, i, j, d, flats, h)
			core.append(Transform3D(Basis.IDENTITY.scaled(Vector3(S - 0.5, STOREYS * 3.0 + 0.5, S - 0.5)), Vector3((i + 0.5) * S, (STOREYS * 3.0 + 0.5) * 0.5, (j + 0.5) * S)))
	_core_multimesh(core)
	_batch(temp)
	temp.free()


## Facade on the side of solid square (i, j) that faces direction d.
func _face(parent: Node, i: int, j: int, d: Vector2i, flats: bool, h: int) -> void:
	var x0 := i * S
	var z0 := j * S
	var origin: Vector3
	var yaw: float
	if d == Vector2i(1, 0):
		origin = Vector3(x0 + S, 0, z0 + S)
		yaw = 90
	elif d == Vector2i(-1, 0):
		origin = Vector3(x0, 0, z0)
		yaw = -90
	elif d == Vector2i(0, 1):
		origin = Vector3(x0, 0, z0 + S)
		yaw = 0
	else:
		origin = Vector3(x0 + S, 0, z0)
		yaw = 180
	var k := absi(h + d.x * 7 + d.y * 13)
	var rows: Array
	if flats:
		var ground := ["wall_standard_standard_01", "wall_window_centered_double_03", "wall_door_centered_small_01", "wall_window_centered_small_03", "wall_standard_standard_01"]
		rows = [_pick(ground, k), _pick(["wall_window_centered_double_01", "wall_window_centered_small_01", "wall_window_centered_large_01"], k + 1),
			_pick(["wall_window_centered_double_02", "wall_window_centered_small_02", "wall_window_centered_large_02"], k + 2)]
	else:
		var ground := ["wall_standard_standard_01", "wall_window_centered_double_01", "wall_door_centered_small_01", "wall_standard_standard_01", "wall_door_recessed_small_01"]
		rows = [_pick(ground, k), _pick(["wall_window_centered_medium_01", "wall_window_centered_large_01", "wall_standard_standard_01"], k + 1),
			_pick(["wall_window_centered_medium_02", "wall_window_centered_large_02"], k + 2)]
	alley.facade_into(parent, Alley.FLATS if flats else Alley.FACTORY, origin, yaw, 2, rows)
	# Remember the plain brick cells at street level: the only place for posters and chalk
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), origin)
	for c in 2:
		if rows[0][c] == "wall_standard_standard_01":
			_plain.append([xf * Vector3(c * 3.0 + 1.5, 0, 0), xf.basis.z])


func _pick(options: Array, k: int) -> Array:
	return [options[k % options.size()], options[(k / 3 + 1) % options.size()]]


func _core_multimesh(xforms: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.mesh.size = Vector3.ONE
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.03, 0.03, 0.03)
	m.roughness = 1.0
	mm.mesh.surface_set_material(0, m)
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Cores"
	mi.multimesh = mm
	add_child(mi)


## Turn a tree of kit MeshInstances into one MultiMesh per (mesh, materials, 18 m chunk).
func _batch(root: Node) -> void:
	var groups := {}
	var baked := {}
	var inv := global_transform.affine_inverse()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var mats := []
		for s in mi.get_surface_override_material_count():
			mats.append(mi.get_surface_override_material(s))
		var id := str(mi.mesh.get_instance_id()) + ":" + ",".join(mats.map(func(m): return str(m.get_instance_id()) if m else "-"))
		if not baked.has(id):
			var copy: Mesh = mi.mesh.duplicate()
			for s in mats.size():
				if mats[s]:
					copy.surface_set_material(s, mats[s])
			baked[id] = copy
		var x: Transform3D = inv * mi.global_transform
		var chunk := Vector2i(floori(x.origin.x / 18.0), floori(x.origin.z / 18.0))
		var gk := id + "@" + str(chunk)
		if not groups.has(gk):
			groups[gk] = {"mesh": baked[id], "xf": []}
		groups[gk].xf.append(x)
	for gk in groups:
		var g: Dictionary = groups[gk]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g.mesh
		mm.instance_count = g.xf.size()
		for k in g.xf.size():
			mm.set_instance_transform(k, g.xf[k])
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		add_child(inst)


func _passages() -> void:
	var w := global_position
	# East-west: walk east into one, come out of the other heading east at the west edge
	var east := Basis(Vector3.UP, -PI / 2)
	var a := w + Vector3(size.x * S, 0, (_ew_row + 0.5) * S)
	var c := w + Vector3(0, 0, (_ew_row + 0.5) * S)
	var p_e := _passage(Transform3D(east, a), false, true)
	var q_w := _passage(Transform3D(east, c - east * Passage.OUT), true, false)
	links.append([p_e, q_w])
	# North-south: walk +Z into one at the far edge, come out of the near edge
	var south := Basis(Vector3.UP, PI)
	a = w + Vector3((_ns_col + 0.5) * S, 0, size.y * S)
	c = w + Vector3((_ns_col + 0.5) * S, 0, 0)
	var p_s := _passage(Transform3D(south, a), false, true)
	var q_n := _passage(Transform3D(south, c - south * Passage.OUT), true, false)
	links.append([p_s, q_n])
	# From the alley: its back passage heads +Z too, so this one comes out at the near edge
	c = w + Vector3((_entry_col + 0.5) * S, 0, 0)
	entry = _passage(Transform3D(south, c - south * Passage.OUT), true, false)
	_seal_edges()


## The open squares on the edge are where passages arrive, but a passage is far narrower
## than a square: wall up the rest of that edge, and over the passage's roof, so the only
## way on is through it.
func _seal_edges() -> void:
	var tall := STOREYS * 3.0 + 0.5
	var gap := Passage.W * 0.5 + 0.3          # half the passage, with its wall thickness
	var mat: Material = Passage._wall_mat
	for i in size.x:
		for j in size.y:
			if not grid[i][j]:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if i + d.x >= 0 and j + d.y >= 0 and i + d.x < size.x and j + d.y < size.y:
					continue
				# Edge line of this square, in maze-local space; `along` runs across it
				var mid := Vector3((i + 0.5) * S + d.x * S * 0.5, 0, (j + 0.5) * S + d.y * S * 0.5)
				var along := Vector3(absf(d.y), 0, absf(d.x))
				var out := Vector3(d.x, 0, d.y)
				var side := (S * 0.5 - gap)
				for sgn in [-1.0, 1.0]:
					_edge_slab(mid + along * sgn * (gap + side * 0.5) + out * 0.3 + Vector3(0, tall * 0.5, 0), along * side + out.abs() * 0.6 + Vector3(0, tall, 0), mat)
				# From the top of the passage's roof slab, not its underside, which it would flicker against
				var lintel := tall - Passage.H - 0.3
				_edge_slab(mid + out * 0.3 + Vector3(0, Passage.H + 0.3 + lintel * 0.5, 0), along * gap * 2.0 + out.abs() * 0.6 + Vector3(0, lintel, 0), mat)


func _edge_slab(centre: Vector3, size3: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.mesh.size = size3
	m.position = centre
	m.material_override = mat
	add_child(m)
	_box_collider(centre, size3)


func _passage(xf: Transform3D, close_a: bool, close_c: bool) -> Passage:
	var p := Passage.new()
	p.close_a = close_a
	p.close_c = close_c
	add_child(p)
	p.global_transform = xf
	return p


# --- light and story ----------------------------------------------------------

func _lamps() -> void:
	# A lamp over every few junctions, on a wall that borders it
	var n := 0
	for i in range(1, size.x, 2):
		for j in range(1, size.y, 2):
			if (i * 3 + j * 5) % 4 != 0:
				continue
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				if is_open(i + d.x, j + d.y):
					continue
				var p := square(i, j) + Vector3(d.x, 0, d.y) * (S * 0.5)
				var yaw := rad_to_deg(atan2(-d.x, -d.y))
				var warm := n % 3 != 2
				var l := alley._wall_lamp(p.x, 4.6, p.z, yaw, Alley.SODIUM if warm else Color(0.75, 0.88, 1.0), 20.0 if warm else 9.0, 11.0, alley, false)
				if n > 2:
					for s in l.find_children("*", "SpotLight3D", true, false):
						s.shadow_enabled = false
				n += 1
				break


func _phone() -> void:
	# The dead end farthest from the entry, by walking distance
	var start := Vector2i(_entry_col, 1)
	var dist := {start: 0}
	var prev := {}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x <= 0 or n.y <= 0 or n.x >= size.x - 1 or n.y >= size.y - 1:
				continue
			if is_open(n.x, n.y) and not dist.has(n):
				dist[n] = dist[c] + 1
				prev[n] = c
				queue.append(n)
	# As far from the entry as the maze goes, a dead end if one is nearly as far, so
	# finding it means a walk, not a glance down the first corridor
	var best := start
	var score := func(c: Vector2i) -> float: return dist[c] + (2.5 if _open_sides(c) == 1 else 0.0)
	for c: Vector2i in dist:
		if c.x % 2 == 1 and c.y % 2 == 1 and _open_sides(c) < 4 and score.call(c) > score.call(best):
			best = c
	# Hang it on a solid wall: opposite the way in at a dead end
	var face := Vector2i.ZERO
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if is_open(best.x + d.x, best.y + d.y) and not is_open(best.x - d.x, best.y - d.y):
			face = -d
	if face == Vector2i.ZERO:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not is_open(best.x + d.x, best.y + d.y):
				face = d
	var wall := square(best.x, best.y) + Vector3(face.x, 0, face.y) * (S * 0.5)
	var yaw := atan2(-face.x, -face.y)
	phone = alley.build_payphone(self, Transform3D(Basis(Vector3.UP, yaw), wall - global_position))
	phone_light = phone.get_node("PhoneLight")
	phone_pos = wall + Vector3(-face.x, 0, -face.y) * 0.18 + Vector3(0, 1.0, 0)
	var back := Vector3(-face.x, 0, -face.y)
	_box_collider(wall - global_position + back * 0.35 + Vector3(0, 1.2, 0), Vector3(1.2 if face.x == 0 else 0.7, 2.4, 0.7 if face.x == 0 else 1.2))
	# Route from the entry to the phone
	path_to_phone = PackedVector3Array()
	var c := best
	while c != start:
		path_to_phone.insert(0, square(c.x, c.y))
		c = prev[c]
	path_to_phone.insert(0, square(start.x, start.y))
	path_to_phone.append(phone_pos + back * 0.9)


func _open_sides(c: Vector2i) -> int:
	var k := 0
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		k += int(is_open(c.x + d.x, c.y + d.y))
	return k


## Posters and writing on the walls: more of the same faces, and the count going up. One
## to a plain stretch of brick, so nothing lands on a window or on top of something else.
func _story() -> void:
	var spots := _plain.duplicate()
	# Seeded shuffle, so the maze dresses the same every time
	for i in range(spots.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var t: Array = spots[i]
		spots[i] = spots[j]
		spots[j] = t
	var order := [0, 1, 2, 0, 3, 0, 4, 0]      # the caller most of all: the newest
	var writing := ["dont_pick_up", "comes_back", "someone", "was_here", "which_way", "tally"]
	for k in mini(14, spots.size()):
		var at: Vector3 = spots[k][0]
		var out: Vector3 = spots[k][1]
		var along := out.cross(Vector3.UP)
		var basis := Basis.looking_at(-out) * Basis(Vector3.BACK, deg_to_rad(_rng.randf_range(-3, 3)))
		if k % 2 == 0:
			var o: int = order[k / 2 % order.size()]
			var xf := Transform3D(basis, at + out * 0.03 + along * _rng.randf_range(-0.8, 0.8) + Vector3(0, _rng.randf_range(1.4, 1.7), 0))
			var m := alley.poster(self, xf, Alley.ANSWERED[o][3])
			if o == 0:
				_first.append(m)
		else:
			var xf := Transform3D(basis, at + out * 0.03 + along * _rng.randf_range(-0.15, 0.15) + Vector3(0, _rng.randf_range(1.35, 1.6), 0))
			Alley.chalk(self, xf, writing[k / 2 % writing.size()], 0.45)


func set_night(n: int) -> void:
	for i in _first.size():
		var m: StandardMaterial3D = _first[i].material_override
		var his := n >= 2 and i % 2 == 0
		m.albedo_texture = load("res://art/posters/%s.png" % ("alex_moran_street" if his else "hanna_oh_street"))
		m.albedo_color = Color(0.72, 0.72, 0.7) if his or n < 2 else Color(0.52, 0.5, 0.46)
