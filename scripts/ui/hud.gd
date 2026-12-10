extends Control
## In-run HUD: HP, wave / timer / enemies, ability slots with cooldowns,
## combo counter, tutorial hint, world-anchored callouts, off-screen enemy arrows.

const UI = preload("res://scripts/ui/ui_kit.gd")

var session: Node = null
var _hp_bar: ProgressBar
var _hp_label: Label
var _name_label: Label
var _wave_label: Label
var _time_label: Label
var _hint_label: Label
var _combo_label: Label
var _slots_box: HBoxContainer
var _slots := {}
var _callouts: Array = []
var _hint_t := 0.0
var _wave_banner: Label
var _banner_t := 0.0
var _hazard_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full_rect(self)
	var top := HBoxContainer.new()
	top.position = Vector2(20, 16)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(left)
	var col: Color = UI.PROTO_COLORS.get(session.proto_id, Color.WHITE)
	_name_label = UI.label("%s  %s" % [session.proto_id, session.PROTO_NAMES[session.proto_id]], 22, col)
	left.add_child(_name_label)
	_hp_bar = ProgressBar.new()
	_hp_bar.custom_minimum_size = Vector2(300, 26)
	_hp_bar.show_percentage = false
	_hp_bar.max_value = 100
	var fill := UI.sb(Color(0.35, 0.95, 0.45), 6)
	_hp_bar.add_theme_stylebox_override("fill", fill)
	_hp_bar.add_theme_stylebox_override("background", UI.sb(Color(0.15, 0.1, 0.15, 0.9), 6, 2, Color(0.05, 0.03, 0.08)))
	left.add_child(_hp_bar)
	_hp_label = UI.label("100 / 100", 16)
	_hp_label.position = Vector2(10, 2)
	_hp_bar.add_child(_hp_label)

	_wave_label = UI.label("", 26, Color(1, 0.9, 0.5), HORIZONTAL_ALIGNMENT_CENTER)
	_wide(_wave_label, 0.0, 12, 46)
	add_child(_wave_label)
	_time_label = UI.label("", 18, Color(0.85, 0.85, 0.95), HORIZONTAL_ALIGNMENT_CENTER)
	_wide(_time_label, 0.0, 46, 72)
	add_child(_time_label)
	_hazard_label = UI.label("", 18, Color(1.0, 0.85, 0.2), HORIZONTAL_ALIGNMENT_CENTER)
	_wide(_hazard_label, 0.0, 74, 100)
	add_child(_hazard_label)

	_hint_label = UI.label("", 24, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER)
	_wide(_hint_label, 1.0, -170, -136)
	add_child(_hint_label)

	_combo_label = UI.label("", 44, Color(1, 0.85, 0.3), HORIZONTAL_ALIGNMENT_RIGHT)
	_combo_label.anchor_left = 1.0
	_combo_label.anchor_right = 1.0
	_combo_label.offset_left = -300
	_combo_label.offset_right = -24
	_combo_label.offset_top = 110
	add_child(_combo_label)

	_wave_banner = UI.label("", 64, Color(1, 0.85, 0.3), HORIZONTAL_ALIGNMENT_CENTER)
	_wide(_wave_banner, 0.3, 0, 80)
	_wave_banner.modulate.a = 0
	add_child(_wave_banner)

	_slots_box = HBoxContainer.new()
	_slots_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_slots_box.position = Vector2(-260, -110)
	_slots_box.add_theme_constant_override("separation", 12)
	_slots_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_slots_box)

	Events.hint.connect(_on_hint)
	Events.wave_started.connect(_on_wave)
	Events.callout.connect(_on_callout)
	Events.hazard_state.connect(_on_hazard)


func _wide(l: Control, anchor_y: float, top: float, bottom: float) -> void:
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = anchor_y
	l.anchor_bottom = anchor_y
	l.offset_left = 0
	l.offset_right = 0
	l.offset_top = top
	l.offset_bottom = bottom
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _on_hint(t: String) -> void:
	_hint_label.text = t
	_hint_t = 0.0


func _on_wave(i: int, total: int) -> void:
	_wave_banner.text = "第 %d / %d 波" % [i + 1, total]
	_banner_t = 1.6


func _on_hazard(s: String) -> void:
	_hazard_label.text = "⚠ 電網即將通電" if s == "warn" else ("⚡ 電網通電中" if s == "on" else "")


func _on_callout(text: String, color: Color, world_pos: Vector3) -> void:
	var l := UI.label(text, 34, color, HORIZONTAL_ALIGNMENT_CENTER)
	l.custom_minimum_size.x = 300
	add_child(l)
	_callouts.append({"node": l, "pos": world_pos, "t": 0.0})


func _make_slot(st: Dictionary) -> Dictionary:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(110, 74)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var key := UI.label("", 14, Color(1.0, 0.85, 0.35), HORIZONTAL_ALIGNMENT_CENTER)
	var nm := UI.label("", 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(80, 8)
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.add_theme_stylebox_override("fill", UI.sb(UI.PROTO_COLORS.get(session.proto_id, Color.WHITE), 3))
	bar.add_theme_stylebox_override("background", UI.sb(Color(0.1, 0.08, 0.12), 3))
	v.add_child(key)
	v.add_child(nm)
	v.add_child(bar)
	_slots_box.add_child(p)
	return {"panel": p, "key": key, "name": nm, "bar": bar}


func _process(delta: float) -> void:
	if session == null or not is_instance_valid(session) or session.player == null:
		return
	var p = session.player
	_hp_bar.max_value = p.max_hp
	_hp_bar.value = p.hp
	_hp_label.text = "%d / %d" % [int(ceil(p.hp)), int(p.max_hp)]
	var fill: StyleBoxFlat = _hp_bar.get_theme_stylebox("fill")
	fill.bg_color = Color(0.35, 0.95, 0.45) if p.hp > 35 else Color(1.0, 0.35, 0.3)
	var tutorial_mode: bool = not session.options.get("waves", true)
	_wave_label.visible = not tutorial_mode      # the tutorial panel owns the top of the screen
	_time_label.visible = not tutorial_mode
	_hp_bar.visible = not tutorial_mode           # HP is refilled in the tutorial anyway
	_hp_label.visible = not tutorial_mode
	_name_label.visible = not tutorial_mode
	if session.wave_i >= 0:
		_wave_label.text = "第 %d / %d 波  ·  敵人 %d" % [session.wave_i + 1, session.WAVES.size(), session.enemies_alive()]
	else:
		_wave_label.text = "準備…"
	var remain := maxf(0.0, session.TIME_CAP - session.time)
	_time_label.text = "%d:%02d" % [int(remain) / 60, int(remain) % 60]
	# hint fades after a while (but tutorial hints persist until done)
	_hint_t += delta
	# combo
	if p.hit_combo >= 3:
		_combo_label.text = "%d 連擊" % p.hit_combo
		if session.proto_id == "C":
			_combo_label.text += "\n傷害 +%d%%" % int(minf(p.hit_combo, 20) * 2)
		_combo_label.modulate.a = 1.0
	else:
		_combo_label.modulate.a = move_toward(_combo_label.modulate.a, 0.0, delta * 3.0)
	# wave banner
	if _banner_t > 0.0:
		_banner_t -= delta
		_wave_banner.modulate.a = clampf(_banner_t * 2.0, 0.0, 1.0)
	# ability slots
	var st: Array = p.ability_status()
	for s in st:
		var id: String = s["id"]
		if not _slots.has(id):
			_slots[id] = _make_slot(s)
		var slot: Dictionary = _slots[id]
		slot["key"].text = "觸控" if Settings.touch_active() else Settings.binding_text(s["action"])
		var label: String = s["label"]
		if int(s.get("charges", -1)) >= 0 and id != "detonate":
			label += " ×%d" % int(s["charges"])
		elif id == "detonate":
			label += " (%d)" % int(s["charges"])
		slot["name"].text = label
		slot["bar"].value = float(s["ratio"])
		var ready: bool = float(s["ratio"]) >= 0.999
		slot["panel"].modulate = Color(1, 1, 1, 1) if ready or s.get("active", false) else Color(0.6, 0.6, 0.65, 0.9)
	_slots_box.position.x = size.x * 0.5 - _slots_box.size.x * 0.5
	_slots_box.visible = not Settings.touch_active()   # touch buttons show cooldowns themselves
	# callouts
	var cam: Camera3D = session.camera
	for c in _callouts.duplicate():
		c["t"] += delta
		var n: Label = c["node"]
		if c["t"] > 1.0 or cam == null:
			n.queue_free()
			_callouts.erase(c)
			continue
		var sp := cam.unproject_position(c["pos"] + Vector3(0, 2.5, 0))
		n.position = sp - Vector2(150, 40 + c["t"] * 40.0)
		n.modulate.a = 1.0 - maxf(0.0, c["t"] - 0.6) / 0.4
	queue_redraw()


func _draw() -> void:
	# off-screen enemy arrows
	if session == null or not is_instance_valid(session) or session.camera == null:
		return
	var cam: Camera3D = session.camera
	var vr := get_viewport_rect().size
	var margin := 28.0
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.dead:
			continue
		var sp := cam.unproject_position(e.global_position + Vector3(0, 0.8, 0))
		if sp.x >= 0 and sp.y >= 0 and sp.x <= vr.x and sp.y <= vr.y:
			continue
		var c := vr * 0.5
		var d := (sp - c).normalized()
		var p := Vector2(clampf(sp.x, margin, vr.x - margin), clampf(sp.y, margin, vr.y - margin))
		var col := Color(1, 0.35, 0.3) if e.kind != "bomber" else Color(1.0, 0.8, 0.2)
		var pts := PackedVector2Array([p + d * 16, p + d.orthogonal() * 10 - d * 6, p - d.orthogonal() * 10 - d * 6])
		draw_colored_polygon(pts, col)
