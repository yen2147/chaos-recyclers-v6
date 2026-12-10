extends RefCounted
## Visual effects factory. Everything scales with Settings.fx_density so big
## chain reactions never bury the player, enemies or telegraphs.

const Mat = preload("res://scripts/systems/mat.gd")
const Shapes = preload("res://scripts/systems/shapes.gd")
const TelegraphScript = preload("res://scripts/combat/telegraph.gd")


static func density() -> float:
	return [0.3, 0.65, 1.0][clampi(Settings.fx_density, 0, 2)]


static func _ok(parent: Node) -> bool:
	return parent != null and is_instance_valid(parent) and parent.is_inside_tree()


static func burst(parent: Node, pos: Vector3, color: Color, amount := 12, speed := 5.0, size := 0.12, life := 0.35) -> void:
	if not _ok(parent):
		return
	var n := int(maxf(2.0, amount * density()))
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = n
	p.lifetime = life
	p.explosiveness = 1.0
	p.direction = Vector3(0, 1, 0)
	p.spread = 80.0
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * size
	p.mesh = bm
	p.material_override = Mat.flat(color)
	p.position = pos
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


static func popup(parent: Node, pos: Vector3, text: String, color := Color.WHITE, size := 44, rise := 1.2, life := 0.7) -> void:
	if not _ok(parent):
		return
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 10
	l.modulate = color
	l.outline_modulate = Color(0.05, 0.03, 0.08)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 5
	l.pixel_size = 0.01
	l.position = pos
	parent.add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position", pos + Vector3(0, rise, 0), life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, life * 0.4).set_delay(life * 0.6)
	tw.tween_property(l, "outline_modulate:a", 0.0, life * 0.4).set_delay(life * 0.6)
	tw.chain().tween_callback(l.queue_free)


static func damage_number(parent: Node, pos: Vector3, amount: float, color := Color(1, 0.95, 0.6)) -> void:
	if not Settings.damage_numbers:
		return
	popup(parent, pos + Vector3(randf_range(-0.3, 0.3), 1.6, 0), str(int(round(amount))), color, 34, 0.8, 0.5)


static func ring_pulse(parent: Node, pos: Vector3, radius: float, color: Color, dur := 0.3) -> void:
	if not _ok(parent):
		return
	var m := Mat.flat(Color(color.r, color.g, color.b, 0.8), true)
	var r := Shapes.ring(maxf(radius - 0.15, 0.05), radius, m, Vector3(pos.x, 0.06, pos.z))
	r.scale = Vector3(0.2, 0.15, 0.2)
	parent.add_child(r)
	var tw := r.create_tween()
	tw.set_parallel(true)
	tw.tween_property(r, "scale", Vector3(1, 0.15, 1), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(r.queue_free)


static func explosion(parent: Node, pos: Vector3, radius: float) -> void:
	if not _ok(parent):
		return
	var d := density()
	# Fireball: quick, then gone — never lingers over the action.
	var m := Mat.flat(Color(1.0, 0.75, 0.25, 0.85), true)
	var s := Shapes.sphere(1.0, m, Vector3(pos.x, 0.4, pos.z))
	s.scale = Vector3.ONE * 0.3
	parent.add_child(s)
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector3(radius, radius * 0.55, radius), 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color", Color(1.0, 0.35, 0.1, 0.0), 0.28).set_delay(0.06)
	tw.chain().tween_callback(s.queue_free)
	ring_pulse(parent, pos, radius, Color(1.0, 0.85, 0.3), 0.32)
	burst(parent, pos + Vector3(0, 0.4, 0), Color(1.0, 0.55, 0.15), int(26 * d) + 4, 9.0, 0.2, 0.5)
	burst(parent, pos + Vector3(0, 0.3, 0), Color(0.25, 0.22, 0.25), int(14 * d) + 2, 5.0, 0.28, 0.6)
	# (No lingering scorch decal: playtest screenshots showed it read as a hole/hazard.)
	# Runtime lights force new shader variants (frame hitches) in the
	# Compatibility renderer, so browsers/phones skip the flash light.
	if d >= 0.65 and not Settings.is_low_power():
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.6, 0.25)
		light.light_energy = 4.0
		light.omni_range = radius * 2.2
		light.position = Vector3(pos.x, 1.2, pos.z)
		parent.add_child(light)
		var tw3 := light.create_tween()
		tw3.tween_property(light, "light_energy", 0.0, 0.25)
		tw3.tween_callback(light.queue_free)


static func slash(parent: Node, pos: Vector3, dir: Vector3, radius: float, arc_deg: float, color: Color) -> void:
	if not _ok(parent):
		return
	# Thin arc made of a flattened partial torus approximation: a few boxes along the arc.
	var root := Node3D.new()
	root.position = Vector3(pos.x, 0.9, pos.z)
	parent.add_child(root)
	var m := Mat.flat(Color(color.r, color.g, color.b, 0.85), true)
	var segs := 7
	var base_ang := atan2(dir.x, dir.z)
	for i in segs:
		var a := base_ang + deg_to_rad(lerpf(-arc_deg * 0.5, arc_deg * 0.5, float(i) / float(segs - 1)))
		var b := Shapes.box(Vector3(0.12, 0.05, radius * 0.45), m)
		b.position = Vector3(sin(a), 0, cos(a)) * radius * 0.75
		b.rotation.y = a
		root.add_child(b)
	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(root, "scale", Vector3(1.15, 1, 1.15), 0.12)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.14)
	tw.chain().tween_callback(root.queue_free)


static func beam(parent: Node, a: Vector3, b: Vector3, color: Color, dur := 0.15, width := 0.12) -> void:
	if not _ok(parent):
		return
	var seg_len := a.distance_to(b)
	if seg_len < 0.05:
		return
	var m := Mat.flat(Color(color.r, color.g, color.b, 0.9), true)
	var bx := Shapes.box(Vector3(width, width, seg_len), m)
	parent.add_child(bx)
	bx.global_position = (a + b) * 0.5
	bx.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT)
	var tw := bx.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, dur)
	tw.tween_callback(bx.queue_free)


static func ghost(parent: Node, pos: Vector3, color: Color, yaw := 0.0) -> void:
	if not _ok(parent):
		return
	var m := Mat.flat(Color(color.r, color.g, color.b, 0.45), true)
	var g := Shapes.capsule(0.38, 1.3, m, Vector3(pos.x, 0.8, pos.z))
	g.rotation.y = yaw
	parent.add_child(g)
	var tw := g.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.25)
	tw.tween_callback(g.queue_free)


static func telegraph_circle(parent: Node, pos: Vector3, radius: float, duration: float, color := Color(1.0, 0.22, 0.15)) -> Node3D:
	if not _ok(parent):
		return null
	var t: Node3D = TelegraphScript.new()
	t.shape = "circle"
	t.radius = radius
	t.duration = duration
	t.color = color
	t.position = Vector3(pos.x, 0, pos.z)
	parent.add_child(t)
	return t


static func telegraph_line(parent: Node, from: Vector3, dir: Vector3, length: float, width: float, duration: float, color := Color(1.0, 0.22, 0.15)) -> Node3D:
	if not _ok(parent):
		return null
	var t: Node3D = TelegraphScript.new()
	t.shape = "line"
	t.length = length
	t.width = width
	t.duration = duration
	t.color = color
	t.position = Vector3(from.x, 0, from.z)
	t.rotation.y = atan2(dir.x, dir.z)
	parent.add_child(t)
	return t
