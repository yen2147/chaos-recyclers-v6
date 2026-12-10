extends "res://scripts/enemies/enemy_base.gd"
## 噴射兵 Spitter: keeps 5–9 m away, strafes, aims (line telegraph), fires a slow orb.

const ProjectileScript = preload("res://scripts/combat/projectile.gd")
const WINDUP := 0.8
var aim_dir := Vector3.ZERO
var _strafe_t := 0.0


func _setup() -> void:
	kind = "ranged"
	display_name = "噴射兵"
	max_hp = 24.0
	speed = 3.2
	weight = W.MEDIUM
	grabbable = true
	body_radius = 0.4
	body_height = 1.7
	body_color = Color(0.45, 0.85, 0.3)
	attack_cd = 1.2


func _build_visual() -> void:
	var c := Mat.toon(body_color)
	visual.add_child(Shapes.cyl(0.32, 0.4, 1.1, c, Vector3(0, 0.6, 0)))
	visual.add_child(Shapes.sphere(0.3, Mat.toon(Color(0.95, 0.95, 0.85)), Vector3(0, 1.3, 0.05)))
	visual.add_child(Shapes.sphere(0.13, Mat.toon(Color(1.0, 0.2, 0.3), 2.5, false), Vector3(0, 1.32, 0.3)))
	visual.add_child(Shapes.cyl(0.03, 0.03, 0.5, Mat.toon(Color(0.2, 0.2, 0.2), 0.0, false), Vector3(0, 1.75, 0)))
	visual.add_child(Shapes.sphere(0.08, Mat.toon(Color(0.6, 1.0, 0.3), 3.0, false), Vector3(0, 2.0, 0)))
	visual.add_child(Shapes.cyl(0.1, 0.12, 0.5, Mat.toon(Color(0.3, 0.35, 0.3)), Vector3(0.38, 0.85, 0.2)))


func _ai(delta: float) -> Vector3:
	var tp := to_player()
	var d := tp.length()
	match state:
		S.CHASE:
			face(tp, delta)
			_strafe_t += delta
			if _strafe_t > 2.2:
				_strafe_t = 0.0
				_strafe_sign = -_strafe_sign
			if attack_cd <= 0.0 and d < 11.0 and d > 3.0:
				aim_dir = tp.normalized()
				set_state(S.WINDUP)
				tele = FX.telegraph_line(world, global_position + aim_dir * 0.5, aim_dir, 10.0, 0.45, WINDUP, Color(0.6, 1.0, 0.3))
				Sfx.play("telegraph", -12.0, 1.6)
				return Vector3.ZERO
			var move := Vector3.ZERO
			if d < 5.0:
				move = -tp
			elif d > 9.0:
				move = tp
			else:
				move = tp.cross(Vector3.UP) * _strafe_sign
			return steer(move, speed)
		S.WINDUP:
			face(aim_dir, delta, 20.0)
			if state_t >= WINDUP:
				_fire()
				set_state(S.RECOVER)
			return Vector3.ZERO
		S.RECOVER:
			if state_t >= 0.45:
				attack_cd = 2.3
				set_state(S.CHASE)
			return Vector3.ZERO
	return Vector3.ZERO


func _fire() -> void:
	var p: Node3D = ProjectileScript.new()
	p.vel = aim_dir * 10.0
	p.source = self
	p.damage = 10.0
	world.add_child(p)
	p.global_position = global_position + aim_dir * 0.6
	Sfx.play("shoot", -6.0)
