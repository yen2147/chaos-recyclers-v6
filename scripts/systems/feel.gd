extends Node
## Game-feel helpers: hitstop, slow motion, camera shake. Uses real time so
## time-scale effects always end, and resets cleanly between sessions.

var camera: Node = null
var _hs_end := 0
var _slow_end := 0
var _slow_scale := 1.0
var base_scale := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func reset() -> void:
	_hs_end = 0
	_slow_end = 0
	_slow_scale = 1.0
	Engine.time_scale = base_scale
	camera = null


func hitstop(dur: float) -> void:
	if Settings.test_mode or not Settings.hitstop:
		return
	_hs_end = maxi(_hs_end, Time.get_ticks_msec() + int(dur * 1000.0))


func slowmo(scale: float, dur: float) -> void:
	if Settings.test_mode:
		return
	_slow_scale = scale
	_slow_end = maxi(_slow_end, Time.get_ticks_msec() + int(dur * 1000.0))


func shake(amount: float) -> void:
	if camera != null and is_instance_valid(camera) and camera.has_method("add_shake"):
		camera.add_shake(amount * Settings.shake)


func _process(_d: float) -> void:
	if Settings.test_mode:
		return
	var now := Time.get_ticks_msec()
	var ts := 1.0
	if now < _slow_end:
		ts = _slow_scale
	if now < _hs_end:
		ts = minf(ts, 0.05)
	Engine.time_scale = ts * base_scale
