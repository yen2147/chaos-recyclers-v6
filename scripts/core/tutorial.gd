extends Node
## 新手教學. Every prototype has its own list of steps. Each step runs twice:
##   1. 示範 — the game plays the move itself. Player input is locked and the
##      demo presses buttons through GameInput, exactly the path a real press
##      takes, so what you see is what your button does.
##   2. 換你 — the same goal, now done by the player (counted from the
##      prototype's own stats, so it cannot be "faked").
## The player never dies here (HP is refilled) and dummies respawn as needed.
## When every step is done, `done` fires and main starts the real fight.

signal done(skipped: bool)

const UI = preload("res://scripts/ui/ui_kit.gd")
const SPAWN := Vector3(0, 0, 6.5)
const N := Vector3(0, 0, -1)      # "forward" lane from the spawn point (open floor)

var session: Node3D
var touch: Control = null
var auto_practice := false        # tests: the demo also plays the 換你 part
var demo_only := false            # recordings: play every demo back to back

var steps: Array = []
var i := -1
var phase := ""                   # demo | try | ok | finishing | end
var t := 0.0
var _script: Array = []
var _sc_i := 0
var _tick: Callable = Callable()
var _base := 0.0
var _melee_hits := 0
var _dash_count := 0
var _was_dashing := false
var _slots := {}
var demo_ok := {}                 # step index -> demo reached the goal by itself

var _layer: CanvasLayer
var _phase_lbl: Label
var _title: Label
var _text: Label
var _skip_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Events.hit_landed.connect(_on_hit)
	steps = _steps_for(session.proto_id)
	_build_ui()
	_begin(0)


func _exit_tree() -> void:
	GameInput.demo_lock = false
	GameInput.reset()
	if touch != null and is_instance_valid(touch):
		touch.highlight = ""
	if Events.hit_landed.is_connected(_on_hit):
		Events.hit_landed.disconnect(_on_hit)


func p() -> Node3D:
	return session.player


# ---------------------------------------------------------------- flow

func _begin(idx: int) -> void:
	i = idx
	if i >= steps.size():
		_finish(false)
		return
	_start_demo()


func _start_demo() -> void:
	var s: Dictionary = steps[i]
	phase = "demo"
	t = 0.0
	GameInput.reset()
	GameInput.demo_lock = true
	var pl := p()
	pl.global_position = SPAWN
	pl.cur_vel = Vector3.ZERO
	pl.facing = N
	pl.aim = N
	_clear_hazards()
	_clear_dummies()
	_refill()
	if s.has("setup"):
		s["setup"].call()
	_base = _count(s["goal"][0])
	_script = s.get("demo", [])
	_sc_i = 0
	_tick = s.get("tick", Callable())
	_show("示範 %d/%d · 看就好，先不要操作" % [i + 1, steps.size()], s["title"], s["demo_text"], s.get("action", ""))


func _start_try() -> void:
	var s: Dictionary = steps[i]
	demo_ok[i] = _count(s["goal"][0]) - _base >= float(s["goal"][1])
	phase = "try"
	t = 0.0
	GameInput.reset()
	GameInput.demo_lock = false
	_refill()
	if s.has("setup"):
		s["setup"].call()
	_base = _count(s["goal"][0])
	_show("換你 %d/%d" % [i + 1, steps.size()], s["title"], _try_text(s), s.get("action", ""))
	if auto_practice:
		GameInput.demo_lock = true
		_script = s.get("demo", [])
		_sc_i = 0
		_tick = s.get("tick", Callable())


func _step_ok() -> void:
	phase = "ok"
	t = 0.0
	GameInput.reset()
	Sfx.play("perfect", -6.0, 1.2)
	_show("換你 %d/%d" % [i + 1, steps.size()], "做到了！", "完成：" + steps[i]["title"], "")


func _finish(skipped: bool) -> void:
	if phase == "end" or phase == "finishing":
		return
	GameInput.demo_lock = false
	GameInput.reset()
	if skipped:
		phase = "end"
		done.emit(true)
		return
	phase = "finishing"
	t = 0.0
	_show("新手教學完成", "準備開戰！", "接下來是正式的 4 波敵人。", "")


func skip() -> void:
	_finish(true)


func _physics_process(delta: float) -> void:
	if phase == "" or phase == "end":
		return
	t += delta
	var pl := p()
	if pl == null or not is_instance_valid(pl):
		return
	pl.hp = pl.max_hp
	var dashing: bool = pl.dash_t > 0.0
	if dashing and not _was_dashing:
		_dash_count += 1
	_was_dashing = dashing
	match phase:
		"finishing":
			if t >= 1.6:
				phase = "end"
				done.emit(false)
		"demo":
			_run_script()
			if t >= float(steps[i].get("len", 3.0)):
				if demo_only:
					stop()
					_begin(i + 1)
				else:
					_start_try()
		"try":
			if auto_practice:
				_run_script()
				if t > float(steps[i].get("len", 3.0)) + 4.0:   # demo could not do it: report and move on
					_step_ok()
			if steps[i].has("setup") and fmod(t, 1.0) < delta:
				steps[i]["setup"].call()      # respawn targets that were used up
			var g: Array = steps[i]["goal"]
			if _count(g[0]) - _base >= float(g[1]):
				_step_ok()
		"ok":
			if t >= 1.1:
				_begin(i + 1)


func _run_script() -> void:
	while _sc_i < _script.size() and t >= float(_script[_sc_i][0]):
		_script[_sc_i][1].call()
		_sc_i += 1
	if _tick.is_valid():
		_tick.call()


func _on_hit(_target: Node, h: Dictionary) -> void:
	if h.get("source") == p() and String(h.get("kind", "")) == "melee":
		_melee_hits += 1


func _count(key: String) -> float:
	var pl := p()
	match key:
		"move":
			return pl.move_dist
		"melee":
			return _melee_hits
		"dash":
			return _dash_count
	return float(pl.get(key)) if key in pl else 0.0


func _refill() -> void:
	var pl := p()
	pl.dash_cd_t = 0.0
	for k in ["step_cd", "sticky_cd", "grab_cd"]:
		if k in pl:
			pl.set(k, 0.0)
	if "charges" in pl:
		pl.charges = pl.MAX_CHARGES


## Each step starts on a clean floor: last step's dummies and bombs go away.
func _clear_dummies() -> void:
	var pl := p()
	if "held" in pl and pl.held != null:
		if is_instance_valid(pl.held) and not pl.held.is_in_group("enemies"):
			pl.held.release_at(pl.global_position + Vector3(1.2, 0, 0))   # a barrel / crate: put it down
		pl.held = null
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	for b in get_tree().get_nodes_in_group("bombs"):
		b.queue_free()
	if "bombs" in pl:
		pl.bombs.clear()
	_slots.clear()


func _clear_hazards() -> void:
	for pr in get_tree().get_nodes_in_group("projectiles"):
		pr.queue_free()


# ---------------------------------------------------------------- demo helpers

## World direction → the screen-space stick vector GameInput expects.
func _screen(dir: Vector3) -> Vector2:
	var yaw: float = GameInput.cam_yaw
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var down := Vector3(sin(yaw), 0, cos(yaw))
	return Vector2(dir.dot(right), dir.dot(down)).limit_length(1.0)


func walk(dir: Vector3) -> void:
	GameInput.virtual_move = _screen(dir.normalized())


func stop() -> void:
	GameInput.virtual_move = Vector2.ZERO


func aim_dir(dir: Vector3) -> void:
	GameInput.virtual_aim = dir.normalized()


func aim_at(slot: String) -> void:
	var e = _slots.get(slot)
	if e != null and is_instance_valid(e):
		var d: Vector3 = e.global_position - p().global_position
		d.y = 0
		if d.length() > 0.05:
			GameInput.virtual_aim = d.normalized()


func press(a: String) -> void:
	GameInput.tap(a)
	if touch != null and is_instance_valid(touch):
		touch.pulse(a)


func dummy(slot: String, kind: String, pos: Vector3, ai := false) -> void:
	var e = _slots.get(slot)
	if e != null and is_instance_valid(e) and not e.dead:
		return
	_slots[slot] = session.spawn_enemy(kind, pos, ai)


func _alive(slot: String) -> Node3D:
	var e = _slots.get(slot)
	return e if e != null and is_instance_valid(e) and not e.dead else null


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 11
	add_child(_layer)
	var root := Control.new()
	UI.full_rect(root)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.sb(Color(0.08, 0.06, 0.13, 0.88), 14, 3, UI.PROTO_COLORS[session.proto_id]))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -310
	panel.offset_right = 310
	panel.offset_top = 6
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	panel.add_child(v)
	_phase_lbl = UI.label("", 16, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_phase_lbl)
	_title = UI.label("", 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_title)
	_text = UI.label("", 19, Color(0.92, 0.9, 1.0), HORIZONTAL_ALIGNMENT_CENTER, true)
	_text.custom_minimum_size.x = 580
	v.add_child(_text)
	_skip_btn = UI.button("跳過教學", skip, 18, 130)
	_skip_btn.anchor_left = 1.0
	_skip_btn.anchor_right = 1.0
	_skip_btn.offset_left = -150
	_skip_btn.offset_right = -14
	_skip_btn.offset_top = 14
	_skip_btn.offset_bottom = 58
	_skip_btn.focus_mode = Control.FOCUS_NONE
	root.add_child(_skip_btn)


func _show(phase_text: String, title: String, text: String, action: String) -> void:
	_phase_lbl.text = phase_text
	_title.text = title
	_text.text = text
	if touch != null and is_instance_valid(touch):
		touch.highlight = action if phase != "ok" else ""


func current_text() -> String:
	return "%s | %s | %s" % [_phase_lbl.text, _title.text, _text.text]


# ---------------------------------------------------------------- wording

func _k(a: String) -> String:
	if Settings.touch_active():
		var names := {"attack": "「攻擊」", "dash": "「閃避」"}
		if names.has(a):
			return names[a]
		for s in p().ability_status():
			if s["action"] == a:
				return "「%s」" % String(s["label"]).split("×")[0]
		return a
	return "【%s】" % Settings.binding_text(a)


func _try_text(s: Dictionary) -> String:
	return s["try_text"].call() if s["try_text"] is Callable else String(s["try_text"])


# ---------------------------------------------------------------- steps

func _common_steps() -> Array:
	var touch_on := Settings.touch_active()
	return [
		{"title": "移動", "goal": ["move", 4.0], "len": 2.6,
			"demo_text": "角色會走一圈。" + ("左半邊螢幕按住拖曳＝移動。" if touch_on else "WASD／方向鍵＝移動。"),
			"try_text": "換你走走看（走一小段就好）" + ("：左半邊螢幕按住拖曳" if touch_on else "：WASD"),
			"demo": [[0.2, walk.bind(Vector3(1, 0, -1))], [0.9, walk.bind(Vector3(-1, 0, -1))], [1.6, walk.bind(Vector3(0, 0, 1))], [2.3, stop]]},
		{"title": "攻擊", "action": "attack", "goal": ["melee", 1.0], "len": 2.8,
			"setup": func(): dummy("a", "chaser", SPAWN + N * 1.7),
			"demo_text": "前面有一隻不會動的練習用敵人。按 %s 連續攻擊。" % _k("attack"),
			"try_text": func(): return "換你：靠近敵人，按 %s 打到它" % _k("attack") + ("（會自動瞄準）" if Settings.touch_active() else "（滑鼠決定方向）"),
			"demo": [[0.8, aim_at.bind("a")], [0.9, press.bind("attack")], [1.25, press.bind("attack")], [1.6, press.bind("attack")]]},
		{"title": "閃避", "action": "dash", "goal": ["dash", 1.0], "len": 1.8,
			"demo_text": "按 %s 往移動方向衝一段，衝刺的瞬間不會受傷。" % _k("dash"),
			"try_text": func(): return "換你：按 %s 閃避一次" % _k("dash"),
			"demo": [[0.4, walk.bind(Vector3(1, 0, 0))], [0.55, press.bind("dash")], [1.0, stop]]},
	]


func _steps_for(proto: String) -> Array:
	var arr := _common_steps()
	match proto:
		"A":
			arr.append({"title": "抓取 → 投擲", "action": "ability1", "goal": ["throws", 1.0], "len": 3.4,
				"setup": func():
					dummy("near", "chaser", SPAWN + N * 3.0)
					dummy("far", "chaser", SPAWN + N * 8.0),
				"demo_text": "按 %s 把前面的敵人抓起來，再按 %s 把它丟向後面那隻。" % [_k("ability1"), _k("attack")],
				"try_text": func(): return "換你：%s 抓起敵人（或油桶、箱子）→ %s 丟出去" % [_k("ability1"), _k("attack")],
				"demo": [[0.9, aim_at.bind("near")], [1.0, press.bind("ability1")], [1.9, aim_at.bind("far")], [2.2, press.bind("attack")]]})
			arr.append({"title": "砸地", "action": "ability2", "goal": ["slams", 1.0], "len": 3.0,
				"setup": func():
					dummy("near", "chaser", SPAWN + N * 3.0)
					dummy("l", "chaser", SPAWN + Vector3(-1.6, 0, -0.4))
					dummy("r", "chaser", SPAWN + Vector3(1.6, 0, -0.4)),
				"demo_text": "抓著東西時按 %s，往自己腳邊砸，周圍一圈都會被打到。" % _k("ability2"),
				"try_text": func(): return "換你：先 %s 抓起東西，再按 %s 砸地" % [_k("ability1"), _k("ability2")],
				"demo": [[0.9, aim_at.bind("near")], [1.0, press.bind("ability1")], [1.9, press.bind("ability2")]]})
		"B":
			arr.append({"title": "丟炸彈", "action": "ability1", "goal": ["bombs_placed", 1.0], "len": 2.4,
				"setup": func():
					dummy("c1", "chaser", SPAWN + N * 3.4 + Vector3(-0.7, 0, 0))
					dummy("c2", "chaser", SPAWN + N * 3.4 + Vector3(0.7, 0, 0)),
				"demo_text": "按 %s 往前丟遙控炸彈（最多 3 顆）。丟出去不會馬上爆。" % _k("ability1"),
				"try_text": func(): return "換你：按 %s 丟一顆炸彈" % _k("ability1"),
				"demo": [[0.8, aim_dir.bind(N)], [0.9, press.bind("ability1")], [1.5, press.bind("ability1")]]})
			arr.append({"title": "引爆", "action": "ability2", "goal": ["detonations", 1.0], "len": 3.0,
				"setup": func():
					dummy("c1", "chaser", SPAWN + N * 3.4 + Vector3(-0.7, 0, 0))
					dummy("c2", "chaser", SPAWN + N * 3.4 + Vector3(0.7, 0, 0)),
				"demo_text": "按 %s，場上所有炸彈一起爆炸。自己別站太近，也會炸到自己。" % _k("ability2"),
				"try_text": func(): return "換你：先 %s 丟炸彈，再按 %s 引爆" % [_k("ability1"), _k("ability2")],
				"demo": [[0.8, aim_dir.bind(N)], [0.9, press.bind("ability1")], [1.6, walk.bind(Vector3(0, 0, 1))], [2.0, stop], [2.1, press.bind("ability2")]]})
			arr.append({"title": "黏著彈", "action": "ability3", "goal": ["stickies", 1.0], "len": 3.2,
				"setup": func(): dummy("s", "chaser", SPAWN + N * 3.0),
				"demo_text": "按 %s 丟黏著彈，黏在敵人身上，1.5 秒後自己爆炸（冷卻 5 秒）。" % _k("ability3"),
				"try_text": func(): return "換你：對著敵人按 %s" % _k("ability3"),
				"demo": [[0.8, aim_at.bind("s")], [0.9, press.bind("ability3")]]})
		"C":
			arr.append({"title": "幻影步", "action": "ability1", "goal": ["steps", 1.0], "len": 2.2,
				"setup": func(): dummy("m", "chaser", SPAWN + N * 3.0),
				"demo_text": "按 %s 往前瞬移 6 公尺，穿過的敵人會被標上紫色印記。" % _k("ability1"),
				"try_text": func(): return "換你：對著敵人按 %s 穿過去" % _k("ability1"),
				"demo": [[0.8, aim_dir.bind(N)], [0.9, press.bind("ability1")]]})
			arr.append({"title": "印記爆發", "action": "attack", "goal": ["marks_popped", 1.0], "len": 4.0,
				"setup": func(): dummy("m", "chaser", SPAWN + N * 3.0),
				"tick": _approach_attack.bind("m", 1.3),
				"demo_text": "幻影步穿過敵人後，回頭攻擊有印記的敵人 → 額外爆發傷害。",
				"try_text": func(): return "換你：%s 穿過敵人，再回頭按 %s 打它" % [_k("ability1"), _k("attack")],
				"demo": [[0.8, aim_dir.bind(N)], [0.9, press.bind("ability1")]]})
			arr.append({"title": "完美閃避", "action": "dash", "goal": ["perfects", 1.0], "len": 7.0,
				"setup": func(): dummy("atk", "chaser", SPAWN + N * 4.0, true),
				"tick": _perfect_dodge_demo.bind("atk"),
				"demo_text": "這隻敵人會攻擊。看到紅線（它要衝過來了）的瞬間按 %s → 慢動作，攻擊變強。" % _k("dash"),
				"try_text": func(): return "換你：等它出現紅線，快撞到你時按 %s（可以多試幾次）" % _k("dash")})
	return arr


## C 印記爆發 demo: after the step, walk back to the marked dummy and hit it.
func _approach_attack(slot: String, start_t: float) -> void:
	if t < start_t:
		return
	var e := _alive(slot)
	if e == null:
		stop()
		return
	var d: Vector3 = e.global_position - p().global_position
	d.y = 0
	if d.length() > 1.5:
		walk(d)
		GameInput.virtual_aim = Vector3.ZERO
	else:
		stop()
		GameInput.virtual_aim = d.normalized()
		if fmod(t, 0.35) < get_physics_process_delta_time():
			press("attack")


## C 完美閃避 demo: stand still, dash into the lunge while the enemy winds up.
func _perfect_dodge_demo(slot: String) -> void:
	var e := _alive(slot)
	if e == null:
		return
	var d: Vector3 = e.global_position - p().global_position
	d.y = 0
	if d.length() > 0.05:
		GameInput.virtual_aim = d.normalized()
	if e.state == e.S.WINDUP and e.state_t >= 0.4 and p().dash_cd_t <= 0.0 and p().dash_t <= 0.0:
		press("dash")
