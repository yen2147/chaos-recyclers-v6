extends "res://scripts/enemies/enemy_base.gd"
## 追擊兵 Scrapper: closes in, crouches (windup + line telegraph), then lunges.

var lunge_dir := Vector3.ZERO
var _hit_done := false
const WINDUP := 0.55
const LUNGE_T := 0.16


func _setup() -> void:
	kind = "chaser"
	display_name = "追擊兵"
	max_hp = 30.0
	speed = 4.3
	weight = W.LIGHT
	grabbable = true
	body_radius = 0.42
	body_height = 1.2
	body_color = Color(0.95, 0.3, 0.25)


func _build_visual() -> void:
	var c := Mat.toon(body_color)
	visual.add_child(Shapes.sphere(0.45, c, Vector3(0, 0.55, 0)))
	visual.add_child(Shapes.box(Vector3(0.5, 0.18, 0.2), Mat.toon(Color(0.2, 0.15, 0.2), 0.0, false), Vector3(0, 0.65, 0.36)))
	visual.add_child(Shapes.sphere(0.08, Mat.toon(Color(1, 0.95, 0.3), 3.0, false), Vector3(-0.13, 0.68, 0.44)))
	visual.add_child(Shapes.sphere(0.08, Mat.toon(Color(1, 0.95, 0.3), 3.0, false), Vector3(0.13, 0.68, 0.44)))
	var horn := Mat.toon(Color(0.95, 0.85, 0.7))
	var h1 := Shapes.cyl(0.0, 0.09, 0.35, horn, Vector3(-0.25, 1.0, 0))
	h1.rotation.z = 0.5
	visual.add_child(h1)
	var h2 := Shapes.cyl(0.0, 0.09, 0.35, horn, Vector3(0.25, 1.0, 0))
	h2.rotation.z = -0.5
	visual.add_child(h2)
	visual.add_child(Shapes.cyl(0.12, 0.12, 0.3, Mat.toon(Color(0.3, 0.3, 0.35)), Vector3(-0.2, 0.12, 0)))
	visual.add_child(Shapes.cyl(0.12, 0.12, 0.3, Mat.toon(Color(0.3, 0.3, 0.35)), Vector3(0.2, 0.12, 0)))


func _ai(delta: float) -> Vector3:
	var tp := to_player()
	match state:
		S.CHASE:
			face(tp, delta)
			if dist_player() < 2.0 and attack_cd <= 0.0:
				lunge_dir = tp.normalized()
				set_state(S.WINDUP)
				tele = FX.telegraph_line(world, global_position, lunge_dir, 2.8, 1.1, WINDUP)
				Sfx.play("telegraph", -14.0, 1.3)
				return Vector3.ZERO
			return steer(tp, speed)
		S.WINDUP:
			face(lunge_dir, delta, 20.0)
			visual.position.z = -0.15 * sin(state_t * 40.0)
			if state_t >= WINDUP:
				visual.position.z = 0
				_hit_done = false
				set_state(S.ATTACK)
			return Vector3.ZERO
		S.ATTACK:
			if not _hit_done and hit_player_in(global_position + lunge_dir * 0.4, 0.75, 10.0, lunge_dir, 7.0):
				_hit_done = true
			if state_t >= LUNGE_T:
				set_state(S.RECOVER)
			return lunge_dir * 15.0
		S.RECOVER:
			if state_t >= 0.6:
				attack_cd = 0.5
				set_state(S.CHASE)
			return Vector3.ZERO
	return Vector3.ZERO
