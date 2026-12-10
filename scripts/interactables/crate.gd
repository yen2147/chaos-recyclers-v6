extends "res://scripts/core/actor.gd"
## 廢料箱 (movable object). Indestructible. Hits / explosions shove it; a fast
## sliding crate damages enemies it runs into. Blocks enemy projectiles.
## Grabbable and throwable by Prototype A.

var _hit_cd := {}


func _ready() -> void:
	team = "neutral"
	display_name = "廢料箱"
	max_hp = 99999.0
	weight = W.MEDIUM
	grabbable = true
	body_radius = 0.55
	body_height = 1.0
	knock_friction = 3.5
	add_to_group("crates")
	_init_actor()
	_build()
	register_meshes()


func _build() -> void:
	visual.add_child(Shapes.box(Vector3(1.0, 0.9, 1.0), Mat.toon(Color(0.35, 0.6, 0.85), 0.0, false), Vector3(0, 0.45, 0)))
	visual.add_child(Shapes.box(Vector3(1.04, 0.14, 1.04), Mat.toon(Color(0.95, 0.75, 0.2), 0.0, false), Vector3(0, 0.75, 0)))
	visual.add_child(Shapes.box(Vector3(1.04, 0.14, 1.04), Mat.toon(Color(0.95, 0.75, 0.2), 0.0, false), Vector3(0, 0.15, 0)))
	visual.add_child(Shapes.box(Vector3(0.5, 0.3, 0.02), Mat.toon(Color(0.95, 0.95, 0.9), 0.0, false), Vector3(0, 0.45, 0.51)))


func take_hit(h: Dictionary) -> bool:
	if dead:
		return false
	var src = h.get("source")
	if src != null and is_instance_valid(src):
		last_hitter = src
	knock_vel += Combat.flat(h.get("knock", Vector3.ZERO)) * 1.3
	knock_vel = knock_vel.limit_length(20.0)
	_flash = 0.08
	_squash = 0.6
	Sfx.play("hit", -9.0, 0.6)
	return true


func throw_damage() -> float:
	return 30.0


func _on_throw_impact(_target, _dmg: float, _src) -> void:
	pass  # indestructible


func _physics_process(delta: float) -> void:
	if held_by != null:
		return
	if thrown:
		process_thrown(delta)
		return
	var spd := knock_vel.length()
	if spd > 6.0:
		for a in get_tree().get_nodes_in_group("enemies"):
			if a.dead or a.held_by != null:
				continue
			var id: int = a.get_instance_id()
			if _hit_cd.get(id, 0.0) > 0.0:
				continue
			if Combat.flat_dist(a.global_position, global_position) < body_radius + a.body_radius + 0.1:
				_hit_cd[id] = 0.5
				a.take_hit({"damage": 10.0 + spd, "knock": knock_vel.normalized() * 8.0, "source": last_hitter, "kind": "throw", "stun": 0.6})
				knock_vel *= 0.4
	for k in _hit_cd.keys():
		_hit_cd[k] -= delta
	move_actor(Vector3.ZERO, delta)
