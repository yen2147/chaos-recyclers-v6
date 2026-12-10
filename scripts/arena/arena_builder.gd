extends RefCounted
## Builds the single shared test arena "回收站 01". Identical for all prototypes.
## Low walls/obstacles (≤1.5 m) so the isometric camera never hides anyone.

const Mat = preload("res://scripts/systems/mat.gd")
const Shapes = preload("res://scripts/systems/shapes.gd")
const HazardScript = preload("res://scripts/arena/hazard_grate.gd")

const HX := 13.0
const HZ := 10.0

const PLAYER_SPAWN := Vector3(0, 0, 6.5)
const ENEMY_SPAWNS := [
	Vector3(-11, 0, -8), Vector3(11, 0, -8), Vector3(0, 0, -8.5), Vector3(-11, 0, 1),
	Vector3(11, 0, 1), Vector3(-6, 0, -8.5), Vector3(6, 0, -8.5), Vector3(-11, 0, 7.5),
	Vector3(11, 0, 7.5), Vector3(-3, 0, -3.5), Vector3(3.5, 0, -3), Vector3(0, 0, 3.8),
]
const BARRELS := [Vector3(-4.5, 0, 2.5), Vector3(4.5, 0, -2.5), Vector3(-9, 0, -5.5), Vector3(9.5, 0, 4.5), Vector3(-2.5, 0, -7), Vector3(7, 0, -7)]
const CRATES := [Vector3(-5.5, 0, -1), Vector3(5.5, 0, 1.5), Vector3(2.5, 0, 6), Vector3(-8.5, 0, 5)]
const OBSTACLES := [
	[Vector3(-7.5, 0, -2.5), Vector3(1.4, 1.3, 1.4)],
	[Vector3(7.5, 0, 3.0), Vector3(1.4, 1.3, 1.4)],
	[Vector3(-3.5, 0, 6.5), Vector3(2.6, 0.9, 0.9)],
	[Vector3(8.5, 0, -4.0), Vector3(0.9, 0.9, 2.6)],
	[Vector3(-9.5, 0, 2.0), Vector3(0.9, 1.0, 2.2)],
]


static func build(root: Node3D) -> Dictionary:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.12, 0.1, 0.17)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.78, 0.74, 0.9)
	e.ambient_light_energy = 0.6
	env.environment = e
	root.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, 25, 0)
	sun.light_energy = 1.15
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = false
	root.add_child(sun)

	# Static scenery goes under one node so it can be merged into a handful of
	# draw calls (≈300 → ≈60; matters in browsers / on phones).
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	root.add_child(scenery)
	_floor(scenery)
	_walls(scenery)
	for o in OBSTACLES:
		_obstacle(scenery, o[0], o[1])
	_decor(scenery)
	Shapes.batch(scenery)

	var hz: Node3D = HazardScript.new()
	hz.position = Vector3(0, 0, 0)
	root.add_child(hz)

	return {
		"player_spawn": PLAYER_SPAWN,
		"enemy_spawns": ENEMY_SPAWNS,
		"barrels": BARRELS,
		"crates": CRATES,
		"hazard": hz,
	}


static func _floor(root: Node3D) -> void:
	root.add_child(Shapes.box(Vector3(HX * 2 + 2, 0.4, HZ * 2 + 2), Mat.toon(Color(0.16, 0.15, 0.2), 0.0, false), Vector3(0, -0.22, 0)))
	var a := Mat.toon(Color(0.36, 0.42, 0.44), 0.0, false)
	var b := Mat.toon(Color(0.31, 0.37, 0.4), 0.0, false)
	var tile := 2.0
	var nx := int(HX * 2 / tile)
	var nz := int(HZ * 2 / tile)
	for ix in nx:
		for iz in nz:
			var m: Material = a if (ix + iz) % 2 == 0 else b
			var p := Vector3(-HX + tile * (ix + 0.5), -0.04, -HZ + tile * (iz + 0.5))
			root.add_child(Shapes.box(Vector3(tile - 0.06, 0.08, tile - 0.06), m, p))
	# painted lane markings
	var paint := Mat.toon(Color(0.95, 0.8, 0.25), 0.0, false)
	root.add_child(Shapes.box(Vector3(0.18, 0.02, 4.0), paint, Vector3(0, 0.01, 7.5)))
	root.add_child(Shapes.box(Vector3(4.0, 0.02, 0.18), paint, Vector3(-9, 0.01, -1.5)))


static func _static_box(root: Node3D, pos: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = pos
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(size.x, 3.0, size.z)
	cs.shape = sh
	cs.position.y = 1.5
	sb.add_child(cs)
	sb.add_child(Shapes.box(size, mat, Vector3(0, size.y * 0.5, 0)))
	root.add_child(sb)
	return sb


static func _walls(root: Node3D) -> void:
	var wall := Mat.toon(Color(0.75, 0.38, 0.2), 0.0, false)
	var cap := Mat.toon(Color(0.98, 0.82, 0.2), 0.3, false)
	var t := 1.0
	var h := 0.9
	var specs := [
		[Vector3(0, 0, -HZ - t * 0.5), Vector3(HX * 2 + t * 2, h, t)],
		[Vector3(0, 0, HZ + t * 0.5), Vector3(HX * 2 + t * 2, h * 0.5, t)],
		[Vector3(-HX - t * 0.5, 0, 0), Vector3(t, h, HZ * 2)],
		[Vector3(HX + t * 0.5, 0, 0), Vector3(t, h * 0.5, HZ * 2)],
	]
	for s in specs:
		var sb := _static_box(root, s[0], s[1], wall)
		sb.add_child(Shapes.box(Vector3(s[1].x + 0.02, 0.12, s[1].z + 0.02), cap, Vector3(0, s[1].y, 0)))


static func _obstacle(root: Node3D, pos: Vector3, size: Vector3) -> void:
	var sb := _static_box(root, pos, size, Mat.toon(Color(0.45, 0.42, 0.5), 0.0, false))
	# junk details on top: tire + pipe
	sb.add_child(Shapes.cyl(0.35, 0.35, 0.25, Mat.toon(Color(0.12, 0.12, 0.14)), Vector3(size.x * 0.15, size.y + 0.12, 0)))
	var pipe := Shapes.cyl(0.12, 0.12, maxf(size.x, size.z) * 0.8, Mat.toon(Color(0.3, 0.75, 0.6)), Vector3(-size.x * 0.1, size.y + 0.1, size.z * 0.1))
	pipe.rotation = Vector3(0, 0, PI / 2) if size.x >= size.z else Vector3(PI / 2, 0, 0)
	sb.add_child(pipe)


static func _decor(root: Node3D) -> void:
	# Scrap mountains behind the far walls (screen-top), never between camera and arena.
	var cols := [Color(0.5, 0.35, 0.5), Color(0.35, 0.45, 0.55), Color(0.6, 0.45, 0.3)]
	for i in 9:
		var p := Vector3(-14 + i * 3.5, 0, -HZ - 3.0 - (i % 3) * 0.8)
		root.add_child(Shapes.cyl(0.2, 1.8 + (i % 3) * 0.4, 2.2 + (i % 2) * 1.2, Mat.toon(cols[i % 3]), p + Vector3(0, 1.1, 0), 7))
	for i in 7:
		var p := Vector3(-HX - 3.0 - (i % 2) * 0.8, 0, -9 + i * 3.0)
		root.add_child(Shapes.cyl(0.2, 1.6 + (i % 3) * 0.3, 2.0 + (i % 3) * 0.8, Mat.toon(cols[(i + 1) % 3]), p + Vector3(0, 1.0, 0), 7))
	# A crane silhouette for identity
	var crane := Mat.toon(Color(0.95, 0.7, 0.15))
	root.add_child(Shapes.box(Vector3(0.6, 7.0, 0.6), crane, Vector3(-HX - 2.5, 3.5, -HZ - 2.5)))
	var arm := Shapes.box(Vector3(9.0, 0.5, 0.5), crane, Vector3(-HX + 1.5, 7.0, -HZ - 2.5))
	root.add_child(arm)
	root.add_child(Shapes.cyl(0.05, 0.05, 3.0, Mat.toon(Color(0.2, 0.2, 0.2), 0.0, false), Vector3(-HX + 5.5, 5.5, -HZ - 2.5)))
	root.add_child(Shapes.cyl(0.7, 0.7, 0.3, Mat.toon(Color(0.3, 0.8, 1.0), 1.0), Vector3(-HX + 5.5, 4.0, -HZ - 2.5)))
