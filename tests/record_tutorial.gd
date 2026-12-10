extends Node
## Records the 新手教學 demos (demo part only) to a movie, one prototype per run:
##   godot --path . --write-movie out.avi --fixed-fps 30 res://tests/record_tutorial.tscn -- --proto=A [--touch]
## Shows exactly what the in-game demo plays. Not a playtest.

const MainScene = preload("res://scenes/core/main.tscn")


func _ready() -> void:
	var proto := "A"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--proto="):
			proto = a.substr(8, 1)
		if a == "--touch":
			Settings.touch_ui = 1
	var main = MainScene.instantiate()
	add_child(main)
	await get_tree().create_timer(0.3).timeout
	main.start_tutorial(proto)
	main.tutorial.demo_only = true
	while main.tutorial != null:
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	Settings.touch_ui = 0
	get_tree().quit()
