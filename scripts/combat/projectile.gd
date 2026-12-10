extends Node3D
## Slow, readable enemy projectile. Blocked by walls/obstacles and by crates;
## hits explosive barrels (lure the shooter into blowing them up).

const Mat = preload("res://scripts/systems/mat.gd")
const Shapes = preload("res://scripts/systems/shapes.gd")
const FX = preload("res://scripts/combat/fx.gd")

var vel := Vector3.ZERO
var damage := 10.0
var source: Node = null
var life := 3.0
var _ignored := {}


func _ready() -> void:
	add_to_group("projectiles")
	var core := Shapes.sphere(0.22, Mat.toon(Color(0.6, 1.0, 0.3), 2.5, false))
	core.position.y = 0.8
	add_child(core)
	var glow := Shapes.sphere(0.36, Mat.flat(Color(0.5, 1.0, 0.3, 0.35)))
	glow.position.y = 0.8
	add_child(glow)
	var shadow := Shapes.disc(0.25, Mat.flat(Color(0, 0, 0, 0.35)), Vector3(0, 0.03, 0))
	add_child(shadow)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0:
		queue_free()
		return
	var step := vel * delta
	var from := global_position + Vector3(0, 0.8, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + step, 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty():
		_pop()
		return
	global_position += step
	for a in get_tree().get_nodes_in_group("actors"):
		if a.team == "enemy" or a.dead or a.held_by != null or _ignored.has(a.get_instance_id()):
			continue
		var d := Vector2(a.global_position.x - global_position.x, a.global_position.z - global_position.z).length()
		if d < a.body_radius + 0.25:
			var ok: bool = a.take_hit({"damage": damage, "knock": vel.normalized() * 4.0, "source": source, "kind": "projectile", "stun": 0.2})
			if ok or a.team != "player":
				_pop()
				return
			_ignored[a.get_instance_id()] = true   # dodged: pass through


func _pop() -> void:
	FX.burst(get_parent(), global_position + Vector3(0, 0.8, 0), Color(0.6, 1.0, 0.3), 6, 3.0, 0.1, 0.25)
	queue_free()
