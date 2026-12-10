extends "res://scripts/characters/player_base.gd"
## Prototype C — 幻影刺客 PHANTOM ASSASSIN
## "透過走位、位移和連擊，創造高速戰鬥。"
## Fast 4-hit combo with lunges; combo counter raises damage (reset when hit);
## Phantom Step: directional blink THROUGH enemies, damaging + marking them;
## hitting a marked enemy pops the mark (bonus dmg, step cooldown refund);
## dodging an attack during i-frames = PERFECT: slow-mo, empowered hits, step reset.

const STEP_DIST := 6.0
const STEP_DUR := 0.12
const STEP_CD := 2.4
const MARK_TIME := 4.0
const EMPOWER_T := 1.6

var step_cd := 0.0
var step_t := 0.0
var step_from := Vector3.ZERO
var step_to := Vector3.ZERO
var empower_t := 0.0
var steps := 0
var perfects := 0
var marks_popped := 0
var _aura: MeshInstance3D


func _setup() -> void:
	proto_id = "C"
	proto_name = "幻影刺客"
	accent = Color(0.8, 0.4, 1.0)
	dash_cooldown = 0.5
	dash_iframes = 0.3
	swings = [
		{"dmg": 7.0, "range": 1.8, "arc": 100.0, "knock": 2.5, "step": 4.5, "windup": 0.05, "recover": 0.16},
		{"dmg": 7.0, "range": 1.8, "arc": 100.0, "knock": 2.5, "step": 4.5, "windup": 0.05, "recover": 0.16},
		{"dmg": 9.0, "range": 1.9, "arc": 120.0, "knock": 3.5, "step": 5.0, "windup": 0.06, "recover": 0.2},
		{"dmg": 16.0, "range": 2.3, "arc": 220.0, "knock": 9.0, "step": 3.0, "windup": 0.09, "recover": 0.34, "finisher": true, "stun": 0.5},
	]


func _build_visual() -> void:
	visual.add_child(Shapes.capsule(0.34, 1.15, Mat.toon(Color(0.28, 0.18, 0.4)), Vector3(0, 0.75, 0)))
	visual.add_child(Shapes.sphere(0.3, Mat.toon(Color(0.4, 0.25, 0.6)), Vector3(0, 1.5, -0.02)))
	visual.add_child(Shapes.box(Vector3(0.42, 0.1, 0.1), Mat.toon(Color(1.0, 0.45, 1.0), 3.0, false), Vector3(0, 1.52, 0.26)))
	var hood := Shapes.cyl(0.0, 0.34, 0.4, Mat.toon(Color(0.4, 0.25, 0.6)), Vector3(0, 1.85, -0.08))
	visual.add_child(hood)
	var scarf := Shapes.box(Vector3(0.2, 0.08, 0.7), Mat.toon(Color(0.95, 0.3, 0.5)), Vector3(0.1, 1.2, -0.5))
	scarf.rotation.x = 0.4
	visual.add_child(scarf)
	visual.add_child(Shapes.box(Vector3(0.06, 0.06, 0.7), Mat.toon(Color(0.85, 0.9, 1.0), 1.2), Vector3(0.38, 0.85, 0.3)))
	visual.add_child(Shapes.box(Vector3(0.06, 0.06, 0.6), Mat.toon(Color(0.85, 0.9, 1.0), 1.2), Vector3(-0.38, 0.85, 0.25)))
	_aura = Shapes.ring(0.6, 0.75, Mat.flat(Color(1.0, 0.5, 1.0, 0.8)), Vector3(0, 0.06, 0))
	_aura.visible = false
	visual.add_child(_aura)


func core_hint() -> String:
	return "%s 幻影步穿越敵人並留下印記 → 攻擊印記爆發 ｜ 抓準時機 %s 完美閃避" % [Settings.binding_text("ability1"), Settings.binding_text("dash")]


func ability_status() -> Array:
	var arr := super()
	arr.append({"id": "step", "label": "幻影步", "action": "ability1", "ratio": 1.0 - clampf(step_cd / STEP_CD, 0.0, 1.0), "charges": -1, "active": step_t > 0.0})
	return arr


func _timers(delta: float) -> void:
	super(delta)
	step_cd -= delta
	empower_t -= delta
	if _aura:
		_aura.visible = empower_t > 0.0


func _abilities(_delta: float) -> void:
	if GameInput.take("ability1"):
		if step_cd <= 0.0 and step_t <= 0.0:
			_phantom_step()
		else:
			FX.popup(world, global_position + Vector3(0, 2.2, 0), "冷卻中", Color(0.8, 0.75, 0.9), 28)


func _phantom_step() -> void:
	var mv := GameInput.move_world()
	var dir := aim
	if not GameInput.mouse_aim_active and GameInput.virtual_aim.length() < 0.01 and mv.length() > 0.2:
		dir = mv.normalized()
	var from := global_position + Vector3(0, 0.8, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * STEP_DIST, 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	var end := global_position + dir * STEP_DIST
	if not r.is_empty():
		var hp3: Vector3 = r["position"]
		end = Vector3(hp3.x, 0, hp3.z) - dir * (body_radius + 0.1)
	step_from = global_position
	step_to = Vector3(end.x, 0, end.z)
	step_t = STEP_DUR
	step_cd = STEP_CD
	iframe_t = maxf(iframe_t, STEP_DUR + 0.12)
	swinging = false
	facing = dir
	aim = dir
	steps += 1
	Sfx.play("dash", -3.0, 1.4)
	Sfx.play("zap", -10.0, 1.8)
	Events.ability_used.emit("phantom_step")
	# Everyone along the path: damage + mark.
	var hit := 0
	for a in get_tree().get_nodes_in_group("actors"):
		if a == self or a.team == "player" or a.dead or a.held_by != null:
			continue
		var d := _seg_dist(a.global_position, step_from, step_to)
		if d <= 1.0 + a.body_radius:
			var side := Combat.flat(a.global_position - step_from).normalized().cross(Vector3.UP) * 2.0
			if a.take_hit({"damage": 12.0, "knock": side, "source": self, "kind": "melee", "stun": 0.5}) and a.team == "enemy":
				a.phantom_mark = MARK_TIME
				hit += 1
				FX.burst(world, a.global_position + Vector3(0, 0.9, 0), accent, 12, 6.0, 0.1)
	if hit > 0:
		register_hits(hit)
		Sfx.play("mark", -4.0)
		Feel.hitstop(0.05)
		Feel.shake(0.2)


func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Combat.flat(b - a)
	var ap := Combat.flat(p - a)
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return ap.length()
	var t := clampf(ap.dot(ab) / l2, 0.0, 1.0)
	return (ap - ab * t).length()


func _override_motion(delta: float) -> bool:
	if step_t <= 0.0:
		return false
	step_t -= delta
	var k := 1.0 - clampf(step_t / STEP_DUR, 0.0, 1.0)
	global_position = step_from.lerp(step_to, k)
	FX.ghost(world, global_position, accent, atan2(facing.x, facing.z))
	visual.rotation.y = atan2(facing.x, facing.z)
	if step_t <= 0.0:
		global_position = step_to
		cur_vel = facing * 3.0
	return true


func _modify_damage(base: float, target) -> float:
	var d := base * (1.0 + minf(hit_combo, 20) * 0.02)
	if empower_t > 0.0:
		d *= 1.8
	if target != null and target.team == "enemy" and target.phantom_mark > 0.0:
		target.phantom_mark = 0.0
		d += 18.0
		marks_popped += 1
		step_cd = maxf(0.0, step_cd - 0.8)
		FX.popup(world, target.global_position + Vector3(0, 2.3, 0), "印記爆發!", accent.lightened(0.3), 40)
		FX.ring_pulse(world, target.global_position, 1.2, accent, 0.25)
		Sfx.play("mark", -2.0, 0.8)
		Feel.hitstop(0.06)
	return d


func _on_dodge(_h: Dictionary) -> void:
	perfects += 1
	empower_t = EMPOWER_T
	step_cd = 0.0
	Feel.slowmo(0.3, 0.35)
	FX.popup(world, global_position + Vector3(0, 2.2, 0), "完美閃避!", Color(1.0, 0.6, 1.0), 46)
	FX.ring_pulse(world, global_position, 2.0, accent, 0.35)
	Sfx.play("perfect", -2.0)
