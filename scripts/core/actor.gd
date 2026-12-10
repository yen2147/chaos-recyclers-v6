extends CharacterBody3D
## Shared base for the player, enemies and props: HP, knockback, hit flash,
## grab / hold / throw state. Movement is locked to the ground plane.

const Mat = preload("res://scripts/systems/mat.gd")
const Shapes = preload("res://scripts/systems/shapes.gd")
const FX = preload("res://scripts/combat/fx.gd")
const Combat = preload("res://scripts/combat/combat.gd")

enum W { LIGHT, MEDIUM, HEAVY, FIXED }

var team := "neutral"
var display_name := "物件"
var max_hp := 10.0
var hp := 10.0
var weight: int = W.LIGHT
var grabbable := false
var poise := 0.0               # 0..1 knockback resistance
var body_radius := 0.5
var body_height := 1.6
var dead := false
var knock_vel := Vector3.ZERO
var knock_friction := 8.0
var held_by: Node3D = null
var thrown := false
var throw_vel := Vector3.ZERO
var thrower: Node = null
var throw_time := 0.0
var last_hitter: Node = null
var phantom_mark := 0.0        # Prototype C mark timer
var world: Node = null         # session / arena root for spawning effects
var visual: Node3D
var meshes: Array = []
var _flash := 0.0
var _flash_on := false
var _squash := 0.0
var invuln_t := 0.0


func _init_actor() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 2
	collision_mask = 1
	add_to_group("actors")
	hp = max_hp
	if world == null:
		world = get_parent()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = body_radius
	sh.height = body_height
	cs.shape = sh
	cs.position.y = body_height * 0.5
	add_child(cs)
	visual = Node3D.new()
	add_child(visual)
	var blob := Shapes.disc(body_radius * 1.15, Mat.flat(Color(0, 0, 0, 0.35)), Vector3(0, 0.02, 0))
	add_child(blob)


func register_meshes() -> void:
	meshes.clear()
	_collect(visual)


func _collect(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			meshes.append(c)
		_collect(c)


func take_hit(h: Dictionary) -> bool:
	if dead or invuln_t > 0.0:
		return false
	var dmg := float(h.get("damage", 0.0))
	hp -= dmg
	var src = h.get("source")
	if src != null and is_instance_valid(src):
		last_hitter = src
	var k: Vector3 = h.get("knock", Vector3.ZERO)
	knock_vel += Combat.flat(k) * (1.0 - poise)
	knock_vel = knock_vel.limit_length(24.0)
	_flash = 0.09
	_squash = 1.0
	Events.hit_landed.emit(self, h)
	if dmg > 0.5 and world != null:
		FX.damage_number(world, global_position, dmg)
	_on_hit(h)
	if hp <= 0.0 and not dead:
		die(h)
	return true


func die(h: Dictionary) -> void:
	if dead:
		return
	dead = true
	Events.actor_died.emit(self, h)
	_on_die(h)


func _on_hit(_h: Dictionary) -> void:
	pass


func _on_die(_h: Dictionary) -> void:
	pass


func move_actor(desired: Vector3, delta: float) -> void:
	velocity = Combat.flat(desired + knock_vel)
	move_and_slide()
	if global_position.y != 0.0:
		global_position.y = 0.0
	knock_vel *= maxf(0.0, 1.0 - knock_friction * delta)
	if knock_vel.length() < 0.05:
		knock_vel = Vector3.ZERO


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash -= delta
	var want := _flash > 0.0
	if want != _flash_on:
		_flash_on = want
		var fm: Material = Mat.flash() if want else null
		for m in meshes:
			if is_instance_valid(m):
				m.material_overlay = fm
	if _squash > 0.0 and visual != null:
		_squash = move_toward(_squash, 0.0, delta * 7.0)
		var s := _squash * 0.22
		visual.scale = Vector3(1.0 + s, 1.0 - s, 1.0 + s)
	if invuln_t > 0.0:
		invuln_t -= delta
	if phantom_mark > 0.0:
		phantom_mark -= delta


# ---------------------------------------------------------------- grab / throw

func can_be_grabbed() -> bool:
	return grabbable and not dead and held_by == null and not thrown


func on_grabbed(by: Node3D) -> void:
	held_by = by
	thrown = false
	collision_layer = 0
	collision_mask = 0
	knock_vel = Vector3.ZERO
	_on_grabbed()


func _on_grabbed() -> void:
	pass


func update_held(pos: Vector3) -> void:
	global_position = pos


## Drop at a ground position without throwing (slam, escape, holder died).
func release_at(pos: Vector3) -> void:
	held_by = null
	collision_layer = 2
	collision_mask = 1
	global_position = Vector3(pos.x, 0, pos.z)
	_on_released()


func _on_released() -> void:
	pass


func on_thrown(vel: Vector3, by: Node) -> void:
	held_by = null
	thrown = true
	throw_vel = Combat.flat(vel)
	thrower = by
	throw_time = 0.0
	collision_layer = 0
	collision_mask = 1
	global_position.y = 0
	if visual:
		visual.position.y = 0.7


## Returns true while still flying.
func process_thrown(delta: float) -> bool:
	throw_time += delta
	var col := move_and_collide(throw_vel * delta)
	global_position.y = 0
	for a in get_tree().get_nodes_in_group("actors"):
		if a == self or a == thrower or a.dead or a.held_by != null or a.thrown:
			continue
		if Combat.flat_dist(a.global_position, global_position) < body_radius + a.body_radius + 0.2:
			_throw_impact(a)
			return false
	if col != null:
		_throw_impact(null)
		return false
	throw_vel *= maxf(0.0, 1.0 - 0.5 * delta)
	if visual:
		visual.rotation.x += delta * 14.0
	if throw_time > 0.85:
		_throw_impact(null)
		return false
	return true


func throw_damage() -> float:
	return 24.0 if weight == W.LIGHT else 30.0


func _throw_impact(target) -> void:
	thrown = false
	collision_layer = 2
	collision_mask = 1
	if visual:
		visual.position.y = 0
		visual.rotation.x = 0
	var dir := throw_vel.normalized() if throw_vel.length() > 0.1 else Vector3.FORWARD
	var dmg := throw_damage()
	var src = thrower if is_instance_valid(thrower) else null
	if target != null:
		target.take_hit({"damage": dmg, "knock": dir * 11.0, "source": src, "kind": "throw", "stun": 0.9})
		FX.burst(world, global_position + Vector3(0, 0.8, 0), Color(0.4, 0.9, 1.0), 14, 7.0, 0.14)
		Sfx.play("hit_heavy", -2.0)
	else:
		FX.burst(world, global_position + Vector3(0, 0.3, 0), Color(0.8, 0.75, 0.7), 8, 4.0, 0.14)
		Sfx.play("hit", -6.0, 0.7)
	Feel.shake(0.25)
	Events.throw_impact.emit(self, target)
	knock_vel = -dir * 3.0 if target != null else dir * 2.0
	_on_throw_impact(target, dmg, src)


## Default: the thrown object itself takes some impact damage.
func _on_throw_impact(_target, dmg: float, src) -> void:
	take_hit({"damage": dmg * 0.6, "knock": Vector3.ZERO, "source": src, "kind": "throw", "stun": 0.9})
