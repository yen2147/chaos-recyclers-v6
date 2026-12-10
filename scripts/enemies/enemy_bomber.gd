extends "res://scripts/enemies/enemy_base.gd"
## 自爆兵 Boomer: runs at you; within range lights a visible fuse (growing circle)
## and explodes, hurting EVERYONE. Killing it makes it pop after a short delay.
## Can be grabbed (fuse starts / keeps burning) and thrown — explodes on impact.

const FUSE := 0.95
const GRAB_FUSE := 1.9
const RADIUS := 2.6
const DAMAGE := 26.0

var fuse := -1.0
var exploded := false
var _pending := -1.0
var _pending_chain := 0
var _pending_source: Node = null
var _bulb: MeshInstance3D


func _setup() -> void:
	kind = "bomber"
	display_name = "自爆兵"
	max_hp = 14.0
	speed = 4.7
	weight = W.LIGHT
	grabbable = true
	body_radius = 0.45
	body_height = 1.1
	body_color = Color(1.0, 0.8, 0.15)


func _build_visual() -> void:
	visual.add_child(Shapes.sphere(0.5, Mat.toon(body_color), Vector3(0, 0.55, 0)))
	visual.add_child(Shapes.cyl(0.51, 0.51, 0.16, Mat.toon(Color(0.12, 0.1, 0.12), 0.0, false), Vector3(0, 0.55, 0)))
	visual.add_child(Shapes.cyl(0.05, 0.05, 0.3, Mat.toon(Color(0.3, 0.25, 0.2), 0.0, false), Vector3(0, 1.15, 0)))
	_bulb = Shapes.sphere(0.11, Mat.toon(Color(1.0, 0.3, 0.1), 2.0, false), Vector3(0, 1.32, 0))
	visual.add_child(_bulb)
	visual.add_child(Shapes.sphere(0.07, Mat.toon(Color(0.1, 0.1, 0.1), 0.0, false), Vector3(-0.15, 0.7, 0.44)))
	visual.add_child(Shapes.sphere(0.07, Mat.toon(Color(0.1, 0.1, 0.1), 0.0, false), Vector3(0.15, 0.7, 0.44)))


func start_fuse(t: float) -> void:
	if fuse >= 0.0 or exploded:
		return
	fuse = t
	tele = FX.telegraph_circle(world, global_position, RADIUS, t, Color(1.0, 0.45, 0.1))
	if tele:
		tele.follow = self
	Sfx.play("bomb_beep", -4.0, 1.2)


func _physics_process(delta: float) -> void:
	if exploded:
		return
	if _pending >= 0.0:
		_pending -= delta
		if _pending <= 0.0:
			_explode(_pending_chain, _pending_source)
			return
	if fuse >= 0.0:
		fuse -= delta
		if _bulb:
			_bulb.visible = int(Time.get_ticks_msec() / 70) % 2 == 0
		if fuse <= 0.0:
			_explode(0, last_hitter if held_by != null and last_hitter != null else self)
			return
	super(delta)


func _ai(delta: float) -> Vector3:
	var tp := to_player()
	face(tp, delta)
	if fuse < 0.0 and tp.length() < 2.1:
		start_fuse(FUSE)
	if fuse >= 0.0:
		return steer(tp, 1.4)
	return steer(tp, speed)


func set_state(s: int, dur := 0.0) -> void:
	# keep the fuse telegraph alive across state changes
	var keep := tele
	if fuse >= 0.0:
		tele = null
	super(s, dur)
	if fuse >= 0.0:
		tele = keep


func _on_grabbed() -> void:
	super()
	if fuse < 0.0:
		start_fuse(GRAB_FUSE)


func _on_die(h: Dictionary) -> void:
	# Don't vanish yet: pop after a short delay (chainable).
	dead = true
	remove_from_group("enemies")
	set_state(S.DEAD)
	_pending_chain = int(h.get("chain", -1)) + 1
	var src = h.get("source")
	_pending_source = src if src != null and is_instance_valid(src) else self
	_pending = 0.12 if h.get("kind", "") == "explosion" else 0.3
	if h.get("kind", "") == "throw" or h.get("kind", "") == "slam":
		_pending = 0.01
	if _bulb:
		_bulb.visible = true


func _on_throw_impact(_target, _dmg: float, src) -> void:
	_explode(0, src if src != null else self)


func _explode(chain: int, src) -> void:
	if exploded:
		return
	exploded = true
	dead = true
	remove_from_group("enemies")
	remove_from_group("actors")
	if tele != null and is_instance_valid(tele):
		tele.queue_free()
	var pos := global_position
	if held_by != null and is_instance_valid(held_by):
		pos = held_by.global_position
		if held_by.has_method("on_held_exploded"):
			held_by.on_held_exploded(self)
	if not dead_announced:
		dead_announced = true
	Combat.explode(world, pos, RADIUS, DAMAGE, src if src != null and is_instance_valid(src) else self, maxi(chain, 0), self)
	queue_free()


var dead_announced := false


func die(h: Dictionary) -> void:
	if dead:
		return
	Events.actor_died.emit(self, h)
	_on_die(h)


func take_hit(h: Dictionary) -> bool:
	if exploded:
		return false
	if dead:
		# already dying: an explosion makes it go off sooner
		if h.get("kind", "") == "explosion" and _pending > 0.12:
			_pending = 0.12
		return false
	return super(h)
