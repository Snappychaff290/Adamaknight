class_name TurretManager
extends Node2D
## Turrets: fixed level guns that shoot at players (REFLECT mode and the training room).
## A SHOOTER fires energy shots straight at a player; a LOBBER lobs frag grenades. Turret
## shots have no owner (owner_id -1), so a roll shield sends them back at the turret
## (`Projectile.source_pos`), and hitting a turret with your own shot counts as a
## `turret_hit`. Simulation state: `turrets` (advanced by tick(), seeded RNG).

enum Kind { SHOOTER, LOBBER }

## Ticks between shots (each turret is staggered at the start).
@export var shooter_interval_ticks: int = 130
@export var lobber_interval_ticks: int = 260
## The barrel glows this many ticks before a shot (telegraph).
@export var warn_ticks: int = 36
@export var shot_speed: float = 150.0
@export var shot_damage: int = 20
@export var shot_radius: float = 4.0
## Hit circle (for shots fired back at it).
@export var radius: float = 9.0
## Ticks of flash after being hit (visual) / no firing after being hit (sim).
@export var stun_ticks: int = 60

class Turret:
	var pos: Vector2
	var kind: int = 0
	var cooldown_left: int = 0
	## Player it aims at (-1 = none yet).
	var target_id: int = -1
	var aim: Vector2 = Vector2.DOWN
	var hits: int = 0
	var stunned_left: int = 0

var world: GameWorld
var turrets: Array[Turret] = []


func set_turrets(points: Array[Vector2], kinds: Array[int]) -> void:
	turrets.clear()
	for i: int in points.size():
		var t := Turret.new()
		t.pos = points[i]
		t.kind = kinds[i] if i < kinds.size() else Kind.SHOOTER
		t.cooldown_left = _interval(t) / 2 + i * 40
		turrets.append(t)


## Rollback snapshot.
func save_state() -> Array:
	var out: Array = []
	for t: Turret in turrets:
		out.append([t.cooldown_left, t.target_id, t.aim, t.hits, t.stunned_left])
	return out


func load_state(data: Array) -> void:
	for i: int in mini(data.size(), turrets.size()):
		var td: Array = data[i]
		turrets[i].cooldown_left = td[0]
		turrets[i].target_id = td[1]
		turrets[i].aim = td[2]
		turrets[i].hits = td[3]
		turrets[i].stunned_left = td[4]


func tick(players: Array[Player]) -> void:
	for t: Turret in turrets:
		if t.stunned_left > 0:
			t.stunned_left -= 1
			continue
		var target: Player = world.get_player(t.target_id)
		if target == null or not target.alive:
			target = _pick_target(players)
			t.target_id = target.player_id if target != null else -1
		if target == null:
			continue
		var to_target: Vector2 = target.global_position - t.pos
		if to_target.length() > 1.0:
			t.aim = to_target.normalized()
		t.cooldown_left -= 1
		if t.cooldown_left > 0:
			continue
		t.cooldown_left = _interval(t)
		_fire(t, target)
		t.target_id = -1  # re-pick next time (spreads shots over players)


## A shot owned by a player touched turret `index`.
func on_hit(index: int, by_player: int) -> void:
	var t: Turret = turrets[index]
	t.hits += 1
	t.stunned_left = stun_ticks
	t.cooldown_left = maxi(t.cooldown_left, warn_ticks + 10)
	world.turret_hit.emit(index, t.pos, by_player)


## Index of the turret segment a->b (radius r) touches, or -1.
func hit_index(a: Vector2, b: Vector2, r: float) -> int:
	for i: int in turrets.size():
		if Collide.segment_circle(a, b, turrets[i].pos, radius + r):
			return i
	return -1


func _interval(t: Turret) -> int:
	return lobber_interval_ticks if t.kind == Kind.LOBBER else shooter_interval_ticks


func _pick_target(players: Array[Player]) -> Player:
	var alive: Array[Player] = []
	for p: Player in players:
		if p.alive:
			alive.append(p)
	if alive.is_empty():
		return null
	return alive[world.rng.randi_range(0, alive.size() - 1)]


func _fire(t: Turret, target: Player) -> void:
	var muzzle: Vector2 = t.pos + t.aim * (radius + 2.0)
	if t.kind == Kind.LOBBER:
		# Ballistic lob that lands on the target after `flight` seconds.
		var to_target: Vector2 = target.global_position - muzzle
		var flight: float = clampf(to_target.length() / 220.0, 0.6, 1.3)
		var g: float = world.projectiles.grenade_gravity
		var vel := Vector2(to_target.x / flight, (to_target.y - 0.5 * g * flight * flight) / flight)
		var grenade: Projectile = world.projectiles.spawn_grenade(Throwables.FRAG, -1, muzzle, vel)
		grenade.source_pos = t.pos
	else:
		var shot: Projectile = world.projectiles.spawn(-1, muzzle, t.aim * shot_speed, shot_damage)
		shot.radius = shot_radius
		shot.source_pos = t.pos
	world.turret_fired.emit(muzzle, t.aim)


# ---------------------------------------------------------------- visuals only

func _ready() -> void:
	material = FxResources.unshaded_material()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	for t: Turret in turrets:
		var warn: float = 0.0
		if t.stunned_left <= 0 and t.cooldown_left < warn_ticks:
			warn = 1.0 - float(t.cooldown_left) / float(warn_ticks)
		var body := Color(0.35, 0.33, 0.42)
		if t.stunned_left > 0 and t.stunned_left % 8 < 4:
			body = Color(1, 1, 1)
		var lobber: bool = t.kind == Kind.LOBBER
		draw_circle(t.pos, radius + 1.0, Color(0.08, 0.07, 0.1))
		draw_circle(t.pos, radius, body)
		var tip: Vector2 = t.pos + t.aim * (radius + (3.0 if lobber else 6.0))
		draw_line(t.pos, tip, Color(0.12, 0.11, 0.16), 5.0 if lobber else 4.0)
		draw_line(t.pos, tip, Color(0.55, 0.52, 0.62), 3.0 if lobber else 2.0)
		var eye := Color(1.0, 0.3, 0.2).lerp(Color(1, 1, 0.8), warn)
		draw_circle(t.pos, 2.0 + 2.0 * warn, Color(eye, 0.6 + 0.4 * warn))
		if warn > 0.0:
			draw_arc(t.pos, radius + 3.0, -PI * 0.5, -PI * 0.5 + TAU * warn, 16, Color(1, 0.5, 0.3, 0.8), 1.0)
