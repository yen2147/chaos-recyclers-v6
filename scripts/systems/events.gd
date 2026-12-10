extends Node
## Global event bus. Gameplay code emits; session (stats), HUD (feedback) and tests listen.

signal hit_landed(target: Node, hit: Dictionary)
signal actor_died(actor: Node, hit: Dictionary)
signal explosion(pos: Vector3, radius: float, chain: int, source: Node)
signal player_dodged(attacker: Node, hit: Dictionary)
signal player_hurt(amount: float, cause: String)
signal grab_result(success: bool, reason: String, target: Node)
signal thrown_obj(obj: Node)
signal throw_impact(obj: Node, target: Node)
signal ability_used(ability: String)
signal wave_started(index: int, total: int)
signal hazard_state(state: String)
signal callout(text: String, color: Color, world_pos: Vector3)
signal hint(text: String)
