extends RefCounted
## Material factory: bright toon-ish look with optional inverted-hull outline.

static var _cache := {}


static func toon(c: Color, emit := 0.0, outline := true) -> StandardMaterial3D:
	var key := "t%s_%.2f_%s" % [c.to_html(), emit, outline]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	m.metallic_specular = 0.15
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	if outline:
		var o := StandardMaterial3D.new()
		o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		o.albedo_color = Color(0.07, 0.05, 0.1)
		o.cull_mode = BaseMaterial3D.CULL_FRONT
		o.grow = true
		o.grow_amount = 0.035
		m.next_pass = o
	_cache[key] = m
	return m


static func flat(c: Color, unique := false, no_depth := false) -> StandardMaterial3D:
	var key := "f%s_%s" % [c.to_html(), no_depth]
	if not unique and _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if c.a < 0.999 or unique:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if no_depth:
		m.no_depth_test = true
		m.render_priority = 2
	if not unique:
		_cache[key] = m
	return m


static func flash() -> StandardMaterial3D:
	if _cache.has("__flash"):
		return _cache["__flash"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 1, 1, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cache["__flash"] = m
	return m
