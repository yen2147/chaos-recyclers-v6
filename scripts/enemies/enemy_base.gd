extends "res://scripts/core/actor.gd"
## Enemy base: state machine with readable windups. Every attack has a
## telegraph + body cue before it lands, so damage is never unexplained.

enum S { SPAWN, CHASE, WINDUP, ATTACK, RECOVER, STUN, HELD, DEAD }

var state: int = S.SPAWN
var state_t := 0.0
var stun_dur := 0.3
var speed := 4.0
var kind := "enemy"
var player: Node3D = null
var ai_enabled := true
var stun_resist := false        # heavy: only thrown objects / explosions / slams stagger it
var tele: Node3D = null
var attack_cd := 0.0
var spawn_time := 0.45
var body_color := Color.RED
var _mark_node: Node3D = null
var _strafe_sign := 1.0


func _ready() -> void:
	team = "enemy"
	_setup()
	add_to_group("enemies")
	_init_actor()
	_build_visual()
	register_meshes()
	visual.scale = Vector3(0.2, 0.2, 0.2)
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0
	if player == null:
		var ps := get_tree().get_nodes_in_group("player")
		if ps.size() > 0:
			player = ps[0]


func _setup() -> void:
	pass


func _build_visual() -> void:
	pass


func set_state(s: int, dur := 0.0) -> void:
	state = s
	state_t = 0.0
	if s == S.STUN:
		stun_dur = dur
	if s != S.WINDUP and tele != null and is_instance_valid(tele):
		tele.queue_free()
		tele = null
	_on_state(s)


func _on_state(_s: int) -> void:
	pass


func _physics_process(delta: float) -> void:
	if dead or held_by != null:
		return
	if thrown:
		if not process_thrown(delta) and not dead:
			set_state(S.STUN, 0.8)
		return
	state_t += delta
	attack_cd -= delta
	var desired := Vector3.ZERO
	match state:
		S.SPAWN:
			visual.scale = Vector3.ONE * clampf(state_t / spawn_time, 0.2, 1.0)
			if state_t >= spawn_time:
				visual.scale = Vector3.ONE
				set_state(S.CHASE)
		S.STUN:
			visual.rotation.z = sin(state_t * 40.0) * 0.12
			if state_t >= stun_dur:
				visual.rotation.z = 0
				set_state(S.CHASE)
		_:
			if ai_enabled and player != null and is_instance_valid(player):
				desired = _ai(delta)
	move_actor(desired, delta)


func _ai(_delta: float) -> Vector3:
	return Vector3.ZERO


func _process(delta: float) -> void:
	super(delta)
	if phantom_mark > 0.0 and not dead:
		if _mark_node == null:
			_mark_node = Node3D.new()
			var m := Shapes.box(Vector3(0.35, 0.35, 0.35), Mat.toon(Color(0.85, 0.35, 1.0), 2.0, false))
			m.rotation = Vector3(PI / 4, 0, PI / 4)
			_mark_node.add_child(m)
			add_child(_mark_node)
		_mark_node.visible = true
		_mark_node.position = Vector3(0, body_height + 0.7 + sin(Time.get_ticks_msec() * 0.008) * 0.1, 0)
		_mark_node.rotation.y += delta * 4.0
	elif _mark_node != null:
		_mark_node.visible = false


# ---------------------------------------------------------------- helpers

func to_player() -> Vector3:
	return Combat.flat(player.global_position - global_position)


func dist_player() -> float:
	return Combat.flat_dist(player.global_position, global_position)


func face(dir: Vector3, delta: float, rate := 12.0) -> void:
	if dir.length() < 0.01:
		return
	var target := atan2(dir.x, dir.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, target, 1.0 - exp(-rate * delta))


func steer(target_dir: Vector3, spd: float) -> Vector3:
	var dir := target_dir.normalized() if target_dir.length() > 0.01 else Vector3.ZERO
	var sep := Vector3.ZERO
	for e in get_tree().get_nodes_in_group("enemies"):
		if e == self or e.dead:
			continue
		var off := Combat.flat(global_position - e.global_position)
		var d := off.length()
		var r: float = body_radius + e.body_radius + 0.35
		if d < r and d > 0.001:
			sep += off / d * (r - d) / r
	dir = dir + sep * 1.6
	# simple obstacle avoidance
	if dir.length() > 0.01:
		var from := global_position + Vector3(0, 0.6, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * 1.3, 1)
		var r2 := get_world_3d().direct_space_state.intersect_ray(q)
		if not r2.is_empty():
			var n: Vector3 = r2["normal"]
			n.y = 0
			dir = dir.slide(n.normalized()) + n * 0.3 if n.length() > 0.01 else dir
	return dir.normalized() * spd if dir.length() > 0.01 else Vector3.ZERO


func hit_player_in(center: Vector3, radius: float, dmg: float, knock_dir: Vector3, knock := 7.0) -> bool:
	if player == null or not is_instance_valid(player) or player.dead:
		return false
	if Combat.flat_dist(player.global_position, center) <= radius + player.body_radius:
		return player.take_hit({"damage": dmg, "knock": knock_dir * knock, "source": self, "kind": "melee", "stun": 0.2})
	return false


# ---------------------------------------------------------------- reactions

func _on_hit(h: Dictionary) -> void:
	if dead or held_by != null or state == S.SPAWN:
		return
	var k: String = h.get("kind", "")
	var big := k == "throw" or k == "explosion" or k == "slam" or k == "hazard"
	if big:
		set_state(S.STUN, float(h.get("stun", 0.6)))
	elif not stun_resist and state != S.ATTACK:
		set_state(S.STUN, float(h.get("stun", 0.25)))


func _on_die(h: Dictionary) -> void:
	set_state(S.DEAD)
	remove_from_group("enemies")
	remove_from_group("actors")
	collision_layer = 0
	collision_mask = 0
	Sfx.play("enemy_die", -3.0)
	FX.burst(world, global_position + Vector3(0, 0.7, 0), body_color, 18, 7.0, 0.16, 0.5)
	FX.burst(world, global_position + Vector3(0, 0.5, 0), Color(0.3, 0.3, 0.35), 8, 5.0, 0.12, 0.5)
	Feel.hitstop(0.05)
	Feel.shake(0.2)
	var dir: Vector3 = Combat.flat(h.get("knock", Vector3.ZERO))
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(visual, "scale", Vector3(1.4, 0.1, 1.4), 0.22).set_trans(Tween.TRANS_BACK)
	tw.tween_property(self, "global_position", global_position + dir.limit_length(1.5) * 0.3, 0.22)
	tw.chain().tween_callback(queue_free)


func _on_grabbed() -> void:
	set_state(S.HELD)


func _on_released() -> void:
	set_state(S.STUN, 0.6)
