extends Node
## Heuristic bot that plays a session through GameInput (same path as a human).
## Used ONLY for AI-assisted testing (stability / invariants / balance smoke).
## Its results are never human playtest data.

const Combat = preload("res://scripts/combat/combat.gd")

var session: Node = null
var skill := 1.0          # 0..1: reaction quality
var _t := 0.0
var _atk_t := 0.0
var _abil_t := 0.0
var _strafe := 1.0
var rng := RandomNumberGenerator.new()


func _physics_process(delta: float) -> void:
	if session == null or not is_instance_valid(session) or session.player == null or session.player.dead:
		GameInput.virtual_move = Vector2.ZERO
		return
	_t += delta
	_atk_t -= delta
	_abil_t -= delta
	var p = session.player
	var pos: Vector3 = p.global_position
	var target = _nearest_enemy(pos)
	var move := Vector3.ZERO
	if target == null:
		move = Combat.flat(Vector3(0, 0, 3) - pos) * 0.3
		GameInput.virtual_aim = Vector3.ZERO
	else:
		var to: Vector3 = Combat.flat(target.global_position - pos)
		var d := to.length()
		var dir := to / maxf(d, 0.01)
		GameInput.virtual_aim = dir
		var want := _preferred_range(target)
		if d > want + 0.4:
			move = dir
		elif d < want - 0.6:
			move = -dir
		else:
			move = dir.cross(Vector3.UP) * _strafe * 0.6
		if rng.randf() < delta * 0.4:
			_strafe = -_strafe
		_danger_dodge(p, pos, dir)
		_attack_logic(p, target, d)
		_ability_logic(p, target, d, dir)
	# avoid electric floor when warn/on
	if session.hazard != null and session.hazard.phase != "off" and session.hazard.contains(pos + move * 0.8):
		move = Combat.flat(pos - session.hazard.global_position).normalized()
	GameInput.virtual_move = _to_screen(move)


func _preferred_range(t) -> float:
	match session.proto_id:
		"B":
			return 3.5 if t.kind != "bomber" else 4.5
		_:
			return 1.4 if t.kind != "bomber" else 4.0


func _to_screen(w: Vector3) -> Vector2:
	if w.length() < 0.01:
		return Vector2.ZERO
	var y: float = GameInput.cam_yaw
	var right := Vector3(cos(y), 0, -sin(y))
	var down := Vector3(sin(y), 0, cos(y))
	return Vector2(w.dot(right), w.dot(down)).limit_length(1.0).normalized()


func _nearest_enemy(pos: Vector3):
	var best = null
	var bd := INF
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.dead or e.held_by != null or e.state == e.S.SPAWN:
			continue
		var d := Combat.flat_dist(e.global_position, pos)
		if d < bd:
			bd = d
			best = e
	return best


func _danger_dodge(p, pos: Vector3, dir: Vector3) -> void:
	if p.dash_cd_t > 0.0 or rng.randf() > skill:
		return
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.dead:
			continue
		var d := Combat.flat_dist(e.global_position, pos)
		var danger := false
		if e.state == e.S.WINDUP:
			var left: float = 0.55
			if e.kind == "heavy":
				left = 1.0
			elif e.kind == "ranged":
				left = 0.8
			# dodge late in the windup (that's what perfect-dodge rewards)
			if e.state_t > left - 0.18 and d < (3.5 if e.kind != "ranged" else 12.0):
				danger = true
		if e.kind == "bomber" and e.fuse >= 0.0 and e.fuse < 0.3 and d < 3.2:
			danger = true
		if danger:
			GameInput.virtual_move = _to_screen(-dir.rotated(Vector3.UP, 0.6 * _strafe))
			GameInput.tap("dash")
			return


func _attack_logic(p, target, d: float) -> void:
	if _atk_t > 0.0:
		return
	if target.kind == "bomber" and session.proto_id != "A":
		return
	if d < 2.2:
		GameInput.tap("attack")
		_atk_t = 0.12


func _ability_logic(p, target, d: float, dir: Vector3) -> void:
	if _abil_t > 0.0:
		return
	match session.proto_id:
		"A":
			if p.held != null:
				if d < 8.0:
					var crowd := 0
					for e in get_tree().get_nodes_in_group("enemies"):
						if Combat.flat_dist(e.global_position, p.global_position + dir * 1.6) < 2.6:
							crowd += 1
					GameInput.tap("ability2" if crowd >= 2 else "attack")
					_abil_t = 0.3
			elif p.candidate != null and rng.randf() < 0.7:
				GameInput.tap("ability1")
				_abil_t = 0.4
		"B":
			if p.charges > 0 and d > 2.0 and d < 5.0 and p.live_bombs().size() < 3:
				GameInput.tap("ability1")
				_abil_t = 0.35
			var hit := false
			for b in p.live_bombs():
				if b.state == "armed":
					for e in get_tree().get_nodes_in_group("enemies"):
						if Combat.flat_dist(e.global_position, b.global_position) < b.radius and Combat.flat_dist(p.global_position, b.global_position) > b.radius + 0.5:
							hit = true
			if hit:
				GameInput.tap("ability2")
				_abil_t = 0.3
			elif p.sticky_cd <= 0.0 and d > 3.0 and d < 7.0 and target.kind == "heavy":
				GameInput.tap("ability3")
				_abil_t = 0.3
		"C":
			if p.step_cd <= 0.0 and d > 2.5 and d < 6.0:
				GameInput.tap("ability1")
				_abil_t = 0.5
