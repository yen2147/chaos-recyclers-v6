extends Camera3D
## Orthographic isometric follow camera with screen shake and a slight aim lead.

var target: Node3D = null
var dist := 30.0
var shake_amt := 0.0
var _focus := Vector3.ZERO
var bounds := Rect2(-6.5, -5.0, 13.0, 10.0)   # focus clamp (x, z)
var lead := 1.2


func _ready() -> void:
	projection = Camera3D.PROJECTION_ORTHOGONAL
	size = 17.0
	near = 0.5
	far = 80.0
	rotation_degrees = Vector3(-52.0, 45.0, 0.0)
	current = true
	Feel.camera = self
	GameInput.camera = self
	GameInput.cam_yaw = deg_to_rad(45.0)
	if target:
		_focus = target.global_position
	_place(Vector3.ZERO)


func add_shake(a: float) -> void:
	shake_amt = minf(1.2, maxf(shake_amt, a))


func _process(delta: float) -> void:
	if target != null and is_instance_valid(target):
		var goal := target.global_position
		if "aim" in target:
			goal += target.aim * lead
		goal.x = clampf(goal.x, bounds.position.x, bounds.end.x)
		goal.z = clampf(goal.z, bounds.position.y, bounds.end.y)
		_focus = _focus.lerp(goal, 1.0 - exp(-6.0 * delta))
	var off := Vector3.ZERO
	if shake_amt > 0.0:
		var t := Time.get_ticks_msec() * 0.06
		off = (global_transform.basis.x * sin(t * 1.7) + global_transform.basis.y * cos(t * 2.3)) * shake_amt * 0.35
		shake_amt = move_toward(shake_amt, 0.0, delta * 3.0)
	_place(off)


func _place(off: Vector3) -> void:
	global_position = _focus + global_transform.basis.z * dist + off
