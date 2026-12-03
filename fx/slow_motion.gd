class_name SlowMotion
extends Node
## Bullet-time: the closer any projectile is to a player it can hit (whatever its
## direction), the slower time runs, down to nearly a standstill right next to them.
##
## It sets GameWorld.time_scale (how often the sim steps in real time) and only READS
## simulation state, so the sim stays deterministic. Players and projectiles are drawn
## interpolated between ticks, so motion stays smooth while slowed. Spark particles in the
## "fx_particles" group are slowed to match.

## Slow-mo starts when a projectile comes within this distance of a player.
@export var near_radius: float = 100.0
## At or inside this distance, time is at its slowest.
@export var full_slow_radius: float = 32.0
## Time scale at the slowest point (nearly a standstill).
@export var min_scale: float = 0.2
## Curve from near_radius to full_slow_radius: 1 = linear, higher = stays fast longer and
## then drops off sharply near the player.
@export var falloff_power: float = 1.5
## Responsiveness (per real second) when slowing down / speeding back up.
@export var slow_in_rate: float = 25.0
@export var speed_up_rate: float = 10.0
## Safety valve: after this many real seconds of continuous heavy slow-mo, time recovers
## until the danger clears, so a projectile hovering near a player can't stall the game.
@export var max_slow_seconds: float = 2.0
## "Heavy" slow-mo for the safety valve means time_scale below this.
@export var heavy_threshold: float = 0.5

## Winning blow: time runs at this scale...
@export var killcam_scale: float = 0.2
## ...for this many real seconds after the match-winning kill (counted after its hitstop).
@export var killcam_seconds: float = 0.5

## Catch window: while any player holds a caught projectile, time runs at this scale so
## they can aim. Ends when they throw (or the auto-throw at grab_max_hold_ticks).
@export var catch_scale: float = 0.2

var world: GameWorld
var _killcam_left: float = 0.0
var _heavy_time: float = 0.0
var _exhausted: bool = false


func _ready() -> void:
	if world != null:
		world.match_won.connect(_on_match_won)




func _on_match_won(_player_id: int) -> void:
	_killcam_left = killcam_seconds


func _process(delta: float) -> void:
	var real_dt: float = delta
	var normal: float = _normal()
	var target: float = normal
	if world != null:
		target = _target_scale()

	if target < heavy_threshold:
		_heavy_time += real_dt
		if _heavy_time > max_slow_seconds:
			_exhausted = true
	else:
		_heavy_time = 0.0
		_exhausted = false
	if _exhausted:
		target = normal
	if world != null and _anyone_holding():
		target = minf(target, catch_scale)
	if _killcam_left > 0.0 and world != null:
		if world.hitstop_ticks == 0:
			_killcam_left -= real_dt
		target = minf(target, killcam_scale)

	if world == null:
		return
	if world.net != null and not Net.is_host:
		# Online client: the host decides the time scale (it arrives with every frame).
		# Only mirror it for visuals.
		world.slowmo_amount = clampf((normal - world.time_scale) / maxf(normal - min_scale, 0.001), 0.0, 1.0)
		for node: Node in get_tree().get_nodes_in_group(&"fx_particles"):
			(node as GPUParticles2D).speed_scale = world.time_scale
		return
	var current: float = world.time_scale
	var rate: float = slow_in_rate if target < current else speed_up_rate
	current = lerpf(current, target, 1.0 - exp(-rate * real_dt))
	if absf(current - normal) < 0.01 and target == normal:
		current = normal
	world.time_scale = current
	world.slowmo_amount = clampf((normal - current) / maxf(normal - min_scale, 0.001), 0.0, 1.0)
	for node: Node in get_tree().get_nodes_in_group(&"fx_particles"):
		(node as GPUParticles2D).speed_scale = current


func _exit_tree() -> void:
	if world != null:
		world.time_scale = world.normal_time_scale


func _anyone_holding() -> bool:
	for pl: Player in world.players:
		if pl.alive and pl.action == Player.Action.HOLDING:
			return true
	return false


## Players attempting a grab (or holding a catch) don't trigger proximity slow motion;
## the catch window has its own slow-down (catch_scale).
func _is_grabbing(pl: Player) -> bool:
	return pl.action == Player.Action.GRAB_ACTIVE or pl.action == Player.Action.HOLDING


## Slowest time scale demanded by any projectile near any player it can hit. Each
## projectile's slowdown is scaled by its slowmo_factor (thrown weapons slow time half as
## much as bullets).
func _target_scale() -> float:
	var normal: float = _normal()
	var slowest: float = normal
	var span: float = maxf(normal - min_scale, 0.001)
	for p: Projectile in world.projectiles.projectiles:
		p.slowmo_cause = 0.0
		if not p.alive or p.state == Projectile.State.HELD:
			continue
		for pl: Player in world.players:
			if not pl.alive or pl.player_id == p.owner_id or _is_grabbing(pl) or pl.is_invulnerable():
				continue
			var dist: float = pl.global_position.distance_to(p.position)
			if dist >= near_radius:
				continue
			var t: float = clampf((dist - full_slow_radius) / maxf(near_radius - full_slow_radius, 0.001), 0.0, 1.0)
			var full: float = lerpf(min_scale, normal, pow(t, falloff_power))
			var scale: float = lerpf(normal, full, p.slowmo_factor)
			slowest = minf(slowest, scale)
			# Remember how much THIS projectile is slowing time (only these get the circle).
			p.slowmo_cause = maxf(p.slowmo_cause, clampf((normal - scale) / span, 0.0, 1.0))
	return slowest


## Normal game speed (GameWorld.normal_time_scale); slow motion is relative to it.
func _normal() -> float:
	return world.normal_time_scale if world != null else 1.0
