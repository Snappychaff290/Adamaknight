class_name Rumble
extends RefCounted
## Controller vibration for human players on gamepads (visual/feel only: never affects
## the simulation). Players on keyboards and AI players are skipped.

## Global strength multiplier (0 = rumble off).
static var strength: float = 1.0


## Rumbles `player_id`'s pad: `weak` / `strong` motors 0..1 for `seconds`.
static func player(world: GameWorld, player_id: int, weak: float, strong: float, seconds: float) -> void:
	if strength <= 0.0 or world == null or player_id < 0 or world.is_bot(player_id):
		return
	var joypad: int = InputActions.joypad_index(world.device_of(player_id))
	if joypad < 0 or not Input.get_connected_joypads().has(joypad):
		return
	Input.start_joy_vibration(joypad, clampf(weak * strength, 0.0, 1.0), clampf(strong * strength, 0.0, 1.0), seconds)


## Rumbles every human pad player within `radius` of `pos`, stronger the closer they are.
static func near(world: GameWorld, pos: Vector2, radius: float, weak: float, strong: float, seconds: float) -> void:
	if world == null:
		return
	for p: Player in world.players:
		if not p.alive:
			continue
		var k: float = 1.0 - clampf(p.global_position.distance_to(pos) / radius, 0.0, 1.0)
		if k > 0.0:
			player(world, p.player_id, weak * k, strong * k, seconds)
