extends Node3D
## Ground attack warning. The inner fill grows until it reaches the outline:
## that is the exact moment the attack lands. Readability first.

const Mat = preload("res://scripts/systems/mat.gd")
const Shapes = preload("res://scripts/systems/shapes.gd")

var shape := "circle"     # circle | line
var radius := 2.0
var length := 3.0
var width := 1.0
var duration := 0.6
var color := Color(1.0, 0.22, 0.15)
var t := 0.0
var fill: MeshInstance3D
var outline: MeshInstance3D
var fill_mat: StandardMaterial3D
var edge_mat: StandardMaterial3D
var follow: Node3D = null   # optional: keep centered on a moving node


func _ready() -> void:
	fill_mat = Mat.flat(Color(color.r, color.g, color.b, 0.35), true)
	edge_mat = Mat.flat(Color(color.r, color.g, color.b, 0.75), true)
	if shape == "circle":
		outline = Shapes.ring(radius - 0.08, radius, edge_mat, Vector3(0, 0.04, 0))
		add_child(outline)
		var base := Shapes.disc(radius, Mat.flat(Color(color.r, color.g, color.b, 0.12), true), Vector3(0, 0.025, 0))
		add_child(base)
		fill = Shapes.disc(radius, fill_mat, Vector3(0, 0.035, 0))
		fill.scale = Vector3(0.01, 1, 0.01)
		add_child(fill)
	else:
		var base := Shapes.box(Vector3(width, 0.02, length), Mat.flat(Color(color.r, color.g, color.b, 0.14), true), Vector3(0, 0.025, length * 0.5))
		add_child(base)
		outline = Shapes.box(Vector3(width + 0.1, 0.015, length + 0.1), edge_mat, Vector3(0, 0.02, length * 0.5))
		outline.visible = false
		add_child(outline)
		fill = Shapes.box(Vector3(width, 0.02, length), fill_mat, Vector3(0, 0.035, 0))
		fill.scale = Vector3(1, 1, 0.01)
		add_child(fill)


func _process(delta: float) -> void:
	t += delta
	var k := clampf(t / duration, 0.0, 1.0)
	if follow != null and is_instance_valid(follow):
		global_position = Vector3(follow.global_position.x, 0, follow.global_position.z)
	if shape == "circle":
		fill.scale = Vector3(maxf(k, 0.01), 1, maxf(k, 0.01))
	else:
		fill.scale = Vector3(1, 1, maxf(k, 0.01))
		fill.position.z = length * k * 0.5
	var pulse := 0.55 + 0.45 * sin(t * 30.0) if k > 0.7 else 0.75
	edge_mat.albedo_color.a = pulse
	if t > duration + 0.08:
		queue_free()
