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


## Merges every static MeshInstance3D under `root` that shares a material into
## one mesh (one draw call per material instead of one per box). Collision
## bodies stay; only their visual children are replaced. Call once, after the
## static scenery is built and before anything under `root` moves.
static func batch(root: Node3D) -> int:
	var groups := {}    # Material -> SurfaceTool
	var merged: Array[MeshInstance3D] = []
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null or m.material_override == null or not m.visible:
			continue
		var xf := _rel_xform(m, root)
		var mat: Material = m.material_override
		if not groups.has(mat):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[mat] = st
		for s in m.mesh.get_surface_count():
			groups[mat].append_from(m.mesh, s, xf)
		merged.append(m)
	for m in merged:
		m.get_parent().remove_child(m)
		m.free()
	for mat in groups.keys():
		var out := MeshInstance3D.new()
		out.mesh = groups[mat].commit()
		out.material_override = mat
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(out)
	return merged.size()


static func _rel_xform(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
