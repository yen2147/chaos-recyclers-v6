extends "res://scripts/enemies/enemy_base.gd"
## 重裝兵 Brute: slow, high HP, barely knocked back, cannot be grabbed.
## Big circular slam with a long windup, then a long punish window (glows blue).
## Its slam also hurts other enemies — lure it into crowds.

const WINDUP := 1.0
var slam_center := Vector3.ZERO
var _recover_glow: MeshInstance3D


func _setup() -> void:
	kind = "heavy"
	display_name = "重裝兵"
	max_hp = 150.0
	speed = 2.3
	weight = W.HEAVY
	grabbable = false
	poise = 0.85
	stun_resist = true
	body_radius = 0.75
	body_height = 2.0
	body_color = Color(0.55, 0.45, 0.7)
	attack_cd = 1.0


func _build_visual() -> void:
	var c := Mat.toon(body_color)
	visual.add_child(Shapes.box(Vector3(1.4, 1.2, 1.1), c, Vector3(0, 0.95, 0)))
	visual.add_child(Shapes.box(Vector3(0.8, 0.5, 0.7), Mat.toon(Color(0.35, 0.3, 0.45)), Vector3(0, 1.8, 0.05)))
	visual.add_child(Shapes.box(Vector3(0.6, 0.12, 0.1), Mat.toon(Color(1, 0.5, 0.1), 3.0, false), Vector3(0, 1.85, 0.42)))
	visual.add_child(Shapes.box(Vector3(0.45, 0.9, 0.5), Mat.toon(Color(0.4, 0.35, 0.5)), Vector3(-0.95, 0.85, 0.1)))
	visual.add_child(Shapes.box(Vector3(0.45, 0.9, 0.5), Mat.toon(Color(0.4, 0.35, 0.5)), Vector3(0.95, 0.85, 0.1)))
	visual.add_child(Shapes.box(Vector3(0.55, 0.4, 0.6), Mat.toon(Color(0.25, 0.22, 0.3)), Vector3(-0.95, 0.2, 0.15)))
	visual.add_child(Shapes.box(Vector3(0.55, 0.4, 0.6), Mat.toon(Color(0.25, 0.22, 0.3)), Vector3(0.95, 0.2, 0.15)))
	_recover_glow = Shapes.ring(0.9, 1.05, Mat.flat(Color(0.3, 0.8, 1.0, 0.8)), Vector3(0, 0.06, 0))
	_recover_glow.visible = false
	visual.add_child(_recover_glow)


func _on_state(s: int) -> void:
	if _recover_glow:
		_recover_glow.visible = s == S.RECOVER


func _ai(delta: float) -> Vector3:
	var tp := to_player()
	match state:
		S.CHASE:
			face(tp, delta, 6.0)
			if dist_player() < 2.8 and attack_cd <= 0.0:
				var dir := tp.normalized()
				slam_center = global_position + dir * 1.2
				set_state(S.WINDUP)
				tele = FX.telegraph_circle(world, slam_center, 2.6, WINDUP)
				Sfx.play("telegraph", -8.0, 0.7)
				return Vector3.ZERO
			return steer(tp, speed)
		S.WINDUP:
			visual.position.y = 0.35 * clampf(state_t / WINDUP, 0.0, 1.0)
			if state_t >= WINDUP:
				visual.position.y = 0
				_slam()
				set_state(S.RECOVER)
			return Vector3.ZERO
		S.RECOVER:
			if state_t >= 1.3:
				attack_cd = 1.2
				set_state(S.CHASE)
			return Vector3.ZERO
	return Vector3.ZERO


func _slam() -> void:
	Sfx.play("slam", -2.0)
	Feel.shake(0.5)
	FX.ring_pulse(world, slam_center, 2.6, Color(1.0, 0.5, 0.3), 0.3)
	FX.burst(world, slam_center + Vector3(0, 0.2, 0), Color(0.6, 0.55, 0.5), 16, 6.0, 0.18)
	hit_player_in(slam_center, 2.6, 22.0, Combat.flat_dir(slam_center, player.global_position), 11.0)
	# friendly fire on other enemies / props
	for a in get_tree().get_nodes_in_group("actors"):
		if a == self or a.team == "player" or a.dead or a.held_by != null:
			continue
		if Combat.flat_dist(a.global_position, slam_center) <= 2.6 + a.body_radius:
			a.take_hit({"damage": 12.0, "knock": Combat.flat_dir(slam_center, a.global_position) * 9.0, "source": self, "kind": "slam", "stun": 0.8})


func _on_hit(h: Dictionary) -> void:
	# Super armor during windup except vs thrown objects / explosions.
	var k: String = h.get("kind", "")
	if k == "throw" or k == "explosion" or k == "slam":
		if state != S.SPAWN and not dead:
			set_state(S.STUN, 0.7 if k != "throw" else 1.0)
			FX.popup(world, global_position + Vector3(0, 2.4, 0), "失衡!", Color(0.5, 0.9, 1.0), 40)
