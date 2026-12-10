extends "res://scripts/characters/player_base.gd"
## Prototype B — 爆破狂人 DEMOLITIONIST
## "提前安排混亂，再親手引爆。"
## Toss up to 3 remote bombs (limited charges, recharge one at a time), detonate
## them all at once; melee kicks your own bombs; sticky bomb = timed, attaches
## to an enemy. Your own blasts hurt you (40%) — placement matters.

const BombScript = preload("res://scripts/characters/bomb.gd")
const MAX_CHARGES := 3
const RECHARGE := 2.6
const STICKY_CD := 5.0
const TOSS_MIN := 1.4
const TOSS_MAX := 4.8

var charges := MAX_CHARGES
var recharge_t := 0.0
var sticky_cd := 0.0
var bombs: Array = []
var _preview: Node3D
var _preview_ring: MeshInstance3D
var bombs_placed := 0
var detonations := 0
var stickies := 0


func _setup() -> void:
	proto_id = "B"
	proto_name = "爆破狂人"
	accent = Color(1.0, 0.6, 0.15)
	swings = [
		{"dmg": 8.0, "range": 1.8, "arc": 120.0, "knock": 4.5, "step": 3.0, "windup": 0.08, "recover": 0.24},
		{"dmg": 8.0, "range": 1.8, "arc": 120.0, "knock": 4.5, "step": 3.0, "windup": 0.08, "recover": 0.24},
		{"dmg": 14.0, "range": 2.0, "arc": 150.0, "knock": 9.0, "step": 3.5, "windup": 0.12, "recover": 0.34, "finisher": true, "stun": 0.45},
	]


func _build_visual() -> void:
	visual.add_child(Shapes.capsule(0.4, 1.1, Mat.toon(Color(0.95, 0.5, 0.12)), Vector3(0, 0.75, 0)))
	visual.add_child(Shapes.box(Vector3(0.82, 0.35, 0.82), Mat.toon(Color(0.3, 0.25, 0.25)), Vector3(0, 0.55, 0)))
	visual.add_child(Shapes.sphere(0.3, Mat.toon(Color(0.85, 0.65, 0.5)), Vector3(0, 1.5, 0)))
	visual.add_child(Shapes.cyl(0.36, 0.36, 0.2, Mat.toon(Color(1.0, 0.85, 0.1)), Vector3(0, 1.72, 0)))
	visual.add_child(Shapes.cyl(0.45, 0.45, 0.04, Mat.toon(Color(1.0, 0.85, 0.1)), Vector3(0, 1.63, 0.05)))
	visual.add_child(Shapes.box(Vector3(0.45, 0.12, 0.08), Mat.toon(Color(0.1, 0.1, 0.12), 0.0, false), Vector3(0, 1.52, 0.27)))
	# bomb backpack
	for i in 3:
		visual.add_child(Shapes.sphere(0.17, Mat.toon(Color(0.15, 0.13, 0.18)), Vector3(-0.25 + i * 0.25, 1.15, -0.42)))
	# wrench
	var w := Shapes.box(Vector3(0.1, 0.1, 0.8), Mat.toon(Color(0.7, 0.72, 0.78)), Vector3(0.45, 0.9, 0.3))
	visual.add_child(w)
	_preview = Node3D.new()
	_preview_ring = Shapes.ring(2.7, 2.8, Mat.flat(Color(1.0, 0.7, 0.2, 0.35), false, true))
	_preview.add_child(_preview_ring)
	_preview.add_child(Shapes.disc(0.25, Mat.flat(Color(1.0, 0.7, 0.2, 0.6), false, true), Vector3(0, 0.04, 0)))
	_preview.visible = false
	add_child.call_deferred(_preview)


func core_hint() -> String:
	return "%s 丟炸彈（最多 3 顆）→ %s 一次引爆 ｜ %s 黏著炸彈" % [Settings.binding_text("ability1"), Settings.binding_text("ability2"), Settings.binding_text("ability3")]


func ability_status() -> Array:
	var arr := super()
	var r := 1.0 if charges >= MAX_CHARGES else recharge_t / RECHARGE
	arr.append({"id": "bomb", "label": "炸彈", "action": "ability1", "ratio": 1.0 if charges > 0 else r, "charges": charges, "max": MAX_CHARGES, "active": false})
	arr.append({"id": "detonate", "label": "引爆", "action": "ability2", "ratio": 1.0 if live_bombs().size() > 0 else 0.0, "charges": live_bombs().size(), "max": -1, "active": live_bombs().size() > 0})
	arr.append({"id": "sticky", "label": "黏著彈", "action": "ability3", "ratio": 1.0 - clampf(sticky_cd / STICKY_CD, 0.0, 1.0), "charges": -1, "active": false})
	return arr


func live_bombs() -> Array:
	var out := []
	for b in bombs:
		if is_instance_valid(b) and b.state != "exploded":
			out.append(b)
	return out


func toss_target() -> Vector3:
	var d := 3.2
	var mp = GameInput.mouse_ground_point() if GameInput.mouse_aim_active and GameInput.virtual_aim.length() < 0.01 else null
	if mp != null:
		d = clampf(Combat.flat_dist(mp, global_position), TOSS_MIN, TOSS_MAX)
	var p := global_position + aim * d
	p.x = clampf(p.x, -12.4, 12.4)
	p.z = clampf(p.z, -9.4, 9.4)
	return Vector3(p.x, 0, p.z)


func _abilities(delta: float) -> void:
	if charges < MAX_CHARGES:
		recharge_t += delta
		if recharge_t >= RECHARGE:
			recharge_t = 0.0
			charges += 1
	sticky_cd -= delta
	if GameInput.take("ability1"):
		if charges > 0:
			_toss()
		else:
			FX.popup(world, global_position + Vector3(0, 2.2, 0), "裝填中…", Color(0.85, 0.8, 0.7), 30)
			Sfx.play("grab_fail", -10.0, 1.3)
	if GameInput.take("ability2"):
		_detonate()
	if GameInput.take("ability3"):
		if sticky_cd <= 0.0:
			_sticky()
		else:
			FX.popup(world, global_position + Vector3(0, 2.2, 0), "冷卻中", Color(0.85, 0.8, 0.7), 30)


func _post_physics(_delta: float) -> void:
	if _preview != null and _preview.is_inside_tree():
		_preview.visible = charges > 0 and not dead
		if _preview.visible:
			_preview.global_position = toss_target() + Vector3(0, 0.05, 0)


func _toss() -> void:
	charges -= 1
	bombs_placed += 1
	var b: Node3D = BombScript.new()
	b.setup_normal(self, global_position + Vector3(0, 1.0, 0), toss_target())
	world.add_child(b)
	bombs.append(b)
	Sfx.play("bomb_place", -4.0)
	Events.ability_used.emit("bomb")


func _detonate() -> void:
	var live := live_bombs()
	bombs = live
	if live.is_empty():
		FX.popup(world, global_position + Vector3(0, 2.2, 0), "場上沒有炸彈", Color(0.85, 0.8, 0.7), 30)
		return
	detonations += 1
	Events.ability_used.emit("detonate")
	Sfx.play("detonate", -2.0)
	var i := 0
	for b in live:
		b.detonate_in(0.05 + i * 0.08, 0, self)
		i += 1
	bombs.clear()


func _sticky() -> void:
	sticky_cd = STICKY_CD
	stickies += 1
	var b: Node3D = BombScript.new()
	b.setup_sticky(self, global_position + aim * 0.6, aim)
	world.add_child(b)
	Sfx.play("throw", -4.0, 1.3)
	Events.ability_used.emit("sticky")


func _swing_extra(s: Dictionary) -> void:
	for b in get_tree().get_nodes_in_group("bombs"):
		if not is_instance_valid(b) or b.state != "armed":
			continue
		var to := Combat.flat(b.global_position - global_position)
		var d := to.length()
		if d > float(s["range"]) + 0.4:
			continue
		if d > 0.3 and rad_to_deg(aim.angle_to(to / d)) > float(s["arc"]) * 0.5:
			continue
		b.kick(aim * 12.0)
