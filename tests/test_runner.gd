extends Node
## Automated gameplay tests (repeatable, headless).
## Run:  godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn
## Exit code = number of failed checks.

const SessionScript = preload("res://scripts/core/session.gd")
const MainScene = preload("res://scenes/core/main.tscn")
const BarrelScript = preload("res://scripts/interactables/barrel.gd")
const BombScript = preload("res://scripts/characters/bomb.gd")
const Combat = preload("res://scripts/combat/combat.gd")

var session: Node = null
var passed := 0
var failed := 0
var log_lines: Array = []
var _current := ""
var ev := {}


func _ready() -> void:
	Settings.test_mode = true
	Sfx.muted = true
	Events.explosion.connect(func(_p, _r, c, _s): ev["explosions"] = ev.get("explosions", 0) + 1; ev["max_chain"] = maxi(ev.get("max_chain", 0), c))
	Events.actor_died.connect(func(_a, _h): ev["deaths"] = ev.get("deaths", 0) + 1)
	Events.player_dodged.connect(func(_a, _h): ev["dodges"] = ev.get("dodges", 0) + 1)
	Events.grab_result.connect(func(ok, reason, _t): ev["grab"] = [ok, reason])
	await get_tree().process_frame
	var tests := [
		"test_all_protos_spawn", "test_player_moves", "test_dash", "test_melee_hits", "test_enemy_damages_player",
		"test_dodge_iframes", "test_enemy_death", "test_grab_throw", "test_grab_heavy_fails",
		"test_grab_nothing", "test_slam_barrel", "test_bomb_place_detonate", "test_bomb_self_damage", "test_sticky_bomb",
		"test_bomb_kick", "test_phantom_step_and_mark", "test_chain_barrels", "test_no_infinite_chain",
		"test_hazard", "test_bomber_explodes", "test_ranged_projectile", "test_heavy_slam",
		"test_heavy_staggered_by_throw", "test_wave_progression", "test_restart_reset",
		"test_brief_card", "test_tutorial_demos", "test_lose_flow", "test_win_flow", "test_touch_overlay",
	]
	for t in tests:
		_current = t
		ev.clear()
		GameInput.reset()
		var t0 := Time.get_ticks_msec()
		await call(t)
		_line("  (%s: %d ms)" % [t, Time.get_ticks_msec() - t0])
		await _free_session()
	_line("")
	_line("RESULT: %d passed, %d failed" % [passed, failed])
	var f := FileAccess.open("res://tests/results/unit_test_output.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines))
		f.close()
	get_tree().quit(failed)


func _line(s: String) -> void:
	print(s)
	log_lines.append(s)


func check(name: String, cond: bool, detail := "") -> void:
	if cond:
		passed += 1
		_line("PASS  %s :: %s" % [_current, name])
	else:
		failed += 1
		_line("FAIL  %s :: %s  %s" % [_current, name, detail])


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _free_session() -> void:
	if session != null and is_instance_valid(session):
		session.queue_free()
	session = null
	GameInput.reset()
	await get_tree().process_frame
	await get_tree().process_frame


func new_session(proto: String, opts := {"waves": false, "props": false, "hazard": false}) -> Node:
	await _free_session()
	session = SessionScript.new()
	session.proto_id = proto
	session.options = opts
	add_child(session)
	await frames(2)
	return session


## Inverse of GameInput.move_world(): which stick direction moves along world dir.
func screen_dir_for(w: Vector3) -> Vector2:
	var y := GameInput.cam_yaw
	var right := Vector3(cos(y), 0, -sin(y))
	var down := Vector3(sin(y), 0, cos(y))
	return Vector2(w.dot(right), w.dot(down)).normalized()


func ahead(d: float) -> Vector3:
	# point d meters in front of the player along -Z
	return session.player.global_position + Vector3(0, 0, -d)


# ---------------------------------------------------------------- tests

func test_all_protos_spawn() -> void:
	for p in ["A", "B", "C"]:
		await new_session(p)
		var st: Array = session.player.ability_status()
		check("%s player spawned" % p, session.player != null and session.player.is_inside_tree())
		check("%s has dash + core ability" % p, st.size() >= 2, str(st.size()))
		check("%s hp baseline 100" % p, is_equal_approx(session.player.max_hp, 100.0))
		check("%s move speed baseline 6.5" % p, is_equal_approx(session.player.move_speed, 6.5))


func test_player_moves() -> void:
	await new_session("A")
	var p = session.player
	var start: Vector3 = p.global_position
	GameInput.virtual_move = Vector2(1, 0)
	await frames(30)
	GameInput.virtual_move = Vector2.ZERO
	var right := Vector3(cos(GameInput.cam_yaw), 0, -sin(GameInput.cam_yaw))
	var moved: float = (p.global_position - start).dot(right)
	check("moves screen-right in world space", moved > 2.0, "moved=%.2f" % moved)
	check("stays on ground plane", is_zero_approx(p.global_position.y))


func test_dash() -> void:
	await new_session("C")
	var p = session.player
	GameInput.virtual_aim = Vector3(1, 0, 0)
	var start: Vector3 = p.global_position
	GameInput.tap("dash")
	await frames(3)
	check("dash grants i-frames", p.iframe_t > 0.0)
	await frames(15)
	check("dash moves player", p.global_position.distance_to(start) > 1.8, "%.2f" % p.global_position.distance_to(start))


func test_melee_hits() -> void:
	await new_session("A")
	var e = session.spawn_enemy("chaser", ahead(1.3), false)
	await frames(30)
	GameInput.virtual_aim = Vector3(0, 0, -1)
	GameInput.tap("attack")
	await frames(15)
	check("melee damages enemy", e.hp < e.max_hp, "hp=%.1f" % e.hp)
	check("enemy knocked back / stunned", e.state == e.S.STUN)


func test_enemy_damages_player() -> void:
	await new_session("A")
	session.spawn_enemy("chaser", ahead(2.6), true)
	await frames(150)
	check("chaser lunge hurts player", session.player.hp < 100.0, "hp=%.1f" % session.player.hp)
	check("death cause recorded", session.player.last_hurt_by == "追擊兵", session.player.last_hurt_by)


func test_dodge_iframes() -> void:
	await new_session("B")
	var e = session.spawn_enemy("chaser", ahead(3.0), false)
	var p = session.player
	p.iframe_t = 0.3
	var ok: bool = p.take_hit({"damage": 10.0, "source": e, "kind": "melee"})
	check("hit during i-frames is ignored", not ok and is_equal_approx(p.hp, 100.0))
	check("dodge event emitted", ev.get("dodges", 0) == 1)


func test_enemy_death() -> void:
	await new_session("A")
	var e = session.spawn_enemy("chaser", ahead(3.0), false)
	await frames(30)
	e.take_hit({"damage": 999.0, "source": session.player, "kind": "melee"})
	check("death event", ev.get("deaths", 0) == 1)
	check("removed from enemies group immediately", not e.is_in_group("enemies"))
	await frames(40)
	check("node freed after death anim", not is_instance_valid(e))
	check("kill counted in stats", session.stats["kills"] == 1)


func test_grab_throw() -> void:
	await new_session("A")
	var e1 = session.spawn_enemy("chaser", ahead(3.0), false)
	var e2 = session.spawn_enemy("chaser", ahead(8.0), false)
	await frames(30)
	GameInput.virtual_aim = Vector3(0, 0, -1)
	GameInput.tap("ability1")
	await frames(6)
	check("grab succeeds on light enemy", session.player.held == e1, str(ev.get("grab")))
	check("held enemy is lifted", e1.global_position.y > 1.0)
	GameInput.tap("attack")
	await frames(2)
	check("attack while holding throws", e1.thrown and session.player.held == null)
	await frames(40)
	check("thrown enemy damages the enemy it hits", e2.hp < e2.max_hp, "e2 hp=%.1f" % e2.hp)
	check("thrown enemy also takes impact damage", (not is_instance_valid(e1)) or e1.hp < e1.max_hp)


func test_grab_heavy_fails() -> void:
	await new_session("A")
	session.spawn_enemy("heavy", ahead(3.0), false)
	await frames(30)
	GameInput.virtual_aim = Vector3(0, 0, -1)
	GameInput.tap("ability1")
	await frames(4)
	check("heavy cannot be grabbed", session.player.held == null)
	check("clear 'too heavy' failure reason", ev.get("grab", [true, ""])[1] == "heavy", str(ev.get("grab")))


func test_grab_nothing() -> void:
	await new_session("A")
	GameInput.virtual_aim = Vector3(0, 0, -1)
	GameInput.tap("ability1")
	await frames(4)
	check("grab with no target fails cleanly", ev.get("grab", [true, ""])[1] == "none")
	GameInput.virtual_move = Vector2(0, -1)
	var z: float = session.player.global_position.z
	await frames(20)
	check("no lockout: player can move right after a failed grab", session.player.global_position.z < z - 0.5, "dz=%.2f" % (session.player.global_position.z - z))


func test_slam_barrel() -> void:
	await new_session("A")
	var b = session.spawn_prop(BarrelScript, ahead(2.0))
	var e = session.spawn_enemy("chaser", ahead(4.0), false)
	await frames(30)
	GameInput.virtual_aim = Vector3(0, 0, -1)
	GameInput.tap("ability1")
	await frames(6)
	check("barrel grabbed", session.player.held == b)
	GameInput.tap("ability2")
	await frames(10)
	check("slamming a barrel explodes it", ev.get("explosions", 0) >= 1)
	check("explosion damages nearby enemy", (not is_instance_valid(e)) or e.hp < e.max_hp)


func test_bomb_place_detonate() -> void:
	await new_session("B")
	var p = session.player
	GameInput.virtual_aim = Vector3(0, 0, -1)
	GameInput.tap("ability1")
	await frames(30)
	var live: Array = p.live_bombs()
	check("bomb placed", live.size() == 1)
	check("bomb armed after landing", live.size() == 1 and live[0].state == "armed")
	check("charge consumed", p.charges == p.MAX_CHARGES - 1)
	var e = session.spawn_enemy("chaser", live[0].global_position + Vector3(0.5, 0, 0), false)
	await frames(30)
	GameInput.tap("ability2")
	await frames(20)
	check("detonation explodes", ev.get("explosions", 0) == 1)
	check("enemy in radius damaged", (not is_instance_valid(e)) or e.hp < e.max_hp)
	check("bomb list cleared", p.live_bombs().is_empty())
	await frames(int(60 * p.RECHARGE) + 5)
	check("charge recharges", p.charges == p.MAX_CHARGES)


func test_bomb_self_damage() -> void:
	await new_session("B")
	var p = session.player
	var b: Node3D = BombScript.new()
	b.setup_normal(p, p.global_position, p.global_position + Vector3(0.5, 0, 0))
	session.add_child(b)
	await frames(25)
	b.detonate_in(0.01, 0, p)
	await frames(5)
	check("own bomb hurts player (reduced)", p.hp < 100.0 and p.hp > 70.0, "hp=%.1f" % p.hp)
	check("cause = own explosion", p.last_hurt_by == "自己的爆炸", p.last_hurt_by)


func test_sticky_bomb() -> void:
	await new_session("B")
	var e = session.spawn_enemy("heavy", ahead(4.0), false)
	await frames(30)
	GameInput.virtual_aim = Vector3(0, 0, -1)
	GameInput.tap("ability3")
	await frames(20)
	var stuck := false
	for b in get_tree().get_nodes_in_group("bombs"):
		if b.stuck_to == e:
			stuck = true
	check("sticky bomb attaches to enemy", stuck)
	await frames(100)
	check("sticky bomb explodes on its own fuse", ev.get("explosions", 0) >= 1)
	check("stuck enemy damaged", e.hp < e.max_hp)


func test_bomb_kick() -> void:
	await new_session("B")
	var p = session.player
	var b: Node3D = BombScript.new()
	b.setup_normal(p, p.global_position, ahead(1.0))
	session.add_child(b)
	await frames(25)
	var start: Vector3 = b.global_position
	GameInput.virtual_aim = Vector3(0, 0, -1)
	GameInput.tap("attack")
	await frames(40)
	check("melee kicks own bomb", b.global_position.distance_to(start) > 2.0, "%.2f" % b.global_position.distance_to(start))


func test_phantom_step_and_mark() -> void:
	await new_session("C")
	var p = session.player
	var e = session.spawn_enemy("chaser", ahead(3.0), false)
	await frames(30)
	var start: Vector3 = p.global_position
	GameInput.virtual_aim = Vector3(0, 0, -1)
	GameInput.tap("ability1")
	await frames(12)
	var moved: float = start.z - p.global_position.z
	check("phantom step travels ~6 m in aim direction", moved > 4.5, "%.2f" % moved)
	check("passes through and damages enemy", e.hp < e.max_hp)
	check("enemy gets marked", e.phantom_mark > 0.0)
	await frames(30)
	GameInput.virtual_aim = Vector3(0, 0, 1)
	var hp_before: float = e.hp
	# walk back into range
	GameInput.virtual_move = screen_dir_for(Combat.flat_dir(p.global_position, e.global_position))
	for i in 60:
		await frames(1)
		if Combat.flat_dist(p.global_position, e.global_position) < 1.6:
			break
	GameInput.virtual_move = Vector2.ZERO
	GameInput.virtual_aim = Combat.flat_dir(p.global_position, e.global_position)
	GameInput.tap("attack")
	await frames(10)
	check("hitting marked enemy pops the mark", p.marks_popped == 1, "dist=%.2f" % Combat.flat_dist(p.global_position, e.global_position))
	check("mark bonus damage applied", hp_before - e.hp >= 20.0 or not is_instance_valid(e) or e.dead, "dmg=%.1f" % (hp_before - e.hp))


func test_chain_barrels() -> void:
	await new_session("A")
	var bs := []
	for i in 5:
		bs.append(session.spawn_prop(BarrelScript, Vector3(-6 + i * 2.2, 0, -5)))
	await frames(5)
	bs[0].explode(0, session.player)
	await frames(60)
	check("all 5 barrels chain-explode", ev.get("explosions", 0) == 5, str(ev.get("explosions", 0)))
	check("chain depth reaches 4", ev.get("max_chain", 0) == 4, str(ev.get("max_chain", 0)))


func test_no_infinite_chain() -> void:
	await new_session("B")
	var n := 0
	for x in 4:
		for z in 3:
			session.spawn_prop(BarrelScript, Vector3(-4 + x * 0.9, 0, -5 + z * 0.9))
			n += 1
	for i in 3:
		var b: Node3D = BombScript.new()
		b.setup_normal(session.player, Vector3(-4, 0, -3), Vector3(-4 + i, 0, -3.2))
		session.add_child(b)
	await frames(30)
	get_tree().get_nodes_in_group("barrels")[0].explode(0, session.player)
	await frames(90)
	var count: int = ev.get("explosions", 0)
	check("each explodable explodes exactly once", count == n + 3, "%d vs %d" % [count, n + 3])
	await frames(60)
	check("chain terminates (no further explosions)", ev.get("explosions", 0) == count)


func test_hazard() -> void:
	await new_session("A", {"waves": false, "props": false, "hazard": true})
	var e = session.spawn_enemy("chaser", Vector3(0.5, 0, 0.5), false)
	await frames(30)
	session.hazard._set_phase("on")
	await frames(30)
	check("electric floor damages enemies standing on it", e.hp < e.max_hp)
	session.player.global_position = Vector3(-0.5, 0, -0.5)
	session.hazard._set_phase("on")
	await frames(30)
	check("electric floor damages the player too", session.player.hp < 100.0)
	check("cause = 電網地板", session.player.last_hurt_by == "電網地板")


func test_bomber_explodes() -> void:
	await new_session("C")
	session.spawn_enemy("bomber", ahead(3.5), true)
	await frames(200)
	check("bomber detonates near player", ev.get("explosions", 0) >= 1)
	check("bomber blast hurts player", session.player.hp < 100.0)


func test_ranged_projectile() -> void:
	await new_session("A")
	session.spawn_enemy("ranged", ahead(7.0), true)
	await frames(300)
	check("ranged enemy projectile hits player", session.player.hp < 100.0)
	check("cause = 噴射兵", session.player.last_hurt_by == "噴射兵", session.player.last_hurt_by)


func test_heavy_slam() -> void:
	await new_session("A")
	var h = session.spawn_enemy("heavy", ahead(2.0), true)
	var c = session.spawn_enemy("chaser", session.player.global_position + Vector3(1.5, 0, -1.0), false)
	await frames(150)
	check("heavy slam hurts player", session.player.hp < 100.0)
	check("heavy slam friendly-fires other enemies", (not is_instance_valid(c)) or c.hp < c.max_hp)
	check("heavy resists knockback (poise)", h.poise > 0.5)


func test_heavy_staggered_by_throw() -> void:
	await new_session("A")
	var h = session.spawn_enemy("heavy", ahead(6.0), false)
	session.spawn_enemy("chaser", ahead(2.0), false)
	await frames(30)
	GameInput.virtual_aim = Vector3(0, 0, -1)
	GameInput.tap("ability1")
	await frames(6)
	GameInput.tap("attack")
	await frames(30)
	check("thrown enemy staggers the heavy", h.state == h.S.STUN, "state=%d" % h.state)


func test_wave_progression() -> void:
	await new_session("A", {"waves": true, "props": true, "hazard": false})
	await frames(int(60 * 4.5))
	check("wave 1 started", session.wave_i == 0)
	check("wave 1 enemies spawned", get_tree().get_nodes_in_group("enemies").size() == 4, str(get_tree().get_nodes_in_group("enemies").size()))
	for e in get_tree().get_nodes_in_group("enemies"):
		e.take_hit({"damage": 999.0, "source": session.player, "kind": "melee"})
	await frames(int(60 * 3.5))
	check("wave 2 starts after clearing wave 1", session.wave_i == 1)
	check("heal between waves", session.player.hp >= 100.0)


func test_restart_reset() -> void:
	var main = MainScene.instantiate()
	main.skip_brief = true
	add_child(main)
	await frames(2)
	main.start_session("B")
	await frames(5)
	var old = main.session
	GameInput.virtual_aim = Vector3(0, 0, -1)
	GameInput.tap("ability1")
	await frames(30)
	check("bomb exists before restart", get_tree().get_nodes_in_group("bombs").size() == 1)
	old.spawn_enemy("chaser", Vector3(0, 0, -5), true)
	main.start_session("C")
	await frames(3)
	check("old session freed", not is_instance_valid(old))
	check("no leftover bombs", get_tree().get_nodes_in_group("bombs").is_empty())
	check("no leftover enemies", get_tree().get_nodes_in_group("enemies").is_empty())
	var foreign := 0
	for a in get_tree().get_nodes_in_group("actors"):
		if a.world != main.session:
			foreign += 1
	check("all actors belong to the new session", foreign == 0, str(foreign))
	check("fresh player HP", is_equal_approx(main.session.player.hp, 100.0))
	check("time scale reset", is_equal_approx(Engine.time_scale, 1.0))
	check("not paused", not get_tree().paused)
	check("exactly one player", get_tree().get_nodes_in_group("player").size() == 1)
	main.show_menu()
	await frames(3)
	check("menu: no actors remain", get_tree().get_nodes_in_group("actors").is_empty())
	main.queue_free()
	await frames(2)


func test_brief_card() -> void:
	var main = MainScene.instantiate()
	add_child(main)
	await frames(2)
	main.start_session("A")
	await frames(3)
	check("first pick of a prototype opens the 新手教學", main.tutorial != null and main.state == "play", main.state)
	check("tutorial session has no waves", main.session.options.get("waves") == false)
	main.tutorial.skip()
	await frames(4)
	check("skip → real fight with waves", main.tutorial == null and main.session.options.get("waves", true) == true)
	main.start_session("A")
	await frames(3)
	check("restart of same prototype goes straight to the fight", main.tutorial == null and main.state == "play", main.state)
	main._pause()
	main._show_brief(true)
	await frames(2)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(640, 360)
	Input.parse_input_event(click)   # through the real viewport: the panel must not swallow it
	await frames(3)
	check("pause → 怎麼玩 → click on the card → back to pause", main.state == "pause" and get_tree().paused, main.state)
	main.queue_free()
	get_tree().paused = false
	await frames(2)


## The demo of every step must reach the step's goal by itself (otherwise the
## player would be shown a move that does not work), for all three prototypes.
func test_tutorial_demos() -> void:
	for proto in ["A", "B", "C"]:
		var main = MainScene.instantiate()
		add_child(main)
		await frames(2)
		main.start_tutorial(proto)
		var tut = main.tutorial
		tut.auto_practice = true
		var n_steps: int = tut.steps.size()
		var ok_map: Dictionary = tut.demo_ok
		var titles := []
		for st in tut.steps:
			titles.append(st["title"])
		var guard := 0
		while main.tutorial != null and guard < 60 * 120:
			guard += 1
			await frames(1)
		var bad := []
		for k in n_steps:
			if not ok_map.get(k, false):
				bad.append(titles[k])
		check("%s: every tutorial demo performs its move (%d steps)" % [proto, n_steps], bad.is_empty(), str(bad))
		check("%s: tutorial ends in the real fight" % proto, main.tutorial == null and main.session != null and main.session.options.get("waves", true) == true, "guard=%d" % guard)
		check("%s: input unlocked after tutorial" % proto, not GameInput.demo_lock)
		main.queue_free()
		await frames(2)


func test_lose_flow() -> void:
	var main = MainScene.instantiate()
	main.skip_brief = true
	add_child(main)
	await frames(2)
	main.start_session("A")
	await frames(10)
	main.session.player.take_hit({"damage": 999.0, "source": null, "kind": "melee"})
	await frames(120)
	check("lose → result screen", main.state == "result", main.state)
	check("result kind = lose", main.session != null and main.session.result.get("result") == "lose")
	main.start_session("A")
	await frames(3)
	check("instant retry works after loss", main.state == "play" and main.session.player.hp == 100.0)
	main.queue_free()
	await frames(2)


func test_win_flow() -> void:
	var main = MainScene.instantiate()
	main.skip_brief = true
	add_child(main)
	await frames(2)
	main.start_session("C")
	var guard := 0
	while main.state != "result" and guard < 6000:
		guard += 1
		await frames(1)
		if main.session != null and is_instance_valid(main.session):
			main.session.player.hp = 100.0
			for e in get_tree().get_nodes_in_group("enemies"):
				if not e.dead and e.state != e.S.SPAWN:
					e.take_hit({"damage": 999.0, "source": main.session.player, "kind": "melee"})
	check("clearing all waves → result screen", main.state == "result", "frames=%d state=%s" % [guard, main.state])
	check("result kind = win", main.session.result.get("result") == "win", str(main.session.result.get("result")))
	var total := 0
	for w in SessionScript.WAVES:
		total += w.size()
	check("every enemy of the fixed encounter is killed (%d)" % total, main.session.result.get("kills", 0) >= total, str(main.session.result.get("kills")))
	main.queue_free()
	await frames(2)


func test_touch_overlay() -> void:
	Settings.touch_ui = 1
	var main = MainScene.instantiate()
	main.skip_brief = true
	add_child(main)
	await frames(2)
	main.start_session("B")
	await frames(5)
	check("touch overlay created when enabled", main.touch != null)
	var btns: Array = main.touch.buttons
	check("B shows attack + dash + 3 abilities", btns.size() == 5, str(btns.size()))
	var atk = btns[0]
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.pressed = true
	e.position = atk["center"]
	main.touch._input(e)
	check("touching ATTACK feeds the same input buffer", GameInput.take("attack", 500))
	e.pressed = false
	main.touch._input(e)
	check("mouse gameplay disabled under touch overlay", not GameInput.mouse_gameplay)
	Settings.touch_ui = 0
	main.queue_free()
	await frames(2)
	check("mouse gameplay restored", GameInput.mouse_gameplay)
