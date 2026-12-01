class_name GameWorld
extends Node2D
## The deterministic simulation. step(inputs) advances exactly one fixed tick and is the
## only entry point that mutates game state. In normal play _physics_process samples local
## input and calls step(); tests/AI/replays/rollback can call step() themselves.
##
## Signals are for visual-only listeners (FX, audio, HUD). Listeners must never mutate
## simulation state.

signal projectile_fired(pos: Vector2, dir: Vector2, owner_id: int)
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
signal player_jumped(player_id: int, feet_pos: Vector2)
signal player_landed(player_id: int, feet_pos: Vector2, fall_speed: float)
## Player reversed direction on the ground at speed (`dir` = new direction).
signal player_turned(player_id: int, feet_pos: Vector2, dir: int)
signal match_won(player_id: int)

## Seed for the gameplay RNG (shot spread etc.). Same seed + same inputs = same match.
@export var rng_seed: int = 1337
## When false, nothing advances unless step() is called manually (tests, rollback).
@export var auto_sample_input: bool = true
## First player to this many kills wins the match (0 = endless). After a win the scores
## reset once match_reset_ticks have passed.
@export var kills_to_win: int = 5
@export var match_reset_ticks: int = 240
## Players below this y die (fell out of the level).
@export var kill_y: float = 1000.0

# --- Simulation state ---
var tick: int = 0
var hitstop_ticks: int = 0
## Winner of the match that just ended (-1 while a match is in progress).
var match_winner: int = -1
var match_reset_left: int = 0
var players: Array[Player] = []
var scores: Array[int] = []
var rng := RandomNumberGenerator.new()
var projectiles: ProjectileManager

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
var sampler := InputSampler.new()
## Presses made during hitstop, replayed on the next simulated tick.
var _carried: Array[PlayerInput] = []
## player_id -> BotController for AI-driven players (input source only).
var _bots: Dictionary = {}


func _init() -> void:
	rng.seed = rng_seed
	projectiles = ProjectileManager.new()
	projectiles.name = "Projectiles"
	projectiles.world = self


func _ready() -> void:
	rng.seed = rng_seed
	add_child(projectiles)


func add_player(p: Player) -> void:
	players.append(p)
	scores.append(0)
	_carried.append(PlayerInput.new())
	add_child(p)
	move_child(projectiles, -1)


func get_player(id: int) -> Player:
	if id < 0 or id >= players.size():
		return null
	return players[id]


func _physics_process(_delta: float) -> void:
	if not auto_sample_input:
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
			inputs.append(sampler.sample(p.player_id, p.global_position, self))
	return inputs


## Debug: let an AI (BotController) produce this player's input instead of local devices.
func set_bot(player_id: int, enabled: bool) -> void:
	if enabled:
		_bots[player_id] = BotController.new(rng_seed + player_id)
	else:
		_bots.erase(player_id)


func is_bot(player_id: int) -> bool:
	return _bots.has(player_id)


## Advance the simulation by exactly one tick.
func step(inputs: Array[PlayerInput]) -> void:
	for p: Player in players:
		p.begin_tick()
	projectiles.store_render_prev()
	if hitstop_ticks > 0:
		hitstop_ticks -= 1
		_carry_presses(inputs)
		return
	tick += 1
	if match_winner >= 0:
		match_reset_left -= 1
		if match_reset_left <= 0:
			match_winner = -1
			for i: int in scores.size():
				scores[i] = 0
	for i: int in players.size():
		var inp: PlayerInput = inputs[i].copy() if i < inputs.size() else PlayerInput.new()
		inp.merge_presses_from(_carried[i])
		_carried[i].clear_presses()
		players[i].simulate(inp, self)
	projectiles.tick(players)
	for p: Player in players:
		if p.alive and p.global_position.y > kill_y:
			kill_player(p)


func add_hitstop(ticks: int) -> void:
	hitstop_ticks = maxi(hitstop_ticks, ticks)


## Fires `p`'s gun and returns the actual shot direction (after spread), which the
## player uses for recoil. A muzzle inside a wall still fires (and still recoils).
func spawn_shot(p: Player) -> Vector2:
	var spread: float = deg_to_rad(p.tuning.shot_spread_degrees)
	var dir: Vector2 = p.aim.rotated(rng.randf_range(-spread, spread))
	var muzzle: Vector2 = p.global_position + dir * p.tuning.muzzle_distance
	if not projectiles.raycast_world(p.global_position, muzzle).is_empty():
		projectile_hit_wall.emit(muzzle, -dir)
		return dir
	projectiles.spawn(p.player_id, muzzle, dir * p.tuning.shot_speed, p.tuning.shot_damage)
	projectile_fired.emit(muzzle, dir, p.player_id)
	return dir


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
	player_died.emit(p.player_id, death_pos)
	if kills_to_win > 0 and match_winner < 0:
		for i: int in scores.size():
			if scores[i] >= kills_to_win:
				match_winner = i
				match_reset_left = match_reset_ticks
				match_won.emit(i)
				break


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
	player_respawned.emit(p.player_id, best)
