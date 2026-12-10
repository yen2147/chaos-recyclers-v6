extends Node
## AI-assisted soak test. A bot plays every prototype repeatedly through the
## real app flow (Main → session → result → restart) and checks invariants:
##  - no hang / soft-lock (episode always ends; player never stuck for long)
##  - enemy count never exceeds the encounter's maximum
##  - chains terminate; explosions per frame bounded
##  - restart leaves no residual nodes / time scale / pause state
## Writes tests/results/soak_results.json. NOT human playtest data.
## Run: godot --headless --path . --fixed-fps 60 res://tests/bot_soak.tscn -- --episodes=6

const MainScene = preload("res://scenes/core/main.tscn")
const Bot = preload("res://tests/bot_brain.gd")
const SessionScript = preload("res://scripts/core/session.gd")

var episodes := 6
var report := {"episodes": [], "violations": [], "summary": {}}
var _expl_this_frame := 0
var _max_expl_frame := 0
var _max_chain := 0


func _ready() -> void:
	Settings.test_mode = true
	Sfx.muted = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--episodes="):
			episodes = int(a.substr(11))
	Events.explosion.connect(_on_expl)
	await get_tree().process_frame
	var main = MainScene.instantiate()
	main.skip_brief = true
	add_child(main)
	await get_tree().physics_frame
	var max_enemies := 0
	for w in SessionScript.WAVES:
		max_enemies = maxi(max_enemies, w.size())
	var protos := ["A", "B", "C"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--protos="):
			protos = Array(a.substr(9).split(","))
	for proto in protos:
		for i in episodes:
			var skill: float = [0.35, 0.7, 1.0][i % 3]
			var r := await _episode(main, proto, skill, max_enemies)
			report["episodes"].append(r)
			print("%s ep%d skill=%.2f -> %s t=%.1fs waves=%d kills=%d hp=%d chain=%d %s" % [proto, i, skill, r["result"], r["time"], r["waves_cleared"], r["kills"], r["hp_left"], r["max_chain"], "VIOLATION" if r["violations"].size() > 0 else ""])
	main.queue_free()
	_summarize()
	var f := FileAccess.open("res://tests/results/soak_results.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("VIOLATIONS: %d" % report["violations"].size())
	get_tree().quit(report["violations"].size())


func _on_expl(_p, _r, chain: int, _s) -> void:
	_expl_this_frame += 1
	_max_chain = maxi(_max_chain, chain)


func _episode(main, proto: String, skill: float, max_enemies: int) -> Dictionary:
	_max_chain = 0
	_max_expl_frame = 0
	main.start_session(proto)
	await get_tree().physics_frame
	var bot = Bot.new()
	bot.session = main.session
	bot.skill = skill
	bot.rng.seed = hash(proto) + int(skill * 100)
	add_child(bot)
	var viol: Array = []
	var frames := 0
	var still_t := 0.0
	var last_pos: Vector3 = main.session.player.global_position
	var cap := int((SessionScript.TIME_CAP + 10.0) * 60.0)
	while main.state != "result" and frames < cap:
		_expl_this_frame = 0
		await get_tree().physics_frame
		frames += 1
		_max_expl_frame = maxi(_max_expl_frame, _expl_this_frame)
		if main.session == null or not is_instance_valid(main.session):
			break
		var n := get_tree().get_nodes_in_group("enemies").size()
		if n > max_enemies:
			viol.append("enemy count %d > %d" % [n, max_enemies])
		var p = main.session.player
		if not (p.global_position.is_finite()):
			viol.append("player position not finite")
		if absf(p.global_position.x) > 13.5 or absf(p.global_position.z) > 10.5:
			viol.append("player out of arena at %s" % str(p.global_position))
		for e in get_tree().get_nodes_in_group("enemies"):
			if absf(e.global_position.x) > 14.0 or absf(e.global_position.z) > 11.0:
				if e.held_by == null:
					viol.append("enemy out of arena: %s" % e.kind)
		if p.global_position.distance_to(last_pos) < 0.02 and n > 0 and not p.dead:
			still_t += 1.0 / 60.0
		else:
			still_t = 0.0
		last_pos = p.global_position
		if still_t > 8.0:
			viol.append("player stuck for 8 s at %s" % str(p.global_position))
			still_t = -999.0
	if main.state != "result":
		viol.append("episode did not end (state=%s)" % main.state)
	if _max_expl_frame > 40:
		viol.append("explosions in one frame: %d" % _max_expl_frame)
	var res: Dictionary = main.session.result.duplicate(true) if main.session != null else {}
	if res.get("result", "") == "timeout":
		var left := []
		for e in get_tree().get_nodes_in_group("enemies"):
			left.append("%s st=%d hp=%.0f pos=(%.1f,%.1f) dead=%s" % [e.kind, e.state, e.hp, e.global_position.x, e.global_position.z, e.dead])
		res["remaining"] = left
		res["pending_spawns"] = main.session._pending_spawns
		print("  TIMEOUT remaining: ", left, " pending=", main.session._pending_spawns)
	bot.queue_free()
	# restart and verify reset
	var old = main.session
	main.start_session(proto)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if is_instance_valid(old):
		viol.append("old session not freed on restart")
	if not get_tree().get_nodes_in_group("bombs").is_empty() or not get_tree().get_nodes_in_group("enemies").is_empty():
		viol.append("residual bombs/enemies after restart")
	if not is_equal_approx(Engine.time_scale, 1.0) or get_tree().paused:
		viol.append("time scale / pause not reset")
	if get_tree().get_nodes_in_group("projectiles").size() > 0:
		viol.append("residual projectiles after restart")
	res["skill"] = skill
	res["max_explosions_per_frame"] = _max_expl_frame
	res["violations"] = viol
	for v in viol:
		report["violations"].append("%s skill %.2f: %s" % [proto, skill, v])
	return res


func _summarize() -> void:
	for proto in ["A", "B", "C"]:
		var eps: Array = report["episodes"].filter(func(e): return e.get("proto") == proto)
		var wins: int = eps.filter(func(e): return e.get("result") == "win").size()
		var t := 0.0
		var dmg := 0.0
		var env := 0
		var kills := 0
		for e in eps:
			t += float(e.get("time", 0))
			dmg += float(e.get("damage_taken", 0))
			kills += int(e.get("kills", 0))
			var kb: Dictionary = e.get("kills_by", {})
			env += int(kb.get("explosion", 0)) + int(kb.get("throw", 0)) + int(kb.get("slam", 0)) + int(kb.get("hazard", 0))
		var n := maxf(1, eps.size())
		report["summary"][proto] = {
			"episodes": eps.size(), "bot_wins": wins, "avg_time": snappedf(t / n, 0.1),
			"avg_damage_taken": snappedf(dmg / n, 0.1), "avg_kills": snappedf(kills / n, 0.1),
			"env_kill_share": snappedf(float(env) / maxf(1, kills), 0.01),
		}
	print(JSON.stringify(report["summary"], "  "))
