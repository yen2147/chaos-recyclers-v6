extends Node3D
## One test run: shared arena + chosen prototype + fixed encounter.
## Identical arena, enemy types, counts, spawn order, HP baseline and time cap
## for A / B / C (fair comparison). Collects stats for the result screen and logs.

const ArenaBuilder = preload("res://scripts/arena/arena_builder.gd")
const CameraScript = preload("res://scripts/arena/iso_camera.gd")
const BarrelScript = preload("res://scripts/interactables/barrel.gd")
const CrateScript = preload("res://scripts/interactables/crate.gd")
const FX = preload("res://scripts/combat/fx.gd")
const Combat = preload("res://scripts/combat/combat.gd")

const PROTOS := {
	"A": preload("res://scripts/characters/proto_magnet.gd"),
	"B": preload("res://scripts/characters/proto_demo.gd"),
	"C": preload("res://scripts/characters/proto_phantom.gd"),
}
const ENEMIES := {
	"chaser": preload("res://scripts/enemies/enemy_chaser.gd"),
	"ranged": preload("res://scripts/enemies/enemy_ranged.gd"),
	"heavy": preload("res://scripts/enemies/enemy_heavy.gd"),
	"bomber": preload("res://scripts/enemies/enemy_bomber.gd"),
}
const PROTO_NAMES := {"A": "磁暴拾荒者", "B": "爆破狂人", "C": "幻影刺客"}

## The fixed encounter. Same for every prototype.
const WAVES := [
	["chaser", "chaser", "chaser", "bomber"],
	["chaser", "ranged", "chaser", "ranged", "bomber", "chaser"],
	["heavy", "chaser", "ranged", "bomber", "chaser", "ranged", "bomber", "chaser"],
	["heavy", "chaser", "bomber", "ranged", "chaser", "heavy", "bomber", "ranged", "chaser", "bomber"],
]
const TIME_CAP := 240.0
const FIRST_WAVE_DELAY := 2.5
const WAVE_BREAK := 2.5
const WAVE_HEAL := 20.0

var proto_id := "A"
var options := {"waves": true, "props": true, "hazard": true}
var player: Node3D
var camera: Camera3D
var hazard: Node3D
var arena := {}
var wave_i := -1
var time := 0.0
var running := true
var ended := false
var result := {}
var _next_wave_t := -1.0
var _pending_spawns := 0
var _spawn_cursor := 0
var _end_t := -1.0
var stats := {}
var tutorial_step := 0
var _tut_t := 0.0
var _context_hint_t := 0.0

signal finished(result: Dictionary)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_reset_stats()
	arena = ArenaBuilder.build(self)
	hazard = arena["hazard"]
	if not options.get("hazard", true):
		hazard.process_mode = Node.PROCESS_MODE_DISABLED
		hazard.visible = false
	if options.get("props", true):
		for p in arena["barrels"]:
			spawn_prop(BarrelScript, p)
		for p in arena["crates"]:
			spawn_prop(CrateScript, p)
	player = PROTOS[proto_id].new()
	player.world = self
	player.position = arena["player_spawn"]
	add_child(player)
	camera = CameraScript.new()
	camera.target = player
	add_child(camera)
	Events.hit_landed.connect(_on_hit)
	Events.actor_died.connect(_on_died)
	Events.explosion.connect(_on_explosion)
	Events.ability_used.connect(_on_ability)
	Events.player_dodged.connect(_on_dodged)
	Events.grab_result.connect(_on_grab)
	if options.get("waves", true):
		_next_wave_t = FIRST_WAVE_DELAY
	_hint_for_step()


func _reset_stats() -> void:
	stats = {
		"kills": 0, "kills_by": {"melee": 0, "throw": 0, "explosion": 0, "slam": 0, "hazard": 0, "projectile": 0, "other": 0},
		"chain_kills": 0, "max_chain": 0, "explosions": 0,
		"damage_dealt": 0.0, "damage_taken": 0.0, "hits_taken": 0,
		"dodges": 0, "abilities": {}, "grab_fail_heavy": 0, "grab_fail_none": 0,
		"enemy_friendly_kills": 0,
		"first_ability_time": -1.0, "first_attack_time": -1.0, "first_move_time": -1.0,
	}


func spawn_prop(script: Script, pos: Vector3) -> Node3D:
	var p: Node3D = script.new()
	p.world = self
	p.position = pos
	add_child(p)
	return p


func spawn_enemy(kind: String, pos: Vector3, ai := true) -> Node3D:
	var e: Node3D = ENEMIES[kind].new()
	e.world = self
	e.player = player
	e.ai_enabled = ai
	e.position = pos
	add_child(e)
	return e


func enemies_alive() -> int:
	return get_tree().get_nodes_in_group("enemies").size() + _pending_spawns


# ---------------------------------------------------------------- loop

func _physics_process(delta: float) -> void:
	if ended:
		return
	if _end_t >= 0.0:
		_end_t -= delta
		if _end_t <= 0.0:
			_finish()
		return
	time += delta
	_tutorial(delta)
	if player.dead:
		_end("lose")
		return
	if not options.get("waves", true):
		return
	if time >= TIME_CAP:
		_end("timeout")
		return
	if _next_wave_t >= 0.0:
		_next_wave_t -= delta
		if _next_wave_t <= 0.0:
			_next_wave_t = -1.0
			_start_wave(wave_i + 1)
	elif wave_i >= 0 and enemies_alive() == 0:
		if wave_i >= WAVES.size() - 1:
			_end("win")
		else:
			player.heal(WAVE_HEAL)
			FX.popup(self, player.global_position + Vector3(0, 2.8, 0), "第 %d 波清除!" % (wave_i + 1), Color(1.0, 0.9, 0.4), 52, 1.0, 1.2)
			_next_wave_t = WAVE_BREAK


func _start_wave(i: int) -> void:
	wave_i = i
	Events.wave_started.emit(i, WAVES.size())
	Sfx.play("wave", -4.0)
	var list: Array = WAVES[i]
	var idx := 0
	for kind in list:
		var pos := _pick_spawn()
		_pending_spawns += 1
		var delay := 0.25 * idx
		idx += 1
		var t := get_tree().create_timer(delay, false, true)
		t.timeout.connect(_begin_spawn.bind(kind, pos))


func _pick_spawn() -> Vector3:
	var spawns: Array = arena["enemy_spawns"]
	for _i in spawns.size():
		var p: Vector3 = spawns[_spawn_cursor % spawns.size()]
		_spawn_cursor += 1
		if Combat.flat_dist(p, player.global_position) > 6.0:
			return p
	return spawns[0]


func _begin_spawn(kind: String, pos: Vector3) -> void:
	if ended:
		return
	FX.telegraph_circle(self, pos, 1.0, 0.8, Color(0.85, 0.4, 1.0))
	var t := get_tree().create_timer(0.8, false, true)
	t.timeout.connect(_finish_spawn.bind(kind, pos))


func _finish_spawn(kind: String, pos: Vector3) -> void:
	_pending_spawns = maxi(0, _pending_spawns - 1)
	if ended:
		return
	spawn_enemy(kind, pos)
	Sfx.play("spawn", -10.0)


func _end(kind: String) -> void:
	if _end_t >= 0.0 or ended:
		return
	running = false
	result = build_result(kind)
	player.input_on = false
	_end_t = 1.4 if kind == "lose" else 1.0
	if kind == "win":
		Sfx.play("win", -2.0)
		FX.popup(self, player.global_position + Vector3(0, 3.0, 0), "全部清除!", Color(1.0, 0.9, 0.3), 64, 1.2, 1.5)


func _finish() -> void:
	ended = true
	finished.emit(result)


func build_result(kind: String) -> Dictionary:
	var p = player
	var r := {
		"result": kind,
		"proto": proto_id,
		"proto_name": PROTO_NAMES[proto_id],
		"time": snappedf(time, 0.1),
		"waves_cleared": wave_i + (1 if kind == "win" else 0),
		"waves_total": WAVES.size(),
		"hp_left": snappedf(p.hp, 1.0),
		"cause": p.last_hurt_by if kind == "lose" else "",
		"max_combo": p.max_hit_combo,
		"attacks": p.attacks_made,
		"move_dist": snappedf(p.move_dist, 0.1),
	}
	for k in stats.keys():
		r[k] = stats[k]
	match proto_id:
		"A":
			r["proto_stats"] = {"grabs": p.grabs, "throws": p.throws, "slams": p.slams}
		"B":
			r["proto_stats"] = {"bombs_placed": p.bombs_placed, "detonations": p.detonations, "stickies": p.stickies}
		"C":
			r["proto_stats"] = {"phantom_steps": p.steps, "perfect_dodges": p.perfects, "marks_popped": p.marks_popped}
	return r


# ---------------------------------------------------------------- stats

func _on_hit(target: Node, h: Dictionary) -> void:
	if not is_instance_valid(target):
		return
	if target == player:
		stats["damage_taken"] += float(h.get("damage", 0.0))
		stats["hits_taken"] += 1
	elif target.get("team") == "enemy":
		var src = h.get("source")
		if src == player:
			stats["damage_dealt"] += float(h.get("damage", 0.0))


func _on_died(actor: Node, h: Dictionary) -> void:
	if not is_instance_valid(actor) or actor.get("team") != "enemy":
		return
	stats["kills"] += 1
	var k: String = h.get("kind", "other")
	if not stats["kills_by"].has(k):
		k = "other"
	stats["kills_by"][k] += 1
	if int(h.get("chain", 0)) >= 1:
		stats["chain_kills"] += 1
	var src = h.get("source")
	if src != null and is_instance_valid(src) and src.get("team") == "enemy":
		stats["enemy_friendly_kills"] += 1


func _on_explosion(_pos: Vector3, _r: float, chain: int, _src: Node) -> void:
	stats["explosions"] += 1
	stats["max_chain"] = maxi(stats["max_chain"], chain)
	if chain >= 2:
		Events.callout.emit("連鎖 x%d!" % (chain + 1), Color(1.0, 0.75, 0.2), _pos)


func _on_ability(a: String) -> void:
	stats["abilities"][a] = int(stats["abilities"].get(a, 0)) + 1
	if a != "dash" and stats["first_ability_time"] < 0.0:
		stats["first_ability_time"] = snappedf(time, 0.1)


func _on_dodged(_a: Node, _h: Dictionary) -> void:
	stats["dodges"] += 1


func _on_grab(success: bool, reason: String, _t: Node) -> void:
	if not success:
		if reason == "heavy":
			stats["grab_fail_heavy"] += 1
		else:
			stats["grab_fail_none"] += 1


# ---------------------------------------------------------------- onboarding

func _tutorial(delta: float) -> void:
	_tut_t += delta
	if stats["first_move_time"] < 0.0 and player.move_dist > 0.5:
		stats["first_move_time"] = snappedf(time, 0.1)
	if stats["first_attack_time"] < 0.0 and player.attacks_made > 0:
		stats["first_attack_time"] = snappedf(time, 0.1)
	match tutorial_step:
		0:
			if player.move_dist > 2.5:
				tutorial_step = 1
				_hint_for_step()
		1:
			if player.attacks_made > 0:
				tutorial_step = 2
				_hint_for_step()
		2:
			if stats["first_ability_time"] >= 0.0:
				tutorial_step = 3
				_hint_for_step()
		3:
			_context_hints(delta)


func _hint_for_step() -> void:
	var touch := Settings.touch_active()
	match tutorial_step:
		0:
			Events.hint.emit("左搖桿移動" if touch else "WASD 移動")
		1:
			Events.hint.emit("點「攻擊」按鈕" if touch else "%s 攻擊（可連段）" % Settings.binding_text("attack"))
		2:
			Events.hint.emit(player.core_hint())
		3:
			Events.hint.emit("")


func _context_hints(delta: float) -> void:
	_context_hint_t -= delta
	if _context_hint_t > 0.0:
		return
	_context_hint_t = 0.5
	var msg := ""
	if proto_id == "A" and player.held != null:
		msg = "%s 投擲 ｜ %s 砸地" % [Settings.binding_text("attack"), Settings.binding_text("ability2")]
	elif proto_id == "B" and player.live_bombs().size() > 0:
		msg = "%s 引爆 %d 顆炸彈" % [Settings.binding_text("ability2"), player.live_bombs().size()]
	Events.hint.emit(msg)
