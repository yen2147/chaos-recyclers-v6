extends "res://scripts/core/actor.gd"
## Shared player controller: move, melee combo, dash/dodge, hurt/death.
## Prototypes override the hooks (_setup, _build_visual, _abilities, ...).
## Same HP (100), move speed (6.5) and dash baseline for all prototypes.

var proto_id := "base"
var proto_name := "原型"
var accent := Color.WHITE
var move_speed := 6.5
var accel := 45.0
var cur_vel := Vector3.ZERO
var facing := Vector3(0, 0, -1)
var aim := Vector3(0, 0, -1)

var dash_cooldown := 0.75
var dash_cd_t := 0.0
var dash_t := 0.0
var dash_dir := Vector3.ZERO
var dash_speed := 17.0
var dash_duration := 0.17
var dash_iframes := 0.26
var iframe_t := 0.0
var hurt_t := 0.0
var stun_t := 0.0

var swings: Array = []
var swing_i := 0
var swing_t := 0.0
var swinging := false
var swing_hit_done := false
var swing_cur := {}
var combo_idle_t := 0.0

var hit_combo := 0
var hit_combo_t := 0.0
var max_hit_combo := 0
var last_hurt_by := ""
var move_dist := 0.0
var attacks_made := 0
var dodges := 0
var input_on := true
var _dodge_seen := {}
var _ghost_t := 0.0


func _ready() -> void:
	team = "player"
	display_name = "玩家"
	max_hp = 100.0
	body_radius = 0.42
	body_height = 1.7
	weight = W.FIXED
	add_to_group("player")
	_setup()
	_init_actor()
	_build_visual()
	register_meshes()


# ---------------------------------------------------------------- hooks
func _setup() -> void: pass
func _build_visual() -> void: pass
func _abilities(_delta: float) -> void: pass
func _post_physics(_delta: float) -> void: pass
func _attack_override() -> bool: return false
func _override_motion(_delta: float) -> bool: return false
func _speed_mult() -> float: return 1.0
func _modify_damage(base: float, _target) -> float: return base
func _on_melee_hit(_target, _dmg: float) -> void: pass
func _swing_extra(_s: Dictionary) -> void: pass
func _on_dash() -> void: pass
func on_held_exploded(_obj) -> void: pass

## For the HUD / touch overlay: [{id, label, action, ratio(1=ready), charges, max, active}]
func ability_status() -> Array:
	return [{"id": "dash", "label": "閃避", "action": "dash", "ratio": 1.0 - clampf(dash_cd_t / dash_cooldown, 0.0, 1.0), "charges": -1, "active": dash_t > 0.0}]

## Short, contextual tutorial text for this prototype's core ability.
func core_hint() -> String: return ""


# ---------------------------------------------------------------- main loop
func _physics_process(delta: float) -> void:
	if dead:
		move_actor(Vector3.ZERO, delta)
		return
	_timers(delta)
	var mv := GameInput.move_world() if input_on else Vector3.ZERO
	aim = GameInput.aim_world(global_position, mv if mv.length() > 0.2 else facing)
	if mv.length() > 0.1 and not swinging:
		facing = mv.normalized()
	if input_on and stun_t <= 0.0 and dash_cd_t <= 0.0 and GameInput.take("dash", 180):
		_start_dash(mv)
	if _override_motion(delta):
		_post_physics(delta)
		return
	var desired := Vector3.ZERO
	if dash_t > 0.0:
		dash_t -= delta
		desired = dash_dir * dash_speed
		_ghost_t -= delta
		if _ghost_t <= 0.0:
			_ghost_t = 0.04
			FX.ghost(world, global_position, accent, visual.rotation.y)
		cur_vel = desired
	else:
		if stun_t <= 0.0:
			var spd := move_speed * _speed_mult()
			if swinging:
				spd *= 0.3
			desired = mv * spd
			if input_on:
				_abilities(delta)
			_melee(delta)
		cur_vel = cur_vel.move_toward(desired, accel * delta)
	var before := global_position
	move_actor(cur_vel, delta)
	move_dist += before.distance_to(global_position)
	_face(delta)
	_post_physics(delta)


func _timers(delta: float) -> void:
	dash_cd_t -= delta
	iframe_t -= delta
	hurt_t -= delta
	stun_t -= delta
	hit_combo_t -= delta
	if hit_combo_t <= 0.0:
		hit_combo = 0


func _face(delta: float) -> void:
	var f := aim if swinging else facing
	visual.rotation.y = lerp_angle(visual.rotation.y, atan2(f.x, f.z), 1.0 - exp(-22.0 * delta))
	# blink while hurt-invulnerable
	if hurt_t > 0.0:
		visual.visible = int(hurt_t * 20.0) % 2 == 0
	elif not visual.visible:
		visual.visible = true


# ---------------------------------------------------------------- melee
func _melee(delta: float) -> void:
	if swinging:
		swing_t += delta
		var s := swing_cur
		if not swing_hit_done and swing_t >= float(s["windup"]):
			swing_hit_done = true
			_do_swing_hit(s)
		var total := float(s["windup"]) + float(s["recover"])
		if swing_t >= float(s["windup"]) + float(s["recover"]) * 0.5 and GameInput.take("attack", 260):
			_next_swing()
			return
		if swing_t >= total:
			swinging = false
			combo_idle_t = 0.0
	else:
		combo_idle_t += delta
		if combo_idle_t > 0.5:
			swing_i = 0
		if GameInput.take("attack", 160):
			_next_swing()


func _next_swing() -> void:
	if _attack_override():
		return
	if swings.is_empty():
		return
	swing_cur = swings[swing_i]
	swing_i = (swing_i + 1) % swings.size()
	swing_t = 0.0
	swinging = true
	swing_hit_done = false
	aim = assisted_aim(aim, 3.8, 32.0)
	facing = aim
	cur_vel = aim * float(swing_cur.get("step", 3.0))
	attacks_made += 1
	Sfx.play("swing", -7.0, 1.0 + swing_i * 0.07)


## Light aim assist: nudges toward the closest enemy inside a narrow cone.
## The player still decides the direction.
func assisted_aim(dir: Vector3, rng: float, cone_deg: float) -> Vector3:
	var best = null
	var best_d := INF
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.dead or e.held_by != null:
			continue
		var to := Combat.flat(e.global_position - global_position)
		var d := to.length()
		if d > rng or d < 0.01:
			continue
		if rad_to_deg(dir.angle_to(to / d)) > cone_deg:
			continue
		if d < best_d:
			best_d = d
			best = to / d
	return best if best != null else dir


func _do_swing_hit(s: Dictionary) -> void:
	var rng := float(s["range"])
	var arc := float(s["arc"])
	var finisher := bool(s.get("finisher", false))
	FX.slash(world, global_position, aim, rng, arc, accent.lightened(0.3))
	var hits := 0
	for a in get_tree().get_nodes_in_group("actors"):
		if a == self or a.team == "player" or a.dead or a.held_by != null or a.thrown:
			continue
		var to := Combat.flat(a.global_position - global_position)
		var d := to.length()
		if d > rng + a.body_radius:
			continue
		if d > 0.35 and rad_to_deg(aim.angle_to(to / d)) > arc * 0.5:
			continue
		var dmg := _modify_damage(float(s["dmg"]), a)
		var kdir := (to / d) if d > 0.01 else aim
		var ok: bool = a.take_hit({"damage": dmg, "knock": kdir * float(s["knock"]), "source": self, "kind": "melee", "stun": float(s.get("stun", 0.25))})
		if ok:
			if a.team == "enemy":
				hits += 1
			FX.burst(world, a.global_position + Vector3(0, 0.8, 0), accent.lightened(0.4), 10 if not finisher else 16, 6.0, 0.1)
			_on_melee_hit(a, dmg)
	_swing_extra(s)
	if hits > 0:
		register_hits(hits)
		Sfx.play("hit_heavy" if finisher else "hit", -3.0, 1.0 + 0.04 * hit_combo)
		Feel.hitstop(0.08 if finisher else 0.045)
		Feel.shake(0.28 if finisher else 0.12)


func register_hits(n: int) -> void:
	hit_combo += n
	hit_combo_t = 2.0
	max_hit_combo = maxi(max_hit_combo, hit_combo)


# ---------------------------------------------------------------- dash
func _start_dash(mv: Vector3) -> void:
	dash_dir = (mv if mv.length() > 0.1 else aim).normalized()
	dash_t = dash_duration
	dash_cd_t = dash_cooldown
	iframe_t = dash_iframes
	swinging = false
	stun_t = 0.0
	Sfx.play("dash", -6.0)
	FX.burst(world, global_position + Vector3(0, 0.2, 0), Color(0.8, 0.8, 0.85), 6, 2.5, 0.12, 0.3)
	Events.ability_used.emit("dash")
	_on_dash()


# ---------------------------------------------------------------- damage
func take_hit(h: Dictionary) -> bool:
	if dead:
		return false
	if iframe_t > 0.0:
		_dodged(h)
		return false
	if hurt_t > 0.0:
		return false
	var dmg := float(h.get("damage", 0.0))
	hp = maxf(0.0, hp - dmg)
	knock_vel += Combat.flat(h.get("knock", Vector3.ZERO)) * 0.7
	hurt_t = 0.7
	_flash = 0.15
	_squash = 1.0
	stun_t = minf(0.22, float(h.get("stun", 0.2)))
	swinging = false
	hit_combo = 0
	last_hurt_by = describe_source(h)
	Feel.shake(0.6)
	Feel.hitstop(0.07)
	Sfx.play("player_hurt", -2.0)
	FX.burst(world, global_position + Vector3(0, 1.0, 0), Color(1.0, 0.25, 0.25), 14, 6.0, 0.12)
	FX.popup(world, global_position + Vector3(0, 2.0, 0), "-%d" % int(round(dmg)), Color(1.0, 0.35, 0.3), 40)
	Events.hit_landed.emit(self, h)
	Events.player_hurt.emit(dmg, last_hurt_by)
	if hp <= 0.0:
		die(h)
	return true


func _dodged(h: Dictionary) -> void:
	var src = h.get("source")
	var key: int = src.get_instance_id() if src != null and is_instance_valid(src) else 0
	var now := Time.get_ticks_msec()
	if now - int(_dodge_seen.get(key, -10000)) < 500:
		return
	_dodge_seen[key] = now
	dodges += 1
	Events.player_dodged.emit(src if src != null and is_instance_valid(src) else null, h)
	_on_dodge(h)


func _on_dodge(_h: Dictionary) -> void:
	FX.popup(world, global_position + Vector3(0, 2.0, 0), "閃避!", Color(0.7, 0.95, 1.0), 40)
	Sfx.play("dodge", -4.0)


func heal(amount: float) -> void:
	hp = minf(max_hp, hp + amount)
	FX.popup(world, global_position + Vector3(0, 2.0, 0), "+%d" % int(amount), Color(0.4, 1.0, 0.5), 40)


static func describe_source(h: Dictionary) -> String:
	var s = h.get("source")
	var k: String = h.get("kind", "")
	var valid: bool = s != null and is_instance_valid(s)
	if k == "hazard":
		return "電網地板"
	if k == "explosion":
		if valid and s.is_in_group("player"):
			return "自己的爆炸"
		if valid and "display_name" in s:
			return "爆炸（%s）" % s.display_name
		return "爆炸"
	if valid and "display_name" in s:
		return String(s.display_name)
	return "未知攻擊"


func _on_die(_h: Dictionary) -> void:
	input_on = false
	Sfx.play("lose", -2.0)
	var tw := create_tween()
	tw.tween_property(visual, "scale", Vector3(1.3, 0.15, 1.3), 0.3)
