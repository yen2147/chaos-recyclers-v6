extends Node3D
## Prototype B bombs.
##  normal: tossed to a target point, sits armed until remote detonation (or 10 s).
##          Can be kicked with a melee hit. Shows its blast radius on the ground.
##  sticky: thrown straight, sticks to the first enemy (or lands), fixed 1.5 s fuse.

const Mat = preload("res://scripts/systems/mat.gd")
const Shapes = preload("res://scripts/systems/shapes.gd")
const FX = preload("res://scripts/combat/fx.gd")
const Combat = preload("res://scripts/combat/combat.gd")

const AUTO_LIFE := 10.0

var owner_player: Node3D = null
var kind := "normal"
var state := "fly"          # fly | armed | stuck | exploded
var from := Vector3.ZERO
var to := Vector3.ZERO
var fly_t := 0.0
var fly_dur := 0.26
var vel := Vector3.ZERO
var travelled := 0.0
var stuck_to: Node3D = null
var fuse := -1.0
var life := 0.0
var radius := 2.8
var damage := 34.0
var chain_depth := 0
var source: Node = null

var _body: Node3D
var _light: MeshInstance3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _label: Label3D


func setup_normal(p: Node3D, f: Vector3, t: Vector3) -> void:
	owner_player = p
	source = p
	kind = "normal"
	from = f
	to = t
	radius = 2.8
	damage = 34.0


func setup_sticky(p: Node3D, f: Vector3, dir: Vector3) -> void:
	owner_player = p
	source = p
	kind = "sticky"
	from = f
	vel = Combat.flat(dir).normalized() * 17.0
	radius = 2.3
	damage = 30.0


func _ready() -> void:
	add_to_group("bombs")
	position = Vector3(from.x, 0.9, from.z)
	_body = Node3D.new()
	add_child(_body)
	var col := Color(0.15, 0.13, 0.18) if kind == "normal" else Color(0.3, 0.85, 0.35)
	_body.add_child(Shapes.sphere(0.28, Mat.toon(col), Vector3(0, 0.28, 0)))
	_body.add_child(Shapes.cyl(0.29, 0.29, 0.08, Mat.toon(Color(1.0, 0.6, 0.1), 0.5, false), Vector3(0, 0.28, 0)))
	_light = Shapes.sphere(0.09, Mat.toon(Color(1.0, 0.2, 0.15), 3.0, false), Vector3(0, 0.6, 0))
	_body.add_child(_light)
	_ring_mat = Mat.flat(Color(1.0, 0.55, 0.1, 0.0), true)
	_ring = Shapes.ring(radius - 0.08, radius, _ring_mat)
	add_child(_ring)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 40
	_label.outline_size = 8
	_label.pixel_size = 0.01
	_label.position = Vector3(0, 1.1, 0)
	_label.modulate = Color(1, 0.9, 0.4)
	_label.visible = false
	add_child(_label)


func _physics_process(delta: float) -> void:
	if state == "exploded":
		return
	life += delta
	match state:
		"fly":
			if kind == "normal":
				fly_t += delta
				var k := minf(1.0, fly_t / fly_dur)
				global_position = from.lerp(to, k) + Vector3(0, sin(k * PI) * 1.4, 0)
				if k >= 1.0:
					global_position = Vector3(to.x, 0, to.z)
					state = "armed"
					Sfx.play("bomb_beep", -8.0, 1.4)
					FX.burst(get_parent(), global_position + Vector3(0, 0.1, 0), Color(0.7, 0.65, 0.6), 5, 2.0, 0.1, 0.25)
			else:
				_fly_sticky(delta)
		"armed":
			if vel.length() > 0.2:
				_slide(delta)
			if life > AUTO_LIFE and fuse < 0.0:
				fuse = 0.6
		"stuck":
			if stuck_to != null and is_instance_valid(stuck_to) and not stuck_to.dead and stuck_to.is_inside_tree():
				global_position = Vector3(stuck_to.global_position.x, 0, stuck_to.global_position.z)
				_body.position.y = stuck_to.body_height + 0.1
			else:
				stuck_to = null
				_body.position.y = 0.0
	if fuse >= 0.0:
		fuse -= delta
		if kind == "sticky" or fuse < 1.0:
			_label.visible = kind == "sticky"
			_label.text = "%.1f" % maxf(fuse, 0.0)
		if fuse <= 0.0:
			explode()
			return
	_visuals()


func _fly_sticky(delta: float) -> void:
	var step := vel * delta
	var from3 := global_position + Vector3(0, 0.6, 0)
	var q := PhysicsRayQueryParameters3D.create(from3, from3 + step, 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty():
		_stick(null)
		return
	global_position = Vector3(global_position.x + step.x, 0, global_position.z + step.z)
	_body.position.y = 0.6
	travelled += step.length()
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.dead or e.held_by != null:
			continue
		if Combat.flat_dist(e.global_position, global_position) < e.body_radius + 0.35:
			_stick(e)
			return
	if travelled > 7.0:
		_stick(null)


func _stick(e) -> void:
	state = "stuck"
	stuck_to = e
	fuse = 1.5
	_body.position.y = 0.0
	Sfx.play("sticky", -3.0)
	if e != null:
		FX.popup(get_parent(), e.global_position + Vector3(0, 2.4, 0), "黏住!", Color(0.5, 1.0, 0.5), 36)


func _slide(delta: float) -> void:
	var step := vel * delta
	var from3 := global_position + Vector3(0, 0.3, 0)
	var q := PhysicsRayQueryParameters3D.create(from3, from3 + step.normalized() * (step.length() + 0.3), 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty():
		var n: Vector3 = r["normal"]
		n.y = 0
		vel = vel.bounce(n.normalized()) * 0.5
		return
	global_position += step
	vel *= maxf(0.0, 1.0 - 3.0 * delta)


func _visuals() -> void:
	var show_ring := state == "armed" or state == "stuck"
	var enemy_inside := false
	if show_ring:
		for e in get_tree().get_nodes_in_group("enemies"):
			if not e.dead and Combat.flat_dist(e.global_position, global_position) <= radius + e.body_radius:
				enemy_inside = true
				break
	var a := 0.0
	if show_ring:
		a = 0.75 if enemy_inside else 0.3
	_ring_mat.albedo_color = Color(1.0, 0.85 if enemy_inside else 0.55, 0.1, a)
	_ring.position = Vector3(0, 0.05, 0)
	var speed := 3.0 if fuse < 0.0 else 18.0
	_light.visible = int(Time.get_ticks_msec() * 0.001 * speed) % 2 == 0


func detonate_in(t: float, chain := 0, src: Node = null) -> void:
	if state == "exploded":
		return
	chain_depth = chain
	if src != null and is_instance_valid(src):
		source = src
	fuse = t if fuse < 0.0 else minf(fuse, t)


func chain_trigger(chain: int, src) -> void:
	detonate_in(0.1, chain, src)


func kick(v: Vector3) -> void:
	if state != "armed":
		return
	vel = Combat.flat(v)
	Sfx.play("hit", -6.0, 1.5)
	FX.popup(get_parent(), global_position + Vector3(0, 1.0, 0), "踢!", Color(1.0, 0.8, 0.3), 30)


func explode() -> void:
	if state == "exploded":
		return
	state = "exploded"
	remove_from_group("bombs")
	var src := source if source != null and is_instance_valid(source) else null
	Combat.explode(get_parent(), global_position, radius, damage, src, chain_depth, self)
	queue_free()
