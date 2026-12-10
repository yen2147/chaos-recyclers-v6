extends RefCounted
## Primitive mesh helpers used to build all placeholder (programmer-art) models.

static func mi(mesh: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


static func box(size: Vector3, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return mi(b, mat, pos)


static func sphere(r: float, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 16
	s.rings = 8
	return mi(s, mat, pos)


static func cyl(rt: float, rb: float, h: float, mat: Material, pos := Vector3.ZERO, seg := 16) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return mi(c, mat, pos)


static func capsule(r: float, h: float, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 16
	c.rings = 4
	return mi(c, mat, pos)


static func disc(r: float, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	return cyl(r, r, 0.02, mat, pos, 32)


static func ring(r_in: float, r_out: float, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = r_in
	t.outer_radius = r_out
	t.rings = 32
	t.ring_segments = 6
	var m := mi(t, mat, pos)
	m.scale = Vector3(1, 0.15, 1)
	return m
