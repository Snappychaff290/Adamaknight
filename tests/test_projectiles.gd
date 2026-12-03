extends Node2D
## Headless gameplay tests. Drives GameWorld.step() manually with scripted inputs.
## Exit code 0 = all passed, 1 = failure. Run (see CLAUDE.md):
##   godot --headless --path . res://tests/test_projectiles.tscn

const ENEMY_ID: int = 1

var world: GameWorld
var player: Player
var shooter: Player
var _failures: int = 0


func _ready() -> void:
	world = GameWorld.new()
	world.auto_sample_input = false
	add_child(world)
	var level := LevelGeometry.new()
	level.solids = [Rect2(0, 340, 640, 20)]
	world.add_child(level)
	player = Player.new()
	player.setup(0, Palette.player_color(0), Vector2(100, 320), PlayerTuning.new())
	world.add_player(player)
	shooter = Player.new()
	shooter.setup(ENEMY_ID, Palette.player_color(ENEMY_ID), Vector2(400, 320), PlayerTuning.new())
	world.add_player(shooter)
	_run.call_deferred()


func _run() -> void:
	await _idle(30)  # land on the floor
	await _test_roll_shield_reflects_to_shooter()
	await _idle(40)
	await _test_roll_with_shield_turned_away_gets_hit()
	await _idle(60)
	await _test_back_hit_without_roll_damages_and_freezes()
	await _idle(40)
	await _test_grab_and_throw()
	await _idle(40)
	await _test_grab_whiff_recovery()
	await _idle(60)
	await _test_laser_cannot_be_caught()
	await _idle(60)
	await _test_thrown_weapon_explodes_through_roll()
	await _idle(60)
	await _test_clip_reload_and_empty()
	await _idle(60)
	await _test_punch_reflects_physical_only()
	await _idle(60)
	await _test_grenades()
	if _failures == 0:
		print("ALL TESTS PASSED")
	else:
		printerr("%d TEST ASSERTION(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## Player faces away from the shot (shield on the side facing it) and rolls: the spinning
## shield meets the shot early in the roll and reflects it to the shooter.
func _test_roll_shield_reflects_to_shooter() -> void:
	var start_health: int = player.health
	var incoming_speed: float = 240.0
	var proj: Projectile = world.projectiles.spawn(ENEMY_ID, player.global_position + Vector2(16, 0), Vector2(-incoming_speed, 0), 20)
	var saw_hitstop: bool = false
	var saw_rolling: bool = false
	for t: int in 20:
		var inp := _make_input(Vector2.LEFT)
		inp.set_buttons(PlayerInput.ROLL, PlayerInput.ROLL if t == 0 else 0)
		await _step(inp)
		saw_rolling = saw_rolling or player.roll_phase == Player.RollPhase.ROLLING
		saw_hitstop = saw_hitstop or world.hitstop_ticks > 0
		if proj.state == Projectile.State.DEFLECTED or not proj.alive:
			break
	_check(saw_rolling, "roll: player enters ROLLING")
	_check(proj.alive, "roll shield: projectile survives")
	_check(proj.state == Projectile.State.DEFLECTED, "roll shield: state is DEFLECTED")
	_check(proj.owner_id == player.player_id, "roll shield: ownership transferred to the roller")
	var to_shooter: Vector2 = (shooter.global_position - proj.global_position).normalized()
	_check(proj.velocity.normalized().dot(to_shooter) > 0.99, "roll shield: reflected toward the shooter")
	_check(is_equal_approx(proj.velocity.length(), incoming_speed * player.tuning.shield_reflect_speed_mult), "roll shield: sped up by shield_reflect_speed_mult")
	_check(saw_hitstop, "roll shield: triggered hitstop")
	_check(player.health == start_health, "roll shield: roller took no damage")
	var shooter_health: int = shooter.health
	await _idle(90)
	_check(shooter.health < shooter_health, "roll shield: reflected shot damages the original shooter")
	_check(player.roll_phase == Player.RollPhase.NONE, "roll: recovers")


## Rolling is not immunity: with the shield on the far side, the shot hits the body.
func _test_roll_with_shield_turned_away_gets_hit() -> void:
	var start_health: int = player.health
	var proj: Projectile = world.projectiles.spawn(ENEMY_ID, player.global_position + Vector2(20, 0), Vector2(-240, 0), 20)
	for t: int in 10:
		var inp := _make_input(Vector2.RIGHT)  # facing the shot, shield on the back (left)
		inp.set_buttons(PlayerInput.ROLL, PlayerInput.ROLL if t == 0 else 0)
		await _step(inp)
	_check(not proj.alive or proj.owner_id == ENEMY_ID, "roll: shot not reflected by a shield facing away")
	_check(player.health == start_health - 20, "roll: body still takes damage (%d -> %d)" % [start_health, player.health])


## Not rolling = no shield, even from behind: the shot hits and freezes the game briefly.
func _test_back_hit_without_roll_damages_and_freezes() -> void:
	var start_health: int = player.health
	var proj: Projectile = world.projectiles.spawn(ENEMY_ID, player.global_position + Vector2(48, 0), Vector2(-240, 0), 20)
	var max_hitstop: int = 0
	for t: int in 20:
		await _step(_make_input(Vector2.LEFT))  # back turned to the shot
		max_hitstop = maxi(max_hitstop, world.hitstop_ticks)
	_check(not is_instance_valid(proj) or not proj.alive, "hit: projectile consumed")
	_check(player.health == start_health - 20, "hit: player took damage (%d -> %d)" % [start_health, player.health])
	_check(max_hitstop >= world.projectiles.hit_hitstop_ticks, "hit: gameplay freezes for hit_hitstop_ticks")


func _test_grab_and_throw() -> void:
	var proj: Projectile = world.projectiles.spawn(ENEMY_ID, player.global_position + Vector2(48, 0), Vector2(-240, 0), 20)
	var held: bool = false
	var pressed_once: bool = false
	for t: int in 20:
		var inp := _make_input(Vector2.RIGHT)
		# Grab is a single-tick check: press when the shot is in reach next tick.
		var reach: float = player.tuning.grab_radius + proj.radius + 4.0
		if not pressed_once and proj.position.distance_to(player.grab_center()) <= reach:
			inp.set_buttons(PlayerInput.GRAB, PlayerInput.GRAB)
			pressed_once = true
		elif pressed_once:
			inp.set_buttons(PlayerInput.GRAB, 0)  # keep holding
		await _step(inp)
		if proj.state == Projectile.State.HELD:
			held = true
			break
	_check(held, "grab: projectile becomes HELD")
	_check(player.held_projectile_id == proj.id, "grab: player holds it")
	var release := _make_input(Vector2.UP)
	release.set_buttons(PlayerInput.ROLL, PlayerInput.ROLL)  # release grab + roll at once
	await _step(release)
	_check(proj.state == Projectile.State.FLYING, "throw: thrown the moment grab is released")
	_check(proj.owner_id == player.player_id, "throw: owned by thrower")
	_check(proj.velocity.y < 0.0 and absf(proj.velocity.x) < 0.001, "throw: goes in aim direction")
	_check(player.held_projectile_id == -1, "throw: hand empty")
	_check(player.roll_phase == Player.RollPhase.ROLLING, "throw: no lockout, can roll the same tick")


func _test_grab_whiff_recovery() -> void:
	var inp := _make_input(Vector2.RIGHT)
	inp.set_buttons(PlayerInput.GRAB, PlayerInput.GRAB)
	await _step(inp)
	await _idle(player.tuning.grab_active_ticks)
	_check(player.action == Player.Action.NONE, "grab whiff: instantaneous, no lockout")


## Laser shots are not catchable: a grab timed like a pellet catch still gets hit.
func _test_laser_cannot_be_caught() -> void:
	var start_health: int = player.health
	var proj: Projectile = world.projectiles.spawn_from_weapon(Weapons.LASER, ENEMY_ID, player.global_position + Vector2(60, 0), Vector2.LEFT)
	for t: int in 20:
		var inp := _make_input(Vector2.RIGHT)
		inp.set_buttons(PlayerInput.GRAB, PlayerInput.GRAB)  # mash grab every tick
		await _step(inp)
	_check(not is_instance_valid(proj) or proj.state != Projectile.State.HELD, "laser: cannot be caught")
	_check(player.health < start_health, "laser: hits the grabbing player")


## A thrown weapon explodes on contact and hurts a player even mid-roll (no reflect).
func _test_thrown_weapon_explodes_through_roll() -> void:
	var start_health: int = player.health
	var thrown: Projectile = world.projectiles.spawn_thrown_weapon(Weapons.PELLET, ENEMY_ID, player.global_position + Vector2(40, -6), Vector2(-340, 0))
	for t: int in 30:
		var inp := _make_input(Vector2.LEFT)  # back shield toward the incoming gun
		inp.set_buttons(PlayerInput.ROLL, PlayerInput.ROLL if t == 0 else 0)
		await _step(inp)
	_check(not is_instance_valid(thrown) or not thrown.alive, "thrown weapon: exploded")
	_check(thrown == null or not is_instance_valid(thrown) or thrown.owner_id == ENEMY_ID, "thrown weapon: not reflected by the shield")
	_check(player.health == start_health - world.projectiles.explosion_damage, "thrown weapon: explosion damages a rolling player (%d -> %d)" % [start_health, player.health])


## Beam gun: one shot per clip, auto-reload, and EMPTY once every clip is spent.
func _test_clip_reload_and_empty() -> void:
	var ids: Array[int] = [Weapons.BEAM]
	player.reset_loadout(ids)
	var def: WeaponDef = Weapons.get_def(Weapons.BEAM)
	var shots: int = 0
	for t: int in def.clips * (def.reload_ticks + def.cooldown_ticks + 20):
		var inp := _make_input(Vector2.UP)
		inp.set_buttons(PlayerInput.SHOOT, PlayerInput.SHOOT if t % 4 == 0 else 0)
		var ammo_before: int = player.weapon_ammo[0]
		await _step(inp)
		if player.weapon_ammo[0] < ammo_before:
			shots += 1
	_check(shots == def.clip_size * def.clips, "ammo: fired exactly clip_size x clips shots (%d)" % shots)
	_check(player.weapon_is_empty(), "ammo: weapon is empty after the last clip")


## An unarmed punch sends a pellet (physical) back along the punch, but not a laser (energy).
func _test_punch_reflects_physical_only() -> void:
	var none: Array[int] = []
	player.reset_loadout(none)
	var pellet: Projectile = world.projectiles.spawn_from_weapon(Weapons.PELLET, ENEMY_ID, player.global_position + Vector2(14, 0), Vector2.LEFT)
	pellet.gravity = 0.0
	var laser: Projectile = world.projectiles.spawn_from_weapon(Weapons.LASER, ENEMY_ID, player.global_position + Vector2(14, -20), Vector2.LEFT)
	var punch := _make_input(Vector2.RIGHT)
	punch.set_buttons(PlayerInput.SHOOT, PlayerInput.SHOOT)
	await _step(punch)
	_check(pellet.alive and pellet.owner_id == player.player_id, "punch: pellet now belongs to the puncher")
	_check(pellet.velocity.x > 0.0, "punch: pellet sent along the punch")
	_check(laser.owner_id == ENEMY_ID, "punch: laser (energy) is not punchable")


# ------------------------------------------------------------------ helpers

## Grenades: the equip button puts one in hand, shoot throws it (fuse running), and a
## stick grenade explodes the moment it touches another player.
func _test_grenades() -> void:
	var none: Array[int] = []
	var one_frag: Array[int] = [Throwables.FRAG]
	player.reset_loadout(none, one_frag)
	var equip := _make_input(Vector2.RIGHT)
	equip.set_buttons(PlayerInput.EQUIP_THROWABLE, PlayerInput.EQUIP_THROWABLE)
	await _step(equip)
	_check(player.equipped == Player.Equip.THROWABLE, "grenade: equip button puts it in hand")
	var throw := _make_input(Vector2.RIGHT)
	throw.set_buttons(PlayerInput.SHOOT, PlayerInput.SHOOT)
	await _step(throw)  # press: winds up
	await _step(_make_input(Vector2.RIGHT))  # release: throws
	var frag: Projectile = null
	for p: Projectile in world.projectiles.projectiles:
		if p.kind == Projectile.Kind.GRENADE:
			frag = p
	_check(frag != null and frag.fuse_left > 0, "grenade: thrown with its fuse running")
	_check(player.throwables.is_empty(), "grenade: removed from the inventory")
	_check(player.equipped == Player.Equip.FISTS, "grenade: out of grenades falls back to fists")

	var stick: Projectile = world.projectiles.spawn_grenade(Throwables.STICK, ENEMY_ID, player.global_position + Vector2(30, 0), Vector2(-200, 0))
	stick.gravity = 0.0
	var stick_id: int = stick.id
	var health_before: int = player.health
	for t: int in 30:
		await _step(_make_input(Vector2.RIGHT))
		if world.projectiles.find(stick_id) == null:
			break
	_check(world.projectiles.find(stick_id) == null, "stick grenade: explodes on touching a player")
	_check(player.health < health_before or not player.alive, "stick grenade: the blast hurts")


func _make_input(aim: Vector2) -> PlayerInput:
	var inp := PlayerInput.new()
	inp.aim = aim
	return inp


func _step(inp: PlayerInput) -> void:
	await get_tree().physics_frame
	var inputs: Array[PlayerInput] = [inp]
	world.step(inputs)


func _idle(ticks: int) -> void:
	for t: int in ticks:
		await _step(_make_input(Vector2.RIGHT))


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS  ", what)
	else:
		_failures += 1
		printerr("FAIL  ", what)
