extends Node
## Player settings + rebindable input map. All gameplay input goes through named
## actions, so keyboard / mouse / gamepad / touch all call the same behaviours.

const PATH := "user://settings.cfg"

var fx_density := 2          # 0 低 / 1 中 / 2 高
var quality := 2             # 畫質 0 低 / 1 中 / 2 高 (3D render resolution + MSAA)
var shake := 1.0             # 0..1
var hitstop := true
var damage_numbers := true
var touch_ui := 0            # 0 自動 / 1 開 / 2 關
var volume := 0.8
var test_mode := false       # set by automated tests: no hitstop/slowmo, no saving

const MOVE_ACTIONS := ["move_up", "move_down", "move_left", "move_right"]
const GAME_ACTIONS := ["attack", "dash", "ability1", "ability2", "ability3"]
const REBINDABLE := ["move_up", "move_down", "move_left", "move_right", "attack", "dash", "ability1", "ability2", "ability3"]

const ACTION_LABELS := {
	"move_up": "上移", "move_down": "下移", "move_left": "左移", "move_right": "右移",
	"attack": "攻擊", "dash": "衝刺/閃避", "ability1": "能力 1", "ability2": "能力 2", "ability3": "能力 3",
}

# Default bindings. type: key / mouse / joy_button / joy_axis
const DEFAULTS := {
	"move_up": [{"type": "key", "code": KEY_W}, {"type": "key", "code": KEY_UP}, {"type": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": -1.0}],
	"move_down": [{"type": "key", "code": KEY_S}, {"type": "key", "code": KEY_DOWN}, {"type": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": 1.0}],
	"move_left": [{"type": "key", "code": KEY_A}, {"type": "key", "code": KEY_LEFT}, {"type": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": -1.0}],
	"move_right": [{"type": "key", "code": KEY_D}, {"type": "key", "code": KEY_RIGHT}, {"type": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": 1.0}],
	"attack": [{"type": "mouse", "button": MOUSE_BUTTON_LEFT}, {"type": "key", "code": KEY_J}, {"type": "joy_button", "button": JOY_BUTTON_X}],
	"dash": [{"type": "key", "code": KEY_SPACE}, {"type": "key", "code": KEY_K}, {"type": "joy_button", "button": JOY_BUTTON_A}],
	"ability1": [{"type": "mouse", "button": MOUSE_BUTTON_RIGHT}, {"type": "key", "code": KEY_E}, {"type": "joy_button", "button": JOY_BUTTON_RIGHT_SHOULDER}],
	"ability2": [{"type": "key", "code": KEY_Q}, {"type": "joy_button", "button": JOY_BUTTON_LEFT_SHOULDER}],
	"ability3": [{"type": "key", "code": KEY_F}, {"type": "joy_button", "button": JOY_BUTTON_Y}],
	"pause": [{"type": "key", "code": KEY_ESCAPE}, {"type": "key", "code": KEY_P}, {"type": "joy_button", "button": JOY_BUTTON_START}],
	"restart": [{"type": "key", "code": KEY_R}, {"type": "joy_button", "button": JOY_BUTTON_BACK}],
}

var overrides := {}  # action -> {type, code|button} replacing the first binding

signal changed


func _ready() -> void:
	_setup_font()
	if is_low_power():
		fx_density = 1   # default 中 in browsers / on phones (still adjustable)
		quality = 1
	load_settings()
	get_tree().root.size_changed.connect(apply_quality)
	apply_quality.call_deferred()
	apply_bindings()
	apply_volume()


## Bundled Noto Sans TC (SIL OFL 1.1, assets/ui/NotoSansTC-OFL.txt) on every
## platform, so Web shows Chinese too. It is a variable font whose default
## instance is Thin, so pin the weight axis.
func _setup_font() -> void:
	var base := load("res://assets/ui/NotoSansTC.ttf") as FontFile
	if base == null:
		return
	var f := FontVariation.new()
	f.base_font = base
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600}
	ThemeDB.get_default_theme().default_font = f
	ThemeDB.fallback_font = f


## Lighter rendering where the GPU budget is small (browsers, phones).
func is_low_power() -> bool:
	return OS.has_feature("web") or OS.has_feature("mobile")


## 畫質: the 3D scene renders at the screen's real pixel count (High, +2x MSAA)
## or capped to ~1080 / ~600 pixels tall (Medium / Low) and scaled up; the UI is
## always drawn at full resolution, so text stays sharp at every level.
const QUALITY_HEIGHT := [600.0, 1080.0, 100000.0]

func apply_quality() -> void:
	var vp := get_tree().root
	var h := float(maxi(vp.size.y, 1))
	var level := clampi(quality, 0, 2)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = clampf(QUALITY_HEIGHT[level] / h, 0.35, 1.0)
	vp.msaa_3d = Viewport.MSAA_2X if level == 2 else Viewport.MSAA_DISABLED


## Touch layouts use a smaller reference resolution so text and buttons come
## out bigger on a phone screen (≈ 0.72 of the desktop scale factor).
func apply_ui_scale(tree: SceneTree) -> void:
	tree.root.content_scale_size = Vector2i(960, 540) if touch_active() else Vector2i(1280, 720)


func _make_event(d: Dictionary) -> InputEvent:
	match d.get("type", ""):
		"key":
			var k := InputEventKey.new()
			k.physical_keycode = int(d["code"])
			return k
		"mouse":
			var m := InputEventMouseButton.new()
			m.button_index = int(d["button"])
			return m
		"joy_button":
			var j := InputEventJoypadButton.new()
			j.button_index = int(d["button"])
			return j
		"joy_axis":
			var a := InputEventJoypadMotion.new()
			a.axis = int(d["axis"])
			a.axis_value = float(d["value"])
			return a
	return null


func apply_bindings() -> void:
	for action in DEFAULTS.keys():
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action, 0.25)
		var list: Array = DEFAULTS[action].duplicate()
		if overrides.has(action):
			list[0] = overrides[action]
		for d in list:
			var ev := _make_event(d)
			if ev:
				InputMap.action_add_event(action, ev)


func rebind(action: String, ev: InputEvent) -> void:
	var d := {}
	if ev is InputEventKey:
		var code: int = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
		d = {"type": "key", "code": code}
	elif ev is InputEventMouseButton:
		d = {"type": "mouse", "button": ev.button_index}
	else:
		return
	overrides[action] = d
	apply_bindings()
	save_settings()
	changed.emit()


func reset_bindings() -> void:
	overrides.clear()
	apply_bindings()
	save_settings()
	changed.emit()


func binding_text(action: String) -> String:
	var list: Array = DEFAULTS.get(action, [])
	if list.is_empty():
		return "?"
	var d: Dictionary = overrides.get(action, list[0])
	match d.get("type", ""):
		"key":
			return OS.get_keycode_string(int(d["code"]))
		"mouse":
			match int(d["button"]):
				MOUSE_BUTTON_LEFT: return "左鍵"
				MOUSE_BUTTON_RIGHT: return "右鍵"
				MOUSE_BUTTON_MIDDLE: return "中鍵"
				_: return "滑鼠%d" % int(d["button"])
	return "?"


func touch_active() -> bool:
	if touch_ui == 1:
		return true
	if touch_ui == 2:
		return false
	return is_touch_device()


## Phones/tablets: native mobile builds, and browsers on Android / iOS / iPadOS
## (iPadOS Safari reports itself as macOS, but Macs have no touchscreen).
func is_touch_device() -> bool:
	if not DisplayServer.is_touchscreen_available():
		return false
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	return OS.has_feature("web_macos")


func apply_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(max(volume, 0.0001)))


func save_settings() -> void:
	if test_mode:
		return
	var cf := ConfigFile.new()
	cf.set_value("fx", "density", fx_density)
	cf.set_value("fx", "quality", quality)
	cf.set_value("fx", "shake", shake)
	cf.set_value("fx", "hitstop", hitstop)
	cf.set_value("fx", "damage_numbers", damage_numbers)
	cf.set_value("ui", "touch_ui", touch_ui)
	cf.set_value("audio", "volume", volume)
	cf.set_value("input", "overrides", overrides)
	cf.save(PATH)


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	fx_density = int(cf.get_value("fx", "density", fx_density))
	quality = int(cf.get_value("fx", "quality", quality))
	shake = float(cf.get_value("fx", "shake", shake))
	hitstop = bool(cf.get_value("fx", "hitstop", hitstop))
	damage_numbers = bool(cf.get_value("fx", "damage_numbers", damage_numbers))
	touch_ui = int(cf.get_value("ui", "touch_ui", touch_ui))
	volume = float(cf.get_value("audio", "volume", volume))
	var o = cf.get_value("input", "overrides", {})
	if o is Dictionary:
		overrides = o
