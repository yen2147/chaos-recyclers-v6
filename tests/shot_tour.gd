extends Node
## Visual check: opens the real game window, lets the bot play each prototype
## and saves screenshots to tests/results/shots/. Used to verify readability
## (player / enemies / telegraphs / interactables visible). Not a playtest.
## Run (windowed): godot --path . res://tests/shot_tour.tscn -- --size=1280x720

const MainScene = preload("res://scenes/core/main.tscn")
const Bot = preload("res://tests/bot_brain.gd")

var out := "res://tests/results/shots"
var tag := ""
var show_brief := false   # --brief: also capture the how-to-play card


func _ready() -> void:
	Sfx.muted = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6) + "_"
		if a.begins_with("--touch"):
			Settings.touch_ui = 1
		if a == "--brief":
			show_brief = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var main = MainScene.instantiate()
	main.skip_brief = not show_brief
	add_child(main)
	await _wait(1.0)
	await _shot("00_menu")
	for proto in ["A", "B", "C"]:
		main.start_session(proto)
		if show_brief:
			await _wait(0.6)
			await _shot("%s_0_brief" % proto)
			main._close_brief()
		var bot = Bot.new()
		bot.session = main.session
		add_child(bot)
		await _wait(1.5)
		await _shot("%s_1_start" % proto)
		await _wait(6.0)
		await _shot("%s_2_wave1" % proto)
		await _wait(5.0)
		await _shot("%s_3_fight" % proto)
		await _wait(6.0)
		await _shot("%s_4_fight" % proto)
		if proto == "A":
			main._pause()
			await _wait(0.3)
			await _shot("A_5_pause")
			main._resume()
		bot.queue_free()
		main.session.player.take_hit({"damage": 999.0, "source": null, "kind": "melee"})
		await _wait(2.2)
		await _shot("%s_6_result" % proto)
	if Settings.touch_active():
		var w := get_window().size
		get_window().size = Vector2i(w.y, w.x)
		await _wait(0.8)
		await _shot("portrait")
	Settings.touch_ui = 0
	get_tree().quit()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("%s/%s%s.png" % [out, tag, name]))
	print("shot ", name)
