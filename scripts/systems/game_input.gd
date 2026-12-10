extends Node
## Unified input layer. Keyboard, mouse, gamepad, the touch overlay, the test
## harness and the bot all feed the same buffer, and gameplay only reads from here.

const BUFFER_ACTIONS := ["attack", "dash", "ability1", "ability2", "ability3"]

var _buf := {}            # action -> msec of last press (input buffer)
var _virtual_held := {}
var virtual_move := Vector2.ZERO   # touch joystick / bot
var virtual_aim := Vector3.ZERO    # bot / tests override (world XZ direction)
var cam_yaw := deg_to_rad(45.0)
var camera: Camera3D = null
var mouse_aim_active := false
var mouse_gameplay := true         # disabled while the touch overlay is active
var demo_lock := false             # 新手教學示範中: only virtual (demo) input counts


func reset() -> void:
	_buf.clear()
	_virtual_held.clear()
	virtual_move = Vector2.ZERO
	virtual_aim = Vector3.ZERO


func _now() -> int:
	return Time.get_ticks_msec()


func _unhandled_input(e: InputEvent) -> void:
	if demo_lock:
		return
	if e is InputEventMouseMotion and mouse_gameplay:
		mouse_aim_active = true
	elif e is InputEventJoypadMotion and absf(e.axis_value) > 0.4 and (e.axis == JOY_AXIS_RIGHT_X or e.axis == JOY_AXIS_RIGHT_Y):
		mouse_aim_active = false
	for a in BUFFER_ACTIONS:
		if e.is_action_pressed(a, false):
			if e is InputEventMouseButton:
				if not mouse_gameplay:
					continue
				mouse_aim_active = true
			_buf[a] = _now()


## Virtual press (touch buttons, bot, tests).
func press(a: String) -> void:
	_buf[a] = _now()
	_virtual_held[a] = true


func release(a: String) -> void:
	_virtual_held[a] = false


func tap(a: String) -> void:
	_buf[a] = _now()


## Consume a buffered press if it happened within `window_ms`.
func take(a: String, window_ms := 150) -> bool:
	if not _buf.has(a):
		return false
	var ok: bool = _now() - int(_buf[a]) <= window_ms
	if ok or _now() - int(_buf[a]) > 600:
		_buf.erase(a)
	return ok


func held(a: String) -> bool:
	return bool(_virtual_held.get(a, false)) or (not demo_lock and Input.is_action_pressed(a))


func move_vector() -> Vector2:
	var v := Vector2.ZERO if demo_lock else Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if virtual_move.length() > v.length():
		v = virtual_move
	return v.limit_length(1.0)


## Screen-space movement converted to world space for the isometric camera.
func move_world() -> Vector3:
	var v := move_vector()
	var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
	var down := Vector3(sin(cam_yaw), 0, cos(cam_yaw))
	return right * v.x + down * v.y


func mouse_ground_point() -> Variant:
	if camera == null or not is_instance_valid(camera) or not mouse_gameplay:
		return null
	var vp := camera.get_viewport()
	if vp == null:
		return null
	var mp := vp.get_mouse_position()
	var o := camera.project_ray_origin(mp)
	var d := camera.project_ray_normal(mp)
	if absf(d.y) < 0.0001:
		return null
	var t := -o.y / d.y
	return o + d * t


func aim_world(from: Vector3, fallback: Vector3) -> Vector3:
	if virtual_aim.length() > 0.01:
		var va := virtual_aim
		va.y = 0
		return va.normalized()
	if demo_lock:
		var fb := fallback
		fb.y = 0
		return fb.normalized() if fb.length() > 0.01 else Vector3(0, 0, -1)
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.4:
		var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
		var down := Vector3(sin(cam_yaw), 0, cos(cam_yaw))
		return (right * stick.x + down * stick.y).normalized()
	if mouse_aim_active and mouse_gameplay:
		var p = mouse_ground_point()
		if p != null:
			var dir: Vector3 = p - from
			dir.y = 0
			if dir.length() > 0.15:
				return dir.normalized()
	var f := fallback
	f.y = 0
	return f.normalized() if f.length() > 0.01 else Vector3(0, 0, -1)
