extends "res://scripts/core/actor.gd"
## 爆炸桶. Melee hit → short visible fuse (step away!). Explosion / throw /
## projectile / slam → near-instant blast (chain). Respawns after a delay so
## every wave (and every prototype) gets the same environmental tools.

const RADIUS := 3.0
const DAMAGE := 40.0
const RESPAWN := 12.0

var home := Vector3.ZERO
var fuse := -1.0
var exploded := false
var _chain := 0
var _src: Node = null
var _respawn_t := -1.0
var _top: MeshInstance3D
var _fuse_ring: Node3D = null


func _ready() -> void:
	team = "neutral"
	display_name = "爆炸桶"
	max_hp = 1.0
	weight = W.MEDIUM
	grabbable = true
	body_radius = 0.45
	body_height = 1.1
	poise = 0.6
	add_to_group("barrels")
	_init_actor()
	home = global_position
	_build()
	register_meshes()


func _build() -> void:
	visual.add_child(Shapes.cyl(0.45, 0.45, 1.0, Mat.toon(Color(0.9, 0.18, 0.15)), Vector3(0, 0.5, 0)))
	visual.add_child(Shapes.cyl(0.46, 0.46, 0.16, Mat.toon(Color(1.0, 0.85, 0.1), 0.6, false), Vector3(0, 0.62, 0)))
	visual.add_child(Shapes.cyl(0.46, 0.46, 0.06, Mat.toon(Color(0.2, 0.1, 0.1), 0.0, false), Vector3(0, 0.2, 0)))
	_top = Shapes.cyl(0.3, 0.3, 0.06, Mat.toon(Color(1.0, 0.55, 0.1), 2.0, false), Vector3(0, 1.02, 0))
	visual.add_child(_top)
	# hazard icon
	visual.add_child(Shapes.box(Vector3(0.22, 0.22, 0.02), Mat.toon(Color(0.1, 0.1, 0.1), 0.0, false), Vector3(0, 0.62, 0.465)))


func _physics_process(delta: float) -> void:
	if _respawn_t >= 0.0:
		_respawn_t -= delta
		if _respawn_t <= 0.0:
			_try_respawn()
		return
	if exploded or held_by != null:
		if held_by != null and fuse >= 0.0:
			_tick_fuse(delta)
		return
	if thrown:
		process_thrown(delta)
		return
	_tick_fuse(delta)
	move_actor(Vector3.ZERO, delta)


func _tick_fuse(delta: float) -> void:
	if fuse < 0.0:
		return
	fuse -= delta
	if _top:
		_top.visible = int(Time.get_ticks_msec() / 60) % 2 == 0
	if fuse <= 0.0:
		explode(_chain, _src)


func take_hit(h: Dictionary) -> bool:
	if exploded or dead:
		return false
	var src = h.get("source")
	if src != null and is_instance_valid(src):
		last_hitter = src
	var k: String = h.get("kind", "")
	knock_vel += Combat.flat(h.get("knock", Vector3.ZERO)) * (1.0 - poise)
	_flash = 0.1
	_squash = 1.0
	Events.hit_landed.emit(self, h)
	_chain = int(h.get("chain", -1)) + 1 if k == "explosion" else 0
	_src = last_hitter
	if k == "melee":
		_light(0.6)
	elif k == "explosion":
		_light(0.12)
	else:
		_light(0.03)
	return true


func _light(t: float) -> void:
	if fuse >= 0.0:
		fuse = minf(fuse, t)
		return
	fuse = t
	if t > 0.2:
		_fuse_ring = FX.telegraph_circle(world, global_position, RADIUS, t, Color(1.0, 0.5, 0.1))
		if _fuse_ring:
			_fuse_ring.follow = self
		Sfx.play("bomb_beep", -6.0, 0.9)


func _on_throw_impact(_target, _dmg: float, src) -> void:
	_src = src
	explode(0, src)


func on_slam_land(src) -> void:
	_src = src
	explode(0, src)


func explode(chain := 0, src = null) -> void:
	if exploded:
		return
	exploded = true
	fuse = -1.0
	var pos := global_position
	if held_by != null and is_instance_valid(held_by):
		pos = held_by.global_position
		if held_by.has_method("on_held_exploded"):
			held_by.on_held_exploded(self)
		held_by = null
	thrown = false
	if _fuse_ring != null and is_instance_valid(_fuse_ring):
		_fuse_ring.queue_free()
	remove_from_group("actors")
	collision_layer = 0
	collision_mask = 0
	visible = false
	Combat.explode(world, pos, RADIUS, DAMAGE, src if src != null and is_instance_valid(src) else self, chain, self)
	_respawn_t = RESPAWN


func _try_respawn() -> void:
	# wait if something stands on the spot
	for a in get_tree().get_nodes_in_group("actors"):
		if Combat.flat_dist(a.global_position, home) < 1.2:
			_respawn_t = 1.0
			return
	global_position = home
	exploded = false
	fuse = -1.0
	knock_vel = Vector3.ZERO
	visible = true
	if _top:
		_top.visible = true
	collision_layer = 2
	collision_mask = 1
	add_to_group("actors")
	visual.scale = Vector3(0.2, 0.2, 0.2)
	var tw := create_tween()
	tw.tween_property(visual, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK)
	FX.ring_pulse(world, home, 1.0, Color(1.0, 0.8, 0.3), 0.4)
