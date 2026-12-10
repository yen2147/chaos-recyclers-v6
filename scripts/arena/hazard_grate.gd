extends Node3D
## 電網地板 (hazard). Fixed, readable cycle: OFF → WARNING (flashing yellow) → ON
## (blue arcs, damage + stun to EVERYONE standing on it). Enemies don't avoid it,
## so knocking / throwing / luring them onto it is a real tactic.

const Mat = preload("res://scripts/systems/mat.gd")
const Shapes = preload("res://scripts/systems/shapes.gd")
const FX = preload("res://scripts/combat/fx.gd")
const Combat = preload("res://scripts/combat/combat.gd")

const OFF_T := 3.8
const WARN_T := 1.2
const ON_T := 2.2
const TICK := 0.4
const DAMAGE := 9.0

var size := Vector2(4.0, 4.0)
var display_name := "電網地板"
var phase := "off"
var t := 0.0
var _tick_t := 0.0
var _overlay_mat: StandardMaterial3D
var _overlay: MeshInstance3D
var _bars: Array = []


func _ready() -> void:
	add_to_group("hazards")
	t = OFF_T - 2.5  # first activation ~3.7 s in
	var frame := Node3D.new()
	add_child(frame)
	frame.add_child(Shapes.box(Vector3(size.x, 0.06, size.y), Mat.toon(Color(0.18, 0.2, 0.26), 0.0, false), Vector3(0, 0.03, 0)))
	var stripe := Mat.toon(Color(1.0, 0.8, 0.1), 0.4, false)
	var dark := Mat.toon(Color(0.1, 0.1, 0.1), 0.0, false)
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	for i in 8:
		var m: Material = stripe if i % 2 == 0 else dark
		var seg := size.x / 8.0
		frame.add_child(Shapes.box(Vector3(seg, 0.08, 0.2), m, Vector3(-hx + seg * (i + 0.5), 0.04, -hz)))
		frame.add_child(Shapes.box(Vector3(seg, 0.08, 0.2), m, Vector3(-hx + seg * (i + 0.5), 0.04, hz)))
		frame.add_child(Shapes.box(Vector3(0.2, 0.08, seg), m, Vector3(-hx, 0.04, -hz + seg * (i + 0.5))))
		frame.add_child(Shapes.box(Vector3(0.2, 0.08, seg), m, Vector3(hx, 0.04, -hz + seg * (i + 0.5))))
	Shapes.batch(frame)
	var bar_m := Mat.toon(Color(0.35, 0.4, 0.5), 0.0, false)
	for i in 5:
		var b := Shapes.box(Vector3(0.08, 0.04, size.y - 0.4), bar_m, Vector3(-hx + 0.4 + i * (size.x - 0.8) / 4.0, 0.07, 0))
		add_child(b)
		_bars.append(b)
	_overlay_mat = Mat.flat(Color(0.3, 0.8, 1.0, 0.0), true)
	_overlay = Shapes.box(Vector3(size.x - 0.3, 0.02, size.y - 0.3), _overlay_mat, Vector3(0, 0.1, 0))
	add_child(_overlay)


func contains(p: Vector3) -> bool:
	var l := p - global_position
	return absf(l.x) <= size.x * 0.5 and absf(l.z) <= size.y * 0.5


func is_on() -> bool:
	return phase == "on"


func _set_phase(p: String) -> void:
	phase = p
	t = 0.0
	Events.hazard_state.emit(p)
	if p == "on":
		_tick_t = 0.0
		Sfx.play("zap", -6.0)
	elif p == "warn":
		Sfx.play("telegraph", -10.0, 0.8)


func _physics_process(delta: float) -> void:
	t += delta
	match phase:
		"off":
			_overlay_mat.albedo_color = Color(0.3, 0.8, 1.0, 0.0)
			if t >= OFF_T:
				_set_phase("warn")
		"warn":
			var on := int(t * 8.0) % 2 == 0
			_overlay_mat.albedo_color = Color(1.0, 0.85, 0.1, 0.45 if on else 0.1)
			if t >= WARN_T:
				_set_phase("on")
		"on":
			_overlay_mat.albedo_color = Color(0.35, 0.85, 1.0, 0.45 + 0.25 * sin(t * 40.0))
			_tick_t -= delta
			if _tick_t <= 0.0:
				_tick_t = TICK
				_zap()
			if t >= ON_T:
				_set_phase("off")


func _zap() -> void:
	var parent := get_parent()
	if randf() < 0.7:
		var p := global_position + Vector3(randf_range(-1.6, 1.6), 0.2, randf_range(-1.6, 1.6))
		FX.burst(parent, p, Color(0.5, 0.9, 1.0), 6, 4.0, 0.08, 0.2)
	for a in get_tree().get_nodes_in_group("actors"):
		if a.dead or a.held_by != null or a.thrown or a.team == "neutral":
			continue
		if contains(a.global_position):
			a.take_hit({"damage": DAMAGE, "knock": Vector3.ZERO, "source": self, "kind": "hazard", "stun": 0.5})
			FX.burst(parent, a.global_position + Vector3(0, 0.8, 0), Color(0.5, 0.9, 1.0), 8, 4.0, 0.08, 0.25)
			Sfx.play("zap", -10.0, 1.3)
