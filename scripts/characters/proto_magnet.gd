extends "res://scripts/characters/player_base.gd"
## Prototype A — 磁暴拾荒者 MAGNET SCAVENGER
## "看到場上的東西，就想知道能不能拿來利用。"
## Grab (light/medium enemies, barrels, crates, bombers) → straight throw or ground slam.
## Heavy enemies can't be grabbed (clear "太重了" feedback) but are staggered by thrown things.

const GRAB_RANGE := 6.5
const GRAB_CONE := 60.0
const HOLD_LIMIT_ENEMY := 4.0
const SLAM_RADIUS := 2.6

var held = null
var grab_cd := 0.0
var hold_t := 0.0
var pull_t := 0.0
var candidate = null
var candidate_bad = null
var _marker: MeshInstance3D
var _marker_bad: MeshInstance3D
var grabs := 0
var throws := 0
var slams := 0


func _setup() -> void:
	proto_id = "A"
	proto_name = "磁暴拾荒者"
	accent = Color(0.25, 0.85, 1.0)
	swings = [
		{"dmg": 9.0, "range": 1.7, "arc": 110.0, "knock": 4.0, "step": 3.0, "windup": 0.07, "recover": 0.22},
		{"dmg": 9.0, "range": 1.7, "arc": 110.0, "knock": 4.0, "step": 3.0, "windup": 0.07, "recover": 0.22},
		{"dmg": 15.0, "range": 1.9, "arc": 140.0, "knock": 8.5, "step": 4.0, "windup": 0.1, "recover": 0.32, "finisher": true, "stun": 0.45},
	]


func _build_visual() -> void:
	var suit := Mat.toon(Color(0.2, 0.55, 0.75))
	visual.add_child(Shapes.capsule(0.38, 1.1, suit, Vector3(0, 0.75, 0)))
	visual.add_child(Shapes.sphere(0.3, Mat.toon(Color(0.98, 0.82, 0.65)), Vector3(0, 1.5, 0)))
	visual.add_child(Shapes.box(Vector3(0.5, 0.14, 0.12), Mat.toon(Color(0.2, 1.0, 1.0), 2.5, false), Vector3(0, 1.55, 0.25)))
	visual.add_child(Shapes.sphere(0.32, Mat.toon(Color(0.95, 0.75, 0.2)), Vector3(0, 1.62, -0.02)))
	# horseshoe magnet on the back
	var red := Mat.toon(Color(0.9, 0.2, 0.2))
	var tip := Mat.toon(Color(0.85, 0.9, 0.95))
	visual.add_child(Shapes.box(Vector3(0.7, 0.18, 0.2), red, Vector3(0, 1.35, -0.45)))
	visual.add_child(Shapes.box(Vector3(0.18, 0.6, 0.2), red, Vector3(-0.3, 1.7, -0.45)))
	visual.add_child(Shapes.box(Vector3(0.18, 0.6, 0.2), red, Vector3(0.3, 1.7, -0.45)))
	visual.add_child(Shapes.box(Vector3(0.19, 0.16, 0.21), tip, Vector3(-0.3, 2.04, -0.45)))
	visual.add_child(Shapes.box(Vector3(0.19, 0.16, 0.21), tip, Vector3(0.3, 2.04, -0.45)))
	# big gauntlet
	visual.add_child(Shapes.sphere(0.22, Mat.toon(Color(0.3, 0.9, 1.0), 1.0), Vector3(0.42, 0.9, 0.2)))
	_marker = Shapes.ring(0.65, 0.8, Mat.flat(Color(0.3, 0.95, 1.0, 0.9), false, true))
	_marker.visible = false
	_marker_bad = Shapes.ring(0.85, 1.0, Mat.flat(Color(1.0, 0.3, 0.25, 0.8), false, true))
	_marker_bad.visible = false
	add_child.call_deferred(_marker)
	add_child.call_deferred(_marker_bad)


func core_hint() -> String:
	return "%s 抓取敵人/油桶/箱子 → %s 投擲，或 %s 砸地" % [Settings.binding_text("ability1"), Settings.binding_text("attack"), Settings.binding_text("ability2")]


func ability_status() -> Array:
	var arr := super()
	arr.append({"id": "grab", "label": "投擲" if held != null else "抓取", "action": "ability1", "ratio": 1.0 - clampf(grab_cd / 0.45, 0.0, 1.0), "charges": -1, "active": held != null})
	arr.append({"id": "slam", "label": "砸地", "action": "ability2", "ratio": 1.0 if held != null else 0.0, "charges": -1, "active": false})
	return arr


func _attack_override() -> bool:
	if held != null:
		_throw()
		return true
	return false


func _abilities(_delta: float) -> void:
	if GameInput.take("ability1"):
		if held != null:
			_throw()
		elif grab_cd <= 0.0:
			_try_grab()
	if GameInput.take("ability2"):
		if held != null:
			_slam()
		else:
			FX.popup(world, global_position + Vector3(0, 2.2, 0), "先抓住東西", Color(0.8, 0.8, 0.85), 30)


func _update_candidate() -> void:
	candidate = null
	candidate_bad = null
	if held != null or dead:
		return
	var best_s := INF
	var bad_s := INF
	for a in get_tree().get_nodes_in_group("actors"):
		if a == self or a.dead or a.held_by != null or a.thrown:
			continue
		var to := Combat.flat(a.global_position - global_position)
		var d := to.length()
		if d > GRAB_RANGE or d < 0.01:
			continue
		var ang := rad_to_deg(aim.angle_to(to / d))
		if ang > GRAB_CONE * 0.5 and d > 1.5:
			continue
		var score := d + ang * 0.05
		if a.can_be_grabbed():
			if score < best_s:
				best_s = score
				candidate = a
		elif a.team == "enemy" and a.weight == W.HEAVY and score < bad_s:
			bad_s = score
			candidate_bad = a
	if candidate != null and bad_s < best_s:
		candidate = null
	if candidate != null:
		candidate_bad = null


func _try_grab() -> void:
	Events.ability_used.emit("grab")
	_update_candidate()
	if candidate != null:
		held = candidate
		held.on_grabbed(self)
		pull_t = 0.12
		hold_t = 0.0
		grabs += 1
		Sfx.play("grab", -3.0)
		FX.beam(world, global_position + Vector3(0, 1.0, 0), held.global_position + Vector3(0, 0.6, 0), accent, 0.18, 0.15)
		FX.popup(world, held.global_position + Vector3(0, 2.0, 0), "抓到!", accent, 34)
		Events.grab_result.emit(true, "ok", held)
	elif candidate_bad != null:
		grab_cd = 0.35
		Sfx.play("grab_fail", -3.0)
		FX.beam(world, global_position + Vector3(0, 1.0, 0), candidate_bad.global_position + Vector3(0, 1.0, 0), Color(1.0, 0.3, 0.25), 0.12, 0.08)
		FX.popup(world, candidate_bad.global_position + Vector3(0, 2.6, 0), "太重了!", Color(1.0, 0.4, 0.3), 42)
		Events.grab_result.emit(false, "heavy", candidate_bad)
	else:
		grab_cd = 0.2
		Sfx.play("grab_fail", -9.0, 1.4)
		FX.ring_pulse(world, global_position + aim * 2.0, 0.6, Color(0.5, 0.7, 0.8), 0.2)
		FX.popup(world, global_position + Vector3(0, 2.2, 0), "沒有目標", Color(0.75, 0.8, 0.85), 30)
		Events.grab_result.emit(false, "none", null)


func _hold_pos() -> Vector3:
	return global_position + Vector3(0, 2.0, 0) + facing * 0.15


func _post_physics(delta: float) -> void:
	grab_cd -= delta
	if held != null:
		if not is_instance_valid(held) or held.held_by != self:
			held = null
		else:
			hold_t += delta
			if pull_t > 0.0:
				pull_t -= delta
				held.update_held(held.global_position.lerp(_hold_pos(), 0.55))
			else:
				held.update_held(_hold_pos())
			if held.team == "enemy" and hold_t > HOLD_LIMIT_ENEMY:
				var e = held
				held = null
				e.release_at(global_position + facing * 1.0)
				FX.popup(world, e.global_position + Vector3(0, 2.0, 0), "掙脫!", Color(1, 0.6, 0.3), 34)
	_update_candidate()
	_update_markers()


func _update_markers() -> void:
	if _marker == null or not _marker.is_inside_tree():
		return
	_marker.visible = candidate != null
	if candidate != null:
		_marker.global_position = candidate.global_position + Vector3(0, 0.08, 0)
		var s := 1.0 + 0.08 * sin(Time.get_ticks_msec() * 0.012)
		_marker.scale = Vector3(s, 0.15, s)
	_marker_bad.visible = candidate_bad != null
	if candidate_bad != null:
		_marker_bad.global_position = candidate_bad.global_position + Vector3(0, 0.08, 0)


func _throw() -> void:
	var obj = held
	held = null
	if obj == null or not is_instance_valid(obj):
		return
	var spd := 24.0 if obj.weight == W.LIGHT else 20.0
	obj.global_position = global_position + aim * 0.9
	obj.on_thrown(aim * spd, self)
	grab_cd = 0.3
	throws += 1
	facing = aim
	swinging = false
	cur_vel = -aim * 2.0
	Sfx.play("throw", -3.0)
	Feel.shake(0.15)
	Events.thrown_obj.emit(obj)
	Events.ability_used.emit("throw")


func _slam() -> void:
	var obj = held
	held = null
	if obj == null or not is_instance_valid(obj):
		return
	var p := global_position + aim * 1.6
	p.x = clampf(p.x, -12.4, 12.4)
	p.z = clampf(p.z, -9.4, 9.4)
	obj.release_at(p)
	slams += 1
	grab_cd = 0.45
	Sfx.play("slam", -1.0)
	Feel.shake(0.5)
	Feel.hitstop(0.08)
	FX.ring_pulse(world, p, SLAM_RADIUS, accent, 0.3)
	FX.burst(world, p + Vector3(0, 0.3, 0), accent, 18, 7.0, 0.14)
	Events.ability_used.emit("slam")
	Combat.slam(world, p, SLAM_RADIUS, 18.0, self, obj, "player", 1.0)
	if is_instance_valid(obj) and not obj.dead:
		obj.take_hit({"damage": 30.0, "knock": Vector3.ZERO, "source": self, "kind": "slam", "stun": 1.0})


func on_held_exploded(obj) -> void:
	if held == obj:
		held = null


func _on_die(h: Dictionary) -> void:
	if held != null and is_instance_valid(held):
		held.release_at(global_position + facing)
	held = null
	super(h)
