extends RefCounted
## Shared combat math: explosions, area slams, flat-plane helpers.
## Hit detection is deterministic distance/angle math (no physics overlap
## timing), which keeps outcomes predictable and fully testable headless.

const FX = preload("res://scripts/combat/fx.gd")

const MAX_CHAIN := 24
const PLAYER_EXPLOSION_MULT := 0.4


static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


static func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func flat_dir(from: Vector3, to: Vector3) -> Vector3:
	var d := Vector3(to.x - from.x, 0, to.z - from.z)
	if d.length() < 0.001:
		return Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	return d.normalized()


static func alive_actor(a) -> bool:
	return a != null and is_instance_valid(a) and not a.dead and a.is_inside_tree()


static func explode(world: Node, pos: Vector3, radius: float, damage: float, source, chain := 0, exclude = null) -> void:
	if world == null or not is_instance_valid(world) or not world.is_inside_tree():
		return
	pos.y = 0
	var tree := world.get_tree()
	Events.explosion.emit(pos, radius, chain, source if is_instance_valid(source) else null)
	FX.explosion(world, pos, radius)
	Sfx.play("explosion", -3.0, 1.05 - minf(radius, 4.0) * 0.05)
	Feel.shake(0.3 + radius * 0.08)
	Feel.hitstop(0.045)
	for a in tree.get_nodes_in_group("actors"):
		if a == exclude or not alive_actor(a) or a.held_by != null:
			continue
		var d := flat_dist(a.global_position, pos)
		if d > radius + a.body_radius:
			continue
		var fall := clampf(1.0 - d / (radius + a.body_radius), 0.0, 1.0)
		var dmg := damage * (0.55 + 0.45 * fall)
		if a.team == "player":
			dmg *= PLAYER_EXPLOSION_MULT
		var dir := flat_dir(pos, a.global_position)
		a.take_hit({"damage": dmg, "knock": dir * (7.0 + 9.0 * fall), "source": source, "kind": "explosion", "stun": 0.7, "chain": chain})
	if chain < MAX_CHAIN:
		for b in tree.get_nodes_in_group("bombs"):
			if b == exclude or not is_instance_valid(b):
				continue
			if flat_dist(b.global_position, pos) <= radius + 0.2:
				b.chain_trigger(chain + 1, source)


## Non-explosive area impact (Prototype A ground slam, heavy enemy slam).
static func slam(world: Node, pos: Vector3, radius: float, damage: float, source, exclude = null, team_filter := "", stun := 0.9) -> int:
	if world == null or not is_instance_valid(world):
		return 0
	var n := 0
	for a in world.get_tree().get_nodes_in_group("actors"):
		if a == exclude or a == source or not alive_actor(a) or a.held_by != null:
			continue
		if team_filter != "" and a.team == team_filter:
			continue
		var d := flat_dist(a.global_position, pos)
		if d > radius + a.body_radius:
			continue
		var dir := flat_dir(pos, a.global_position)
		if a.take_hit({"damage": damage, "knock": dir * 8.0, "source": source, "kind": "slam", "stun": stun}):
			n += 1
	return n
