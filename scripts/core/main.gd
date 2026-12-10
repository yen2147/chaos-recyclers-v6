extends Node
## App flow: 開始畫面 → 選 A/B/C → 戰場 → 結果 → 立即重來 / 換原型 / 選單.
## Every restart frees the whole session and rebuilds it (no leftover state).
## Writes one JSON playtest log per run to user://playtest_logs/.

const SessionScript = preload("res://scripts/core/session.gd")
const HudScript = preload("res://scripts/ui/hud.gd")
const TouchScript = preload("res://scripts/ui/touch_controls.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const TutorialScript = preload("res://scripts/core/tutorial.gd")

const PROTO_INFO := {
	"A": {"name": "磁暴拾荒者", "en": "MAGNET SCAVENGER", "tag": "把敵人和油桶抓起來當武器",
		"controls": "右鍵/E 抓取 → 左鍵 投擲 · Q 砸地\n不能抓重裝兵（但丟東西能讓它失衡）",
		"touch": "「抓取」抓起敵人或油桶 → 再按「投擲」\n「砸地」往腳邊砸"},
	"B": {"name": "爆破狂人", "en": "DEMOLITIONIST", "tag": "先佈置炸彈，再親手引爆",
		"controls": "右鍵/E 丟炸彈（3 顆）· Q 全部引爆\nF 黏著炸彈 · 攻擊可以踢自己的炸彈",
		"touch": "「炸彈」放炸彈（3 顆）→「引爆」\n「黏著彈」黏在敵人身上"},
	"C": {"name": "幻影刺客", "en": "PHANTOM ASSASSIN", "tag": "高速走位、穿越、連擊",
		"controls": "右鍵/E 幻影步：穿越敵人並留下印記\n攻擊印記爆發 · 抓準時機閃避＝完美閃避",
		"touch": "「幻影步」穿過敵人留下印記\n打印記爆發 · 抓準時機「閃避」"},
}

var session: Node = null
var tutorial: Node = null
var hud: Control = null
var touch: Control = null
var ui_root: Control
var screen: Control = null
var last_proto := "A"
var tester_id := ""
var last_log_path := ""
var state := "menu"   # menu | brief | play | pause | result | settings
var _run_index := 0
var _briefed := {}           # proto -> true once its how-to-play card was shown
var _brief_from_pause := false
var skip_brief := false      # tests / --proto launches go straight into play


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	ui_root = Control.new()
	UI.full_rect(ui_root)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.theme = UI.make_theme()
	layer.add_child(ui_root)
	Settings.apply_ui_scale(get_tree())
	_build_rotate_overlay()
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--proto="):
			skip_brief = true
			start_session(a.substr(8, 1))
			return
	show_menu()


# ---------------------------------------------------------------- flow

func _clear_screen() -> void:
	if screen != null and is_instance_valid(screen):
		screen.queue_free()
	screen = null


func _clear_session() -> void:
	if session != null and is_instance_valid(session):
		session.queue_free()
	session = null
	tutorial = null
	GameInput.demo_lock = false
	if hud != null and is_instance_valid(hud):
		hud.queue_free()
	hud = null
	if touch != null and is_instance_valid(touch):
		touch.queue_free()
	touch = null
	get_tree().paused = false
	Feel.reset()
	GameInput.reset()
	GameInput.mouse_gameplay = true


func start_session(proto: String) -> void:
	# First time a prototype is picked: the 新手教學 (demo + try) comes first.
	if not skip_brief and not _briefed.get(proto, false):
		_briefed[proto] = true
		start_tutorial(proto)
		return
	_open_session(proto, false)


## 新手教學: same arena and character, no waves / hazard; tutorial.gd drives it.
func start_tutorial(proto: String) -> void:
	_briefed[proto] = true
	_open_session(proto, true)


func _open_session(proto: String, tutorial_mode: bool) -> void:
	_clear_session()
	_clear_screen()
	last_proto = proto
	if not tutorial_mode:
		_run_index += 1
	if OS.has_feature("web") and Settings.is_touch_device() and DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
		_go_fullscreen()
	session = SessionScript.new()
	session.proto_id = proto
	if tutorial_mode:
		session.options = {"waves": false, "props": true, "hazard": false}
		session.tutorial_step = 99      # tutorial.gd owns all hints
	session.finished.connect(_on_finished)
	add_child(session)
	hud = HudScript.new()
	hud.session = session
	ui_root.add_child(hud)
	if Settings.touch_active():
		touch = TouchScript.new()
		touch.session = session
		ui_root.add_child(touch)
	state = "play"
	if tutorial_mode:
		tutorial = TutorialScript.new()
		tutorial.session = session
		tutorial.touch = touch
		tutorial.done.connect(_on_tutorial_done.bind(proto))
		session.add_child(tutorial)


func _on_tutorial_done(_skipped: bool, proto: String) -> void:
	_open_session.call_deferred(proto, false)


func show_menu() -> void:
	_clear_session()
	_clear_screen()
	state = "menu"
	screen = _build_menu()
	ui_root.add_child(screen)


func _unhandled_input(e: InputEvent) -> void:
	if state == "brief":
		return
	if e.is_action_pressed("pause"):
		if state == "play":
			_pause()
		elif state == "pause":
			_resume()
		elif state == "settings":
			_close_settings()
		get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed("restart") and (state == "result" or state == "pause" or state == "play"):
		_choose_next("retry")
		start_session(last_proto)
		get_viewport().set_input_as_handled()
		return
	if (state == "menu" or state == "result") and e is InputEventKey and e.pressed and not e.echo:
		var map := {KEY_1: "A", KEY_2: "B", KEY_3: "C"}
		if map.has(e.keycode) and not (get_viewport().gui_get_focus_owner() is LineEdit):
			if state == "result":
				_choose_next("switch_" + map[e.keycode] if map[e.keycode] != last_proto else "retry")
			start_session(map[e.keycode])
			get_viewport().set_input_as_handled()


func _pause() -> void:
	state = "pause"
	get_tree().paused = true
	Engine.time_scale = 1.0
	screen = _build_pause()
	ui_root.add_child(screen)


func _resume() -> void:
	_clear_screen()
	get_tree().paused = false
	state = "play"


func _on_finished(result: Dictionary) -> void:
	state = "result"
	last_log_path = _save_log(result)
	screen = _build_result(result)
	ui_root.add_child(screen)


# ---------------------------------------------------------------- logging

func _save_log(result: Dictionary) -> String:
	if Settings.test_mode:
		return ""
	DirAccess.make_dir_recursive_absolute("user://playtest_logs")
	var d := Time.get_datetime_dict_from_system()
	var stamp := "%04d%02d%02d_%02d%02d%02d" % [d.year, d.month, d.day, d.hour, d.minute, d.second]
	var path := "user://playtest_logs/%s_%s_run%d.json" % [stamp, result.get("proto", "X"), _run_index]
	var data := result.duplicate(true)
	data["tester_id"] = tester_id
	data["timestamp"] = Time.get_datetime_string_from_system()
	data["build"] = ProjectSettings.get_setting("application/config/version", "")
	data["input"] = "touch" if Settings.touch_active() else "pc"
	data["next_action"] = ""
	data["fun_rating"] = 0
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "  "))
		f.close()
	return path


func _patch_log(key: String, value) -> void:
	if last_log_path == "" or not FileAccess.file_exists(last_log_path):
		return
	var f := FileAccess.open(last_log_path, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if not (data is Dictionary):
		return
	if key == "next_action" and String(data.get("next_action", "")) != "":
		return
	data[key] = value
	var w := FileAccess.open(last_log_path, FileAccess.WRITE)
	w.store_string(JSON.stringify(data, "  "))
	w.close()


func _choose_next(action: String) -> void:
	if state == "result":
		_patch_log("next_action", action)


# ---------------------------------------------------------------- screens

func _center_panel(min_size: Vector2) -> Array:
	var root := Control.new()
	UI.full_rect(root)
	root.add_child(UI.dim_bg(0.8))
	var center := CenterContainer.new()
	UI.full_rect(center)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_size
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	return [root, v]


func _build_menu() -> Control:
	var root := Control.new()
	UI.full_rect(root)
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.08, 0.15)
	UI.full_rect(bg)
	root.add_child(bg)
	var scroll := ScrollContainer.new()
	UI.full_rect(scroll)
	root.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16 if Settings.touch_active() else 36)
	scroll.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(v)
	var compact := Settings.touch_active()   # phones: everything on one landscape screen
	v.add_child(UI.label("CHAOS RECYCLERS", 36 if compact else 56, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	if not compact:
		v.add_child(UI.label("亂鬥回收站 · V6 核心玩法驗證版（三原型比較）", 24, Color(0.85, 0.8, 0.95), HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UI.label("同一個戰場、同樣的四波敵人。選一個原型開始（鍵盤 1 / 2 / 3）。", 18, Color(0.7, 0.68, 0.8), HORIZONTAL_ALIGNMENT_CENTER))
	var touch_mode := compact
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 18)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(cards)
	var idx := 1
	for id in ["A", "B", "C"]:
		cards.add_child(_proto_card(id, idx))
		idx += 1
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	if not touch_mode:   # phones get no on-screen keyboard in the web build
		row.add_child(UI.label("測試者代號：", 18))
		var le := LineEdit.new()
		le.placeholder_text = "例如 T01（可留空）"
		le.text = tester_id
		le.custom_minimum_size = Vector2(220, 44)
		le.text_changed.connect(func(t): tester_id = t)
		row.add_child(le)
	elif OS.has_feature("web"):
		row.add_child(UI.button("全螢幕", _go_fullscreen, 22, 160))
	row.add_child(UI.button("設定", _open_settings, 20, 120))
	if not OS.has_feature("web"):
		row.add_child(UI.button("離開", func(): get_tree().quit(), 20, 120))
	if not compact:
		v.add_child(UI.label("通用操作：WASD 移動 · 滑鼠瞄準 · 左鍵 攻擊 · 空白鍵 閃避 · Esc 暫停 · R 立即重來（第一次選角色會先看新手教學示範）", 18, Color(0.75, 0.72, 0.85), HORIZONTAL_ALIGNMENT_CENTER, true))
	if not OS.has_feature("web"):
		v.add_child(UI.label("每場結果會存成紀錄檔：%s" % ProjectSettings.globalize_path("user://playtest_logs"), 14, Color(0.55, 0.52, 0.65), HORIZONTAL_ALIGNMENT_CENTER, true))
	return root


func _proto_card(id: String, idx: int) -> Control:
	var info: Dictionary = PROTO_INFO[id]
	var col: Color = UI.PROTO_COLORS[id]
	var p := PanelContainer.new()
	var touch_mode := Settings.touch_active()
	p.custom_minimum_size = Vector2(340, 0) if touch_mode else Vector2(340, 330)
	p.add_theme_stylebox_override("panel", UI.sb(Color(0.17, 0.14, 0.24), 16, 3, col))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	if touch_mode:
		v.add_child(UI.label("%s · %s" % [id, info["name"]], 28, Color.WHITE))
	else:
		v.add_child(UI.label("原型 %s" % id, 18, col))
		v.add_child(UI.label(info["name"], 34, Color.WHITE))
	if not touch_mode:
		v.add_child(UI.label(info["en"], 16, col.lightened(0.2)))
	v.add_child(UI.label("「%s」" % info["tag"], 20, Color(1, 0.92, 0.7), HORIZONTAL_ALIGNMENT_LEFT, true))
	var c := UI.label(info["touch"] if touch_mode else info["controls"], 18 if touch_mode else 16, Color(0.8, 0.78, 0.9), HORIZONTAL_ALIGNMENT_LEFT, true)
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(c)
	var b := UI.button("開始" if touch_mode else "開始  [%d]" % idx, start_session.bind(id), 26 if touch_mode else 22)
	if touch_mode:
		b.custom_minimum_size.y = 64
	var tb := UI.button("新手教學（示範）", start_tutorial.bind(id), 18)
	tb.add_theme_stylebox_override("normal", UI.sb(Color(0.13, 0.11, 0.19), 10, 2, col.darkened(0.2)))
	b.add_theme_stylebox_override("normal", UI.sb(col.darkened(0.45), 10, 2, col))
	v.add_child(b)
	v.add_child(tb)
	return p


func _build_pause() -> Control:
	var arr := _center_panel(Vector2(420, 0))
	var v: VBoxContainer = arr[1]
	v.add_child(UI.label("暫停", 40, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.button("繼續（Esc）", _resume))
	v.add_child(UI.button("重新開始（R）", func(): start_session(last_proto)))
	for id in ["A", "B", "C"]:
		if id != last_proto:
			v.add_child(UI.button("換成原型 %s %s" % [id, PROTO_INFO[id]["name"]], start_session.bind(id)))
	v.add_child(UI.button("怎麼玩？", _show_brief.bind(true)))
	v.add_child(UI.button("設定", _open_settings))
	v.add_child(UI.button("回主選單", show_menu))
	return arr[0]


func _build_result(r: Dictionary) -> Control:
	var arr := _center_panel(Vector2(760, 0))
	var v: VBoxContainer = arr[1]
	var titles := {"win": "勝利！全部波次清除", "lose": "倒下了", "timeout": "時間到"}
	var colors := {"win": Color(0.5, 1.0, 0.55), "lose": Color(1.0, 0.45, 0.4), "timeout": Color(1.0, 0.85, 0.4)}
	v.add_child(UI.label(titles.get(r["result"], ""), 40, colors.get(r["result"], Color.WHITE), HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.label("原型 %s · %s" % [r["proto"], r["proto_name"]], 22, UI.PROTO_COLORS[r["proto"]], HORIZONTAL_ALIGNMENT_CENTER))
	if r["result"] == "lose":
		v.add_child(UI.label("致命一擊：%s" % r.get("cause", "?"), 24, Color(1.0, 0.7, 0.6), HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UI.label(_death_tip(String(r.get("cause", ""))), 17, Color(0.85, 0.8, 0.9), HORIZONTAL_ALIGNMENT_CENTER, true))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	var kb: Dictionary = r.get("kills_by", {})
	var rows := [
		["時間", "%.1f 秒" % r["time"]], ["清除波數", "%d / %d" % [r["waves_cleared"], r["waves_total"]]],
		["擊倒", str(r["kills"])], ["剩餘 HP", str(int(r["hp_left"]))],
		["造成傷害", str(int(r["damage_dealt"]))], ["受到傷害", str(int(r["damage_taken"]))],
		["最高連擊", str(r["max_combo"])], ["閃避成功", str(r["dodges"])],
		["近戰擊倒", str(kb.get("melee", 0))], ["爆炸擊倒", str(kb.get("explosion", 0))],
		["投擲/撞擊擊倒", str(kb.get("throw", 0) + kb.get("slam", 0))], ["電網擊倒", str(kb.get("hazard", 0))],
		["連鎖擊倒", str(r["chain_kills"])], ["最長連鎖", str(int(r["max_chain"]) + 1 if r["explosions"] > 0 else 0)],
	]
	var ps: Dictionary = r.get("proto_stats", {})
	var ps_names := {"grabs": "抓取", "throws": "投擲", "slams": "砸地", "bombs_placed": "放置炸彈", "detonations": "引爆次數", "stickies": "黏著彈", "phantom_steps": "幻影步", "perfect_dodges": "完美閃避", "marks_popped": "印記爆發"}
	for k in ps.keys():
		rows.append([ps_names.get(k, k), str(ps[k])])
	for row in rows:
		grid.add_child(UI.label(row[0], 17, Color(0.7, 0.68, 0.8)))
		grid.add_child(UI.label(row[1], 19, Color.WHITE))
	# quick self-report (optional; stored in the log, never shown as "results")
	var rate_row := HBoxContainer.new()
	rate_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rate_row.add_theme_constant_override("separation", 6)
	v.add_child(rate_row)
	rate_row.add_child(UI.label("剛剛這場好玩嗎？（選填）", 17, Color(0.8, 0.78, 0.9)))
	var rated := UI.label("", 17, UI.ACCENT)
	for i in range(1, 6):
		rate_row.add_child(UI.button(str(i), _rate.bind(i, rated), 18, 44))
	rate_row.add_child(rated)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 10)
	v.add_child(btns)
	btns.add_child(UI.button("再來一次 [R]", _result_go.bind("retry", last_proto), 22, 200))
	var idx := 1
	for id in ["A", "B", "C"]:
		if id != last_proto:
			btns.add_child(UI.button("換 %s %s [%d]" % [id, PROTO_INFO[id]["name"], idx], _result_go.bind("switch_" + id, id), 18))
		idx += 1
	btns.add_child(UI.button("主選單", _result_go.bind("menu", ""), 18))
	return arr[0]


func _death_tip(cause: String) -> String:
	if cause.find("自爆兵") >= 0:
		return "提示：自爆兵靠近時地上會出現擴大的橘色圈，圈填滿就爆炸 — 離開圈或閃避。"
	if cause == "自己的爆炸":
		return "提示：自己的爆炸也會傷到自己（40%）。引爆前先離開地上的橘色範圍。"
	if cause.find("爆炸") >= 0:
		return "提示：油桶、炸彈、自爆兵的爆炸都會傷到所有人。"
	if cause == "電網地板":
		return "提示：中央電網閃黃燈＝即將通電。把敵人引上去，自己別站著。"
	if cause == "重裝兵":
		return "提示：重裝兵舉起時地上的紅圈填滿就會砸下。砸完有很長的破綻（藍圈）。"
	if cause == "噴射兵":
		return "提示：綠色瞄準線出現後會射出慢速彈，橫向移動或閃避即可躲開。"
	if cause == "追擊兵":
		return "提示：追擊兵蹲下（紅色長條）後會撲過來，往側面走或閃避。"
	return ""


# ---------------------------------------------------------------- settings

var _settings_prev := ""
var _rebind_action := ""
var _rebind_btns := {}


func _open_settings() -> void:
	_settings_prev = state
	if screen != null and is_instance_valid(screen):
		screen.visible = false
	var s := _build_settings()
	s.name = "Settings"
	ui_root.add_child(s)
	state = "settings"


func _close_settings() -> void:
	var s := ui_root.get_node_or_null("Settings")
	if s:
		s.queue_free()
	Settings.save_settings()
	Settings.apply_ui_scale(get_tree())
	state = _settings_prev
	if screen != null and is_instance_valid(screen):
		screen.visible = true
	if state == "menu":
		show_menu()


func _build_settings() -> Control:
	var arr := _center_panel(Vector2(720, 0))
	var v: VBoxContainer = arr[1]
	v.add_child(UI.label("設定", 36, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(_opt_row("畫質（卡頓就調低）", ["低", "中", "高"], Settings.quality, _set_quality))
	v.add_child(_opt_row("特效密度", ["低", "中", "高"], Settings.fx_density, func(i): Settings.fx_density = i))
	v.add_child(_slider_row("鏡頭震動", Settings.shake, func(x): Settings.shake = x))
	v.add_child(_slider_row("音量", Settings.volume, _set_volume))
	v.add_child(_opt_row("打擊停頓（Hitstop）", ["關", "開"], 1 if Settings.hitstop else 0, func(i): Settings.hitstop = i == 1))
	v.add_child(_opt_row("傷害數字", ["關", "開"], 1 if Settings.damage_numbers else 0, func(i): Settings.damage_numbers = i == 1))
	v.add_child(_opt_row("觸控介面（下一場生效）", ["自動", "開", "關"], Settings.touch_ui, func(i): Settings.touch_ui = i))
	v.add_child(UI.label("按鍵配置（點按鈕後按下新按鍵或滑鼠鍵）", 18, Color(0.8, 0.78, 0.9)))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	v.add_child(grid)
	_rebind_btns.clear()
	for a in Settings.REBINDABLE:
		grid.add_child(UI.label(Settings.ACTION_LABELS[a], 17))
		var b := UI.button(Settings.binding_text(a), _start_rebind.bind(a), 17, 120)
		_rebind_btns[a] = b
		grid.add_child(b)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	row.add_child(UI.button("重設按鍵", _reset_binds))
	row.add_child(UI.button("關閉（Esc）", _close_settings, 20, 180))
	return arr[0]


func _start_rebind(a: String) -> void:
	_rebind_action = a
	if _rebind_btns.has(a):
		_rebind_btns[a].text = "請按鍵…"


func _input(e: InputEvent) -> void:
	# The how-to-play card closes on any key / click / tap. Handled here, before
	# the GUI, because the card's own panel would otherwise swallow clicks.
	if state == "brief":
		var go: bool = (e is InputEventKey and e.pressed and not e.echo) \
			or (e is InputEventMouseButton and e.pressed) \
			or (e is InputEventScreenTouch and e.pressed) \
			or (e is InputEventJoypadButton and e.pressed)
		if go:
			_close_brief()
			get_viewport().set_input_as_handled()
		return
	if _rebind_action == "":
		return
	if (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed and e.button_index != MOUSE_BUTTON_LEFT):
		if e is InputEventKey and e.keycode == KEY_ESCAPE:
			_rebind_action = ""
			_refresh_binds()
		else:
			Settings.rebind(_rebind_action, e)
			_rebind_action = ""
			_refresh_binds()
		get_viewport().set_input_as_handled()


func _refresh_binds() -> void:
	for a in _rebind_btns.keys():
		if is_instance_valid(_rebind_btns[a]):
			_rebind_btns[a].text = Settings.binding_text(a)


func _opt_row(title: String, opts: Array, cur: int, cb: Callable) -> Control:
	var h := HBoxContainer.new()
	var l := UI.label(title, 18)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var ob := OptionButton.new()
	for o in opts:
		ob.add_item(o)
	ob.selected = cur
	ob.custom_minimum_size = Vector2(180, 40)
	ob.item_selected.connect(cb)
	h.add_child(ob)
	return h


func _slider_row(title: String, cur: float, cb: Callable) -> Control:
	var h := HBoxContainer.new()
	var l := UI.label(title, 18)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = cur
	s.custom_minimum_size = Vector2(240, 30)
	s.value_changed.connect(cb)
	h.add_child(s)
	return h


func _rate(i: int, lbl: Label) -> void:
	_patch_log("fun_rating", i)
	lbl.text = "已記錄 %d" % i


func _result_go(action: String, proto: String) -> void:
	_choose_next(action)
	if proto == "":
		show_menu()
	else:
		start_session(proto)


func _set_quality(i: int) -> void:
	Settings.quality = i
	Settings.apply_quality()


func _set_volume(x: float) -> void:
	Settings.volume = x
	Settings.apply_volume()


func _reset_binds() -> void:
	Settings.reset_bindings()
	_refresh_binds()


# ---------------------------------------------------------------- how to play

func _show_brief(from_pause: bool) -> void:
	_clear_screen()
	_brief_from_pause = from_pause
	state = "brief"
	get_tree().paused = true
	GameInput.reset()
	screen = _build_brief()
	ui_root.add_child(screen)


func _close_brief() -> void:
	_clear_screen()
	if _brief_from_pause:
		_pause()
		return
	get_tree().paused = false
	GameInput.reset()
	state = "play"


func _brief_rows(proto: String, touch: bool) -> Array:
	var k := func(a: String) -> String: return Settings.binding_text(a)
	var rows := [
		["移動", "左下搖桿" if touch else "WASD／方向鍵"],
		["攻擊", "「攻擊」按鈕（自動瞄準）" if touch else "%s（滑鼠瞄準，連按可連段）" % k.call("attack")],
		["閃避", "「閃避」按鈕" if touch else k.call("dash") + "（閃避的瞬間不會受傷）"],
	]
	match proto:
		"A":
			rows.append(["抓取", ("「抓取」按鈕" if touch else k.call("ability1")) + "：抓起前方的敵人、油桶或箱子"])
			rows.append(["投擲", ("再按「投擲」" if touch else k.call("attack")) + "：把抓著的東西丟出去，撞到敵人會造成傷害"])
			rows.append(["砸地", ("「砸地」按鈕" if touch else k.call("ability2")) + "：把抓著的東西往腳邊砸，打一圈"])
		"B":
			rows.append(["丟炸彈", ("「炸彈」按鈕" if touch else k.call("ability1")) + "：往前丟一顆遙控炸彈（最多 3 顆）"])
			rows.append(["引爆", ("「引爆」按鈕" if touch else k.call("ability2")) + "：所有炸彈一起爆炸"])
			rows.append(["黏著彈", ("「黏著彈」按鈕" if touch else k.call("ability3")) + "：黏在敵人身上，1.5 秒後爆炸"])
		"C":
			rows.append(["幻影步", ("「幻影步」按鈕" if touch else k.call("ability1")) + "：往前瞬移，穿過的敵人會被標上印記"])
			rows.append(["印記", "攻擊有印記的敵人 → 額外爆發傷害"])
			rows.append(["完美閃避", "敵人快打到你的瞬間閃避 → 慢動作＋攻擊變強"])
	return rows


func _build_brief() -> Control:
	var proto := last_proto
	var touch := Settings.touch_active()
	var info: Dictionary = PROTO_INFO[proto]
	var col: Color = UI.PROTO_COLORS[proto]
	var arr := _center_panel(Vector2(760, 0))
	var v: VBoxContainer = arr[1]
	v.add_child(UI.label("怎麼玩 — 原型 %s %s" % [proto, info["name"]], 32, col, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.label("目標：打倒 4 波敵人（共 28 隻）。HP 歸零或超過 4 分鐘就結束。", 19, Color(1, 0.92, 0.7), HORIZONTAL_ALIGNMENT_CENTER, true))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	for r in _brief_rows(proto, touch):
		grid.add_child(UI.label(r[0], 20, col.lightened(0.25)))
		var d := UI.label(r[1], 19, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, true)
		d.custom_minimum_size.x = 560
		grid.add_child(d)
	v.add_child(UI.label("小技巧：%s" % info["tag"] + ({"A": "，把自爆兵丟進敵人堆裡最划算。", "B": "，先把敵人引到炸彈旁再引爆，自己別站太近。", "C": "，穿過敵人留下印記，再回頭打。"}[proto]), 18, Color(0.85, 0.82, 0.95), HORIZONTAL_ALIGNMENT_CENTER, true))
	v.add_child(UI.label("看到紅色圓圈／紅線＝敵人要攻擊了，快離開 · 地板閃黃＝電網快通電 · 油桶被打到會爆炸", 16, Color(1.0, 0.65, 0.55), HORIZONTAL_ALIGNMENT_CENTER, true))
	v.add_child(UI.label("點一下畫面或按任意鍵開始" if not _brief_from_pause else "點一下畫面或按任意鍵返回", 22, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	return arr[0]


# Browser builds print FPS to the JS console every 5 s while playing, so slow
# machines can be diagnosed without a debugger (open DevTools → Console).
var _perf_t := 0.0

func _process(delta: float) -> void:
	_check_orientation()
	if state != "play" or not OS.has_feature("web"):
		return
	_perf_t += delta
	if _perf_t >= 5.0:
		_perf_t = 0.0
		print("[perf] fps=%d draw_calls=%d process_ms=%.1f physics_ms=%.1f" % [Engine.get_frames_per_second(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])


# ---------------------------------------------------------------- phones

var _rotate_overlay: Control


## Portrait phones: the arena is landscape, so ask the player to turn the phone
## (and pause a running fight) instead of showing a tiny strip of game.
func _build_rotate_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_rotate_overlay = ColorRect.new()
	(_rotate_overlay as ColorRect).color = Color(0.1, 0.08, 0.15)
	UI.full_rect(_rotate_overlay)
	_rotate_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	UI.full_rect(center)
	_rotate_overlay.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 24)
	center.add_child(v)
	v.add_child(UI.label("⟳", 120, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.label("請把手機橫過來", 56, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.label("（如果轉了沒反應，請關掉手機的「直向鎖定」）", 30, Color(0.75, 0.72, 0.85), HORIZONTAL_ALIGNMENT_CENTER))
	_rotate_overlay.visible = false
	layer.add_child(_rotate_overlay)


func is_portrait() -> bool:
	var s := get_viewport().get_visible_rect().size
	return s.y > s.x * 1.05


func _check_orientation() -> void:
	if _rotate_overlay == null:
		return
	var show := Settings.touch_active() and is_portrait()
	if show != _rotate_overlay.visible:
		_rotate_overlay.visible = show
		if show and state == "play":
			_pause()


## Web on Android: full screen + landscape lock (iPhone Safari ignores both;
## there the player rotates the phone or uses 「加入主畫面」).
func _go_fullscreen() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("setTimeout(function(){try{screen.orientation.lock('landscape').catch(function(){});}catch(e){}}, 300);", true)
