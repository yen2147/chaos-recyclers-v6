extends Control
## Touch overlay: dynamic left joystick + large right-side attack button and only
## the abilities this prototype needs. Feeds GameInput (same path as keyboard).
## On desktop it can be forced on (設定 → 觸控介面: 開) and driven with the mouse
## for layout testing; real-device testing is still required.

var session: Node = null
var _joy_id := -1
var _joy_origin := Vector2.ZERO
var _joy_pos := Vector2.ZERO
var _btn_touch := {}      # touch index -> action
var buttons: Array = []   # [{action, label, center, radius}]
var _mouse_as_touch := false
var highlight := ""       # 新手教學: action whose button gets a pulsing yellow ring
var _pulse := {}          # action -> seconds left of a "pressed by the demo" flash
const MOUSE_ID := 999


func _ready() -> void:
	UI_full()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mouse_as_touch = not DisplayServer.is_touchscreen_available()
	GameInput.mouse_gameplay = false
	get_viewport().size_changed.connect(_layout)
	_layout()


func UI_full() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _exit_tree() -> void:
	GameInput.mouse_gameplay = true
	GameInput.virtual_move = Vector2.ZERO


func _layout() -> void:
	var vr := get_viewport_rect().size
	var u := minf(vr.x, vr.y)
	var big := u * 0.13
	var small := u * 0.085
	var base := Vector2(vr.x - big * 1.35, vr.y - big * 1.4)
	buttons = [{"action": "attack", "label": "攻擊", "center": base, "radius": big}]
	var labels := {"dash": "閃避"}
	if session != null and session.player != null:
		for s in session.player.ability_status():
			labels[s["action"]] = s["label"]
	# ability buttons on an arc left/above the attack button (all inside the screen)
	var ring := []
	for deg in [195.0, 155.0, 117.0, 80.0]:
		ring.append(Vector2(cos(deg_to_rad(deg)), -sin(deg_to_rad(deg))) * 2.3)
	var acts := ["dash", "ability1", "ability2", "ability3"]
	var i := 0
	for a in acts:
		if not labels.has(a):
			continue
		buttons.append({"action": a, "label": labels[a], "center": base + ring[i] * big, "radius": small})
		i += 1
	queue_redraw()


func _input(e: InputEvent) -> void:
	if not visible:
		return
	if e is InputEventScreenTouch:
		_touch(e.index, e.position, e.pressed)
	elif e is InputEventScreenDrag:
		_drag(e.index, e.position)
	elif _mouse_as_touch and e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_touch(MOUSE_ID, e.position, e.pressed)
	elif _mouse_as_touch and e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_drag(MOUSE_ID, e.position)


func pulse(action: String) -> void:
	_pulse[action] = 0.25
	queue_redraw()


func _touch(id: int, pos: Vector2, pressed: bool) -> void:
	if get_tree().paused or (pressed and GameInput.demo_lock):
		return
	if pressed:
		for b in buttons:
			if pos.distance_to(b["center"]) <= b["radius"] * 1.15:
				_btn_touch[id] = b["action"]
				GameInput.press(b["action"])
				queue_redraw()
				return
		if pos.x < get_viewport_rect().size.x * 0.5 and _joy_id == -1:
			_joy_id = id
			_joy_origin = pos
			_joy_pos = pos
			queue_redraw()
	else:
		if _btn_touch.has(id):
			GameInput.release(_btn_touch[id])
			_btn_touch.erase(id)
		if id == _joy_id:
			_joy_id = -1
			GameInput.virtual_move = Vector2.ZERO
		queue_redraw()


func _drag(id: int, pos: Vector2) -> void:
	if id != _joy_id:
		return
	_joy_pos = pos
	var r := minf(get_viewport_rect().size.x, get_viewport_rect().size.y) * 0.12
	var v := (pos - _joy_origin) / r
	GameInput.virtual_move = v.limit_length(1.0) if v.length() > 0.15 else Vector2.ZERO
	queue_redraw()


func _process(_d: float) -> void:
	for k in _pulse.keys():
		_pulse[k] -= _d
		if _pulse[k] <= 0.0:
			_pulse.erase(k)
	# refresh labels (A's grab/throw label changes)
	if session != null and session.player != null and buttons.size() > 1:
		var st: Array = session.player.ability_status()
		for s in st:
			for b in buttons:
				if b["action"] == s["action"]:
					b["label"] = s["label"] + ("×%d" % int(s["charges"]) if s.get("id", "") == "bomb" else "")
					b["ratio"] = s["ratio"]
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	if _joy_id != -1:
		var r := minf(get_viewport_rect().size.x, get_viewport_rect().size.y) * 0.12
		draw_circle(_joy_origin, r, Color(1, 1, 1, 0.12))
		draw_arc(_joy_origin, r, 0, TAU, 48, Color(1, 1, 1, 0.4), 3)
		var k := _joy_origin + (_joy_pos - _joy_origin).limit_length(r)
		draw_circle(k, r * 0.42, Color(1, 1, 1, 0.45))
	else:
		var vr := get_viewport_rect().size
		draw_string(font, Vector2(40, vr.y - 40), "← 左半邊拖曳移動", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.35))
	for b in buttons:
		var held: bool = _btn_touch.values().has(b["action"]) or _pulse.has(b["action"])
		var ready: bool = float(b.get("ratio", 1.0)) >= 0.999
		var col := Color(1, 1, 1, 0.38 if held else 0.2)
		if not ready:
			col = Color(0.5, 0.5, 0.55, 0.18)
		draw_circle(b["center"], b["radius"], col)
		draw_arc(b["center"], b["radius"], 0, TAU, 48, Color(1, 1, 1, 0.6), 3)
		if not ready:
			draw_arc(b["center"], b["radius"] - 4, -PI / 2, -PI / 2 + TAU * float(b.get("ratio", 1.0)), 48, Color(1.0, 0.8, 0.3, 0.9), 6)
		if b["action"] == highlight:
			var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
			draw_arc(b["center"], b["radius"] + 6 + 6 * k, 0, TAU, 48, Color(1.0, 0.85, 0.2, 0.6 + 0.4 * k), 5)
		var fs := int(b["radius"] * (0.42 if b["action"] == "attack" else 0.5))
		var tw := font.get_string_size(b["label"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, b["center"] + Vector2(-tw * 0.5, fs * 0.35), b["label"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.95))
