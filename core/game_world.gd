class_name GameWorld
extends Node2D
## The deterministic simulation. step(inputs) advances exactly one fixed tick and is the
## only entry point that mutates game state. In normal play _physics_process samples local
## input and calls step(); tests/AI/replays/rollback can call step() themselves.
##
## Signals are for visual-only listeners (FX, audio, HUD). Listeners must never mutate
## simulation state.

signal projectile_fired(pos: Vector2, dir: Vector2, owner_id: int, weapon_id: int)
## An instant beam was drawn from `from` to `to`.
signal beam_fired(from: Vector2, to: Vector2, owner_id: int)
## One tick of a reflected beam sweeping out of `owner_id`'s shield.
signal beam_swept(from: Vector2, to: Vector2, owner_id: int)
## `pos` is where the fist ended up; `hit_surface` = it struck level geometry.
signal player_punched(player_id: int, pos: Vector2, dir: Vector2, hit_surface: bool, hit_player: bool)
signal weapon_thrown(pos: Vector2, dir: Vector2, player_id: int)
signal weapon_exploded(pos: Vector2, owner_id: int)
## An explosion knocked `player_id`'s gun out of their hand.
signal player_disarmed(player_id: int, pos: Vector2)
signal weapon_picked_up(player_id: int, pos: Vector2, weapon_id: int)
signal weapon_switched(player_id: int)
signal grenade_bounced(pos: Vector2, normal: Vector2)
signal turret_fired(pos: Vector2, dir: Vector2)
## A player's shot hit turret `index`.
signal turret_hit(index: int, pos: Vector2, player_id: int)
## Stock mode: `player_id` lost their last life.
signal player_eliminated(player_id: int)
signal weapon_reload_started(player_id: int)
## Pulled the trigger on a completely empty weapon.
signal weapon_dry_fired(player_id: int)
## A projectile bounced off `player_id`'s back shield.
signal projectile_blocked(pos: Vector2, dir: Vector2, player_id: int)
signal player_rolled(player_id: int, pos: Vector2, dir: int)
signal projectile_grabbed(pos: Vector2, player_id: int)
signal projectile_thrown(pos: Vector2, dir: Vector2, player_id: int)
signal projectile_hit_wall(pos: Vector2, normal: Vector2)
signal player_hit(player_id: int, pos: Vector2, dir: Vector2, damage: int)
signal player_died(player_id: int, pos: Vector2)
signal player_respawned(player_id: int, pos: Vector2)
signal player_slid(player_id: int, feet_pos: Vector2, dir: int)
signal player_wall_jumped(player_id: int, wall_pos: Vector2, away_dir: int)
## A wall jump soon after impact that bounced back the full impact speed.
signal player_wall_bounced(player_id: int, wall_pos: Vector2, away_dir: int, speed: float)
signal player_air_kicked(player_id: int, kick_pos: Vector2, push_dir: Vector2)
signal player_jumped(player_id: int, feet_pos: Vector2)
signal player_landed(player_id: int, feet_pos: Vector2, fall_speed: float)
## Player reversed direction on the ground at speed (`dir` = new direction).
signal player_turned(player_id: int, feet_pos: Vector2, dir: int)
signal match_won(player_id: int)
## `killer_id` is -1 for environmental deaths.
signal player_killed(victim_id: int, killer_id: int)
## A shot hit the player who originally fired it after being reflected: long hitstun.
signal player_staggered(player_id: int, pos: Vector2)
## A shot with a long reflect chain hit someone.
signal chain_hit(pos: Vector2, chain: int)
## The match is over and the world has stopped: show results.
signal match_finished(winner_id: int)

## Seed for the gameplay RNG (shot spread etc.). Same seed + same inputs = same match.
@export var rng_seed: int = 1337
## When false, nothing advances unless step() is called manually (tests, rollback).
@export var auto_sample_input: bool = true
## First player to this many kills wins the match (0 = endless). After the winning kill
## the game keeps running for results_delay_ticks (the winning-blow slow-mo), then stops
## and match_finished is emitted (results screen).
@export var kills_to_win: int = 5
@export var results_delay_ticks: int = 75
## Normal game speed (1 = real time). Slow motion is relative to this.
@export var normal_time_scale: float = 0.8
## Ordinary-hit freezes can't happen more often than once per this many ticks.
@export var minor_hitstop_cooldown_ticks: int = 20
## Ticks of "3, 2, 1, GO" (players can't act) when begin_countdown() is called.
@export var countdown_ticks: int = 150
## Weapons every player spawns (and respawns) with: see Weapons for ids.
@export var start_weapons: Array[int] = [Weapons.PELLET]
## Throwables (Throwables ids) every player (re)spawns with.
@export var start_throwables: Array[int] = [Throwables.FRAG]
## Players below this y die (fell out of the level).
@export var kill_y: float = 1000.0
## Stock mode: lives per player (0 = off; then kills_to_win decides the match). The last
## player with lives left wins.
@export var stock_lives: int = 0
## REFLECT mode: a roll shield sends shots (and grenades) straight out from its face
## (`Player.shield_normal()`) instead of back toward whoever fired them.
@export var reflect_perpendicular: bool = false

# --- Simulation state ---
var tick: int = 0
var hitstop_ticks: int = 0
## Winner of the match that just ended (-1 while a match is in progress).
var match_winner: int = -1
var results_delay_left: int = 0
## True once the match is over: step() does nothing.
var frozen: bool = false
## Ticks left in the start countdown (players can't act).
var countdown_left: int = 0
var _last_minor_hitstop_tick: int = -1000

# --- Match stats (per player, for the results screen; never affect gameplay) ---
var stat_kills: Array[int] = []
var stat_deaths: Array[int] = []
var stat_damage: Array[int] = []
var stat_best_chain: Array[int] = []
## Stock mode: lives left per player (simulation state).
var lives: Array[int] = []
var players: Array[Player] = []
var scores: Array[int] = []
var rng := RandomNumberGenerator.new()
var projectiles: ProjectileManager
var pickups: PickupManager
var turrets: TurretManager

## Simulation pacing: sim ticks per physics frame (1 = normal speed, 0.05 = nearly
## frozen). Set by SlowMotion. This only changes WHEN step() runs in real time, never what
## a step does, so the simulation stays deterministic. Engine.time_scale is NOT used for
## this, because Godot keeps running 60 physics ticks per real second and only scales
## `delta`, which a fixed-step sim ignores.
var time_scale: float = 1.0
var _pace_accum: float = 0.0
## Visual only: how slowed time is, 0 (normal) .. 1 (SlowMotion.min_scale). Set by SlowMotion.
var slowmo_amount: float = 0.0

var spawn_points: Array[Vector2] = []
## Online play: when set, this drives stepping (lockstep over the network) instead of
## local sampling. See autoload/net.gd.
var net: Node
var sampler := InputSampler.new()
## Presses made during hitstop, replayed on the next simulated tick.
var _carried: Array[PlayerInput] = []
## player_id -> BotController for AI-driven players (input source only).
var _bots: Dictionary = {}
## player_id -> input device (InputActions) for human players.
var _devices: Dictionary = {}


func _init() -> void:
	rng.seed = rng_seed
	projectiles = ProjectileManager.new()
	projectiles.name = "Projectiles"
	projectiles.world = self
	pickups = PickupManager.new()
	pickups.name = "Pickups"
	pickups.world = self
	turrets = TurretManager.new()
	turrets.name = "Turrets"
	turrets.world = self


func _ready() -> void:
	rng.seed = rng_seed
	time_scale = normal_time_scale
	player_hit.connect(_record_damage)
	add_child(pickups)
	add_child(turrets)
	add_child(projectiles)


func add_player(p: Player) -> void:
	players.append(p)
	scores.append(0)
	stat_kills.append(0)
	stat_deaths.append(0)
	stat_damage.append(0)
	stat_best_chain.append(0)
	lives.append(stock_lives)
	_carried.append(PlayerInput.new())
	add_child(p)
	p.reset_loadout(start_weapons, start_throwables)
	move_child(projectiles, -1)


func get_player(id: int) -> Player:
	if id < 0 or id >= players.size():
		return null
	return players[id]


func _physics_process(_delta: float) -> void:
	if not auto_sample_input:
		return
	if net != null:
		net.call("drive", self)
		return
	# Sample every physics frame so no press is lost while slowed; only step when the
	# pacing accumulator says a sim tick is due.
	var inputs: Array[PlayerInput] = sample_local_inputs()
	if hitstop_ticks > 0:
		# Hitstop is a real-time freeze: it is never stretched by slow motion.
		step(inputs)
		return
	_pace_accum += clampf(time_scale, 0.0, 1.0)
	if _pace_accum < 1.0:
		_carry_presses(inputs)
		return
	_pace_accum = minf(_pace_accum - 1.0, 1.0)
	step(inputs)


func _process(_delta: float) -> void:
	var alpha: float = render_alpha()
	for p: Player in players:
		p.apply_render_interpolation(alpha)
	projectiles.apply_render_interpolation(alpha, slowmo_amount)


## How far rendering is between the previous sim tick (0) and the latest one (1).
func render_alpha() -> float:
	if not auto_sample_input:
		return 1.0
	return clampf(_pace_accum + Engine.get_physics_interpolation_fraction() * time_scale, 0.0, 1.0)


func _carry_presses(inputs: Array[PlayerInput]) -> void:
	for i: int in mini(inputs.size(), _carried.size()):
		_carried[i].merge_presses_from(inputs[i])


func sample_local_inputs() -> Array[PlayerInput]:
	var inputs: Array[PlayerInput] = []
	for p: Player in players:
		if _bots.has(p.player_id):
			inputs.append((_bots[p.player_id] as BotController).think(self, p))
		else:
			inputs.append(sampler.sample(device_of(p.player_id), p.global_position, self))
	return inputs


## Debug: let an AI (BotController) produce this player's input instead of local devices.
func set_bot(player_id: int, enabled: bool) -> void:
	if enabled:
		_bots[player_id] = BotController.new(rng_seed + player_id)
	else:
		_bots.erase(player_id)


## Assigns a human player's input device (see InputActions).
func set_device(player_id: int, device: int) -> void:
	_devices[player_id] = device
	var p: Player = get_player(player_id)
	if p != null:
		sampler.set_initial_aim(device, Vector2(p.facing, 0))


## Default when unassigned: P1 keyboard+mouse, P2 gamepad 1, P3 gamepad 2, ...
func device_of(player_id: int) -> int:
	if _devices.has(player_id):
		return _devices[player_id]
	return InputActions.KEYBOARD_MOUSE if player_id == 0 else InputActions.FIRST_PAD + player_id - 1


func is_bot(player_id: int) -> bool:
	return _bots.has(player_id)


## Advance the simulation by exactly one tick.
func step(inputs: Array[PlayerInput]) -> void:
	for p: Player in players:
		p.begin_tick()
	projectiles.store_render_prev()
	if frozen:
		return
	if hitstop_ticks > 0:
		hitstop_ticks -= 1
		_carry_presses(inputs)
		return
	tick += 1
	if match_winner >= 0:
		results_delay_left -= 1
		if results_delay_left <= 0:
			frozen = true
			match_finished.emit(match_winner)
			return
	var counting_down: bool = countdown_left > 0
	if counting_down:
		countdown_left -= 1
	for i: int in players.size():
		var inp: PlayerInput = inputs[i].copy() if i < inputs.size() else PlayerInput.new()
		if counting_down:
			# Countdown: players can't act yet (they keep their aim and can still fall).
			var aim: Vector2 = players[i].aim
			inp = PlayerInput.new()
			inp.aim = aim
		inp.merge_presses_from(_carried[i])
		_carried[i].clear_presses()
		players[i].simulate(inp, self)
	if not counting_down:
		turrets.tick(players)
	projectiles.tick(players)
	pickups.tick(players)
	for p: Player in players:
		if p.alive and p.global_position.y > kill_y:
			kill_player(p)


## `minor` freezes (ordinary hits) are skipped if another minor freeze happened in the
## last minor_hitstop_cooldown_ticks, so rapid-fire hits don't chain into constant
## stutter that reads as lag. Big moments (kills, reflects, explosions) always freeze.
func add_hitstop(ticks: int, minor: bool = false) -> void:
	if ticks <= 0:
		return
	if minor:
		if tick - _last_minor_hitstop_tick < minor_hitstop_cooldown_ticks:
			return
		_last_minor_hitstop_tick = tick
	hitstop_ticks = maxi(hitstop_ticks, ticks)


## Fires weapon `weapon_id` from `p` and returns the actual shot direction (after spread),
## which the player uses for recoil. A muzzle inside a wall still fires (and still recoils).
func fire_weapon(p: Player, weapon_id: int) -> Vector2:
	var def: WeaponDef = Weapons.get_def(weapon_id)
	var spread: float = deg_to_rad(def.spread_degrees)
	var dir: Vector2 = p.aim.rotated(rng.randf_range(-spread, spread))
	var muzzle: Vector2 = p.global_position + dir * p.tuning.muzzle_distance
	if not projectiles.raycast_world(p.global_position, muzzle).is_empty():
		projectile_hit_wall.emit(muzzle, -dir)
		return dir
	if def.hitscan:
		projectiles.fire_beam(weapon_id, p.player_id, muzzle, dir, players)
	else:
		projectiles.spawn_from_weapon(weapon_id, p.player_id, muzzle, dir, p.velocity)
	projectile_fired.emit(muzzle, dir, p.player_id, weapon_id)
	return dir


## Unarmed punch along `p`'s aim. Hits players in reach (a roll shield doesn't block
## fists). Striking a surface pushes the puncher off it; otherwise they lunge slightly.
func punch(p: Player) -> void:
	var dir: Vector2 = p.aim
	var from: Vector2 = p.global_position
	var to: Vector2 = from + dir * p.tuning.punch_reach
	var wall: Dictionary = projectiles.raycast_world(from, to)
	if not wall.is_empty():
		to = wall["position"]
	# Physical shots in the fist's path get punched back.
	projectiles.punch_reflect(p, from, to, dir)
	var hit_player: bool = false
	for other: Player in players:
		if other == p or not other.alive or other.is_invulnerable():
			continue
		if not Collide.segment_rect(from, to, other.hurtbox().grow(p.tuning.punch_radius)):
			continue
		hit_player = true
		var lethal: bool = other.take_hit(p.tuning.punch_damage, dir, p.player_id, p.tuning.punch_knockback_mult)
		if lethal:
			add_hitstop(projectiles.kill_hitstop_ticks)
		else:
			add_hitstop(projectiles.hit_hitstop_ticks, true)
		player_hit.emit(other.player_id, other.global_position, dir, p.tuning.punch_damage)
		if lethal:
			kill_player(other)
	if not wall.is_empty():
		p.velocity -= dir * p.tuning.punch_surface_boost  # push off the surface
		p.jump_cut_armed = false
	else:
		p.velocity += dir * p.tuning.punch_lunge
	player_punched.emit(p.player_id, to, dir, not wall.is_empty(), hit_player)


## Throws `p`'s current weapon (full or empty) along its aim. It explodes on impact.
func throw_weapon(p: Player, weapon_id: int) -> void:
	var from: Vector2 = p.global_position + p.aim * p.tuning.muzzle_distance
	if not projectiles.raycast_world(p.global_position, from).is_empty():
		from = p.global_position  # hand is inside a wall: release from the body instead
	# Throw speed: halved in the first half of a dodge roll, doubled in the second half.
	var mult: float = 1.0
	if p.roll_phase == Player.RollPhase.ROLLING:
		var first_half: bool = p.roll_progress < p.tuning.roll_ticks * 0.5
		mult = projectiles.roll_throw_early_mult if first_half else projectiles.roll_throw_late_mult
	# The thrower's own velocity carries into the throw.
	var throw_velocity: Vector2 = p.aim * projectiles.weapon_throw_speed * mult \
		+ p.velocity * projectiles.throw_inherit_velocity
	projectiles.spawn_thrown_weapon(weapon_id, p.player_id, from, throw_velocity)
	weapon_thrown.emit(from, p.aim, p.player_id)


## Throws grenade `throwable_id` from `p`'s hand along the aim, plus the thrower's velocity.
## Normally it's practically a drop (grenade_throw_speed); only during a dodge roll is it
## really thrown (grenade_roll_throw_speed).
func throw_grenade(p: Player, throwable_id: int, wind_up: float = 0.0) -> void:
	var from: Vector2 = p.global_position + p.aim * p.tuning.muzzle_distance
	if not projectiles.raycast_world(p.global_position, from).is_empty():
		from = p.global_position  # hand is inside a wall: release from the body instead
	var speed: float = lerpf(projectiles.grenade_throw_speed, projectiles.grenade_charged_throw_speed, clampf(wind_up, 0.0, 1.0))
	if p.roll_phase == Player.RollPhase.ROLLING:
		speed = projectiles.grenade_roll_throw_speed
	var throw_velocity: Vector2 = p.aim * speed \
		+ p.velocity * projectiles.grenade_inherit_velocity
	projectiles.spawn_grenade(throwable_id, p.player_id, from, throw_velocity)
	weapon_thrown.emit(from, p.aim, p.player_id)


func kill_player(p: Player) -> void:
	if not p.alive:
		return
	var death_pos: Vector2 = p.global_position
	var scorer: int = p.last_attacker_id
	p.die()
	if scorer >= 0 and scorer != p.player_id and scorer < scores.size():
		scores[scorer] += 1
	else:
		# Environmental death: every other player scores.
		for other: Player in players:
			if other != p:
				scores[other.player_id] += 1
	stat_deaths[p.player_id] += 1
	var killer: int = scorer if scorer >= 0 and scorer != p.player_id and scorer < players.size() else -1
	if killer >= 0:
		stat_kills[killer] += 1
	player_died.emit(p.player_id, death_pos)
	player_killed.emit(p.player_id, killer)
	if stock_lives > 0:
		lives[p.player_id] = maxi(lives[p.player_id] - 1, 0)
		if lives[p.player_id] == 0:
			p.eliminated = true
			player_eliminated.emit(p.player_id)
		if match_winner < 0:
			var left: Array[int] = []
			for other: Player in players:
				if not other.eliminated:
					left.append(other.player_id)
			if left.size() <= 1 and players.size() > 1:
				match_winner = left[0] if left.size() == 1 else (killer if killer >= 0 else 0)
				results_delay_left = results_delay_ticks
				match_won.emit(match_winner)
		return
	if kills_to_win > 0 and match_winner < 0:
		for i: int in scores.size():
			if scores[i] >= kills_to_win:
				match_winner = i
				results_delay_left = results_delay_ticks
				match_won.emit(i)
				break


## Online desync check: a hash of the important simulation state. Identical on every
## machine as long as the simulations agree.
func state_checksum() -> int:
	var parts: Array = [tick, hitstop_ticks, scores]
	for p: Player in players:
		parts.append_array([p.global_position.snappedf(0.01), p.velocity.snappedf(0.01), p.health, p.alive, p.action, p.roll_phase])
	parts.append(projectiles.projectiles.size())
	for pr: Projectile in projectiles.projectiles:
		parts.append(pr.position.snappedf(0.01))
	return hash(parts)


## Starts the "3, 2, 1, GO" countdown (players can't act until it ends).
func begin_countdown() -> void:
	countdown_left = countdown_ticks


## Records `player_id` taking part in a reflect chain of length `chain` (stats only).
func record_chain(player_id: int, chain: int) -> void:
	if player_id >= 0 and player_id < stat_best_chain.size():
		stat_best_chain[player_id] = maxi(stat_best_chain[player_id], chain)


func _record_damage(victim_id: int, _pos: Vector2, _dir: Vector2, damage: int) -> void:
	var victim: Player = get_player(victim_id)
	if victim == null:
		return
	var attacker: int = victim.last_attacker_id
	if attacker >= 0 and attacker != victim_id and attacker < stat_damage.size():
		stat_damage[attacker] += damage


## Respawns at the spawn point farthest from the nearest living opponent.
func respawn_player(p: Player) -> void:
	var best: Vector2 = p.spawn_position
	var best_dist: float = -1.0
	for sp: Vector2 in spawn_points:
		var nearest: float = INF
		for other: Player in players:
			if other != p and other.alive:
				nearest = minf(nearest, sp.distance_to(other.global_position))
		if nearest > best_dist:
			best_dist = nearest
			best = sp
	p.respawn(best)
	p.reset_loadout(start_weapons, start_throwables)
	player_respawned.emit(p.player_id, best)
