class_name PickupManager
extends Node2D
## Weapon pickups. Each spawn point holds at most one item: a gun (walk over it with no gun
## to take it, full clips) or a grenade (taken while carrying fewer than
## Player.MAX_THROWABLES). The point respawns a random item later. Item ids: 0..Weapons.COUNT-1
## are guns, Weapons.COUNT + n is throwable n (`is_throwable`, `throwable_of`).
## Also handles LOOSE weapons: guns knocked out of a player's hand (disarmed by an
## explosion). They fly, land, keep their ammo, and can be picked up by anyone after a
## short delay. Simulation state: point_* and loose (advanced by tick(), seeded RNG).

## Ticks until an emptied point spawns a new weapon.
@export var respawn_ticks: int = 420
## Ticks before the first weapons appear at the start.
@export var first_spawn_ticks: int = 90
## Distance from the player's center at which a pickup is collected.
@export var pickup_radius: float = 22.0
## Chance that a point spawns a grenade instead of a gun (when both are allowed).
@export_range(0.0, 1.0) var throwable_chance: float = 0.35
## Items that may spawn (item ids, see above). Empty = nothing spawns. Set from match setup.
var allowed_items: Array[int] = []


func _init() -> void:
	for item: int in Weapons.COUNT + Throwables.COUNT:
		allowed_items.append(item)

## Loose weapons: ticks before they can be picked up, and before they vanish.
@export var loose_pickup_delay_ticks: int = 40
@export var loose_lifetime_ticks: int = 900
@export var loose_gravity: float = 700.0

class Loose:
	var pos: Vector2
	var vel: Vector2
	var weapon_id: int = -1
	var ammo: int = 0
	var clips: int = 0
	var age: int = 0
	var resting: bool = false

var world: GameWorld
var loose: Array[Loose] = []
var points: Array[Vector2] = []
## Weapon id waiting at each point (-1 = empty).
var point_weapon: Array[int] = []
var point_timer: Array[int] = []


func set_points(spawn_points: Array[Vector2]) -> void:
	points = spawn_points
	point_weapon.clear()
	point_timer.clear()
	for i: int in points.size():
		point_weapon.append(-1)
		# Stagger the first spawns a little.
		point_timer.append(first_spawn_ticks + i * 20)


func tick(players: Array[Player]) -> void:
	_tick_loose(players)
	for i: int in points.size():
		if point_weapon[i] < 0:
			point_timer[i] -= 1
			if point_timer[i] <= 0:
				point_weapon[i] = _random_item()
				if point_weapon[i] < 0:
					point_timer[i] = respawn_ticks
			continue
		for p: Player in players:
			if not p.alive or p.global_position.distance_to(points[i]) > pickup_radius:
				continue
			var weapon_id: int = point_weapon[i]
			var taken: bool = false
			if is_throwable(weapon_id):
				taken = p.give_throwable(throwable_of(weapon_id))  # grenades: automatic
			elif not p.has_gun():
				taken = p.give_weapon(weapon_id)  # empty hands: automatic
			elif p.interact_pressed:
				taken = _swap(p, weapon_id, -1, -1, points[i])  # holding a gun: INTERACT swaps
			if taken:
				point_weapon[i] = -1
				point_timer[i] = respawn_ticks
				world.weapon_picked_up.emit(p.player_id, points[i], weapon_id)
				break


## `p` swaps the gun in their hand for `weapon_id` (ammo/clips -1 = full): the old gun
## drops at `at` as a loose pickup that keeps its ammo, free for anyone (after the usual
## pickup delay). Uses up this tick's interact press. Always succeeds.
func _swap(p: Player, weapon_id: int, ammo: int, clips: int, at: Vector2) -> bool:
	var old := Loose.new()
	old.weapon_id = p.weapon_ids[p.weapon_index]
	old.ammo = p.weapon_ammo[p.weapon_index]
	old.clips = p.weapon_clips[p.weapon_index]
	old.pos = at + Vector2(0, -4)
	old.vel = Vector2(-p.facing * 60.0, -140.0)  # pops out of the hand, backwards
	p.remove_current_weapon()
	p.give_weapon(weapon_id, ammo, clips)
	p.equip_gun_now()
	p.interact_pressed = false
	loose.append(old)
	world.weapon_picked_up.emit(p.player_id, at, weapon_id)
	return true


## A random allowed item (seeded RNG): grenade vs gun by throwable_chance when both are
## allowed, then uniform within the group. -1 when nothing is allowed.
func _random_item() -> int:
	var guns: Array[int] = []
	var grenades: Array[int] = []
	for item: int in allowed_items:
		if is_throwable(item):
			grenades.append(item)
		else:
			guns.append(item)
	if guns.is_empty() and grenades.is_empty():
		return -1
	var pool: Array[int] = guns
	if guns.is_empty() or (not grenades.is_empty() and world.rng.randf() < throwable_chance):
		pool = grenades
	return pool[world.rng.randi_range(0, pool.size() - 1)]


## Display name of a pickup item.
static func item_name(item_id: int) -> String:
	if is_throwable(item_id):
		return Throwables.name_of(throwable_of(item_id))
	var def: WeaponDef = Weapons.get_def(item_id)
	return def.display_name if def != null else "?"


static func is_throwable(item_id: int) -> bool:
	return item_id >= Weapons.COUNT


static func throwable_of(item_id: int) -> int:
	return item_id - Weapons.COUNT


## Color of a pickup item (gun or grenade), for effects.
static func item_color(item_id: int) -> Color:
	if is_throwable(item_id):
		return Throwables.color_of(throwable_of(item_id))
	var def: WeaponDef = Weapons.get_def(item_id)
	return def.color if def != null else Color.WHITE


## Knocks the gun out of `p`'s hand: it flies off along `dir` (and up) as a loose pickup
## that keeps its ammo. Does nothing if the gun isn't in hand (unarmed or holstered).
func disarm(p: Player, dir: Vector2) -> void:
	if not p.gun_out():
		return
	var l := Loose.new()
	l.weapon_id = p.weapon_ids[p.weapon_index]
	l.ammo = p.weapon_ammo[p.weapon_index]
	l.clips = p.weapon_clips[p.weapon_index]
	l.pos = p.global_position
	l.vel = Vector2(dir.x * 140.0, -180.0)
	p.remove_current_weapon()
	loose.append(l)
	world.player_disarmed.emit(p.player_id, l.pos)


func _tick_loose(players: Array[Player]) -> void:
	for i: int in range(loose.size() - 1, -1, -1):
		var l: Loose = loose[i]
		l.age += 1
		if l.age > loose_lifetime_ticks:
			loose.remove_at(i)
			continue
		if not l.resting:
			l.vel.y += loose_gravity * Tick.DT
			var to: Vector2 = l.pos + l.vel * Tick.DT
			var hit: Dictionary = world.projectiles.raycast_world(l.pos, to)
			if hit.is_empty():
				l.pos = to
			else:
				var normal: Vector2 = hit["normal"]
				var at: Vector2 = hit["position"]
				l.pos = at + normal * 3.0
				if normal.y < -0.5:
					l.resting = true  # landed on a floor
				else:
					l.vel = l.vel.bounce(normal) * 0.4
		if l.age < loose_pickup_delay_ticks:
			continue
		for p: Player in players:
			if not p.alive or p.global_position.distance_to(l.pos) > pickup_radius:
				continue
			if not p.has_gun():
				if p.give_weapon(l.weapon_id, l.ammo, l.clips):
					world.weapon_picked_up.emit(p.player_id, l.pos, l.weapon_id)
					loose.remove_at(i)
					break
			elif p.interact_pressed:
				loose.remove_at(i)
				_swap(p, l.weapon_id, l.ammo, l.clips, l.pos)
				break


## Rollback snapshot.
func save_state() -> Array:
	var loose_data: Array = []
	for l: Loose in loose:
		loose_data.append([l.pos, l.vel, l.weapon_id, l.ammo, l.clips, l.age, l.resting])
	return [point_weapon.duplicate(), point_timer.duplicate(), loose_data]


func load_state(data: Array) -> void:
	point_weapon.assign(data[0])
	point_timer.assign(data[1])
	loose.clear()
	for ld: Array in data[2]:
		var l := Loose.new()
		l.pos = ld[0]
		l.vel = ld[1]
		l.weapon_id = ld[2]
		l.ammo = ld[3]
		l.clips = ld[4]
		l.age = ld[5]
		l.resting = ld[6]
		loose.append(l)


## Position of the closest waiting pickup, or Vector2.INF if there is none. Guns always
## count; grenades only with `want_throwables`.
func nearest_available(from: Vector2, want_throwables: bool = false) -> Vector2:
	var best := Vector2.INF
	var best_d: float = INF
	for i: int in points.size():
		if point_weapon[i] >= 0 and (want_throwables or not is_throwable(point_weapon[i])):
			var d: float = from.distance_to(points[i])
			if d < best_d:
				best_d = d
				best = points[i]
	for l: Loose in loose:
		var d: float = from.distance_to(l.pos)
		if l.age >= loose_pickup_delay_ticks and d < best_d:
			best_d = d
			best = l.pos
	return best


# ---------------------------------------------------------------- visuals only

## "SWAP" above a gun on the ground when someone holding a gun is close enough to swap.
func _draw_swap_hint(at: Vector2) -> void:
	for p: Player in world.players:
		if p.alive and p.has_gun() and p.global_position.distance_to(at) <= pickup_radius:
			var label: String = "SWAP"
			var w: float = float(PixelText.text_width(label))
			PixelText.draw_on(self, (at + Vector2(-w * 0.5, -20)).round(), label, Color(1, 1, 1, 0.85))
			return

func _ready() -> void:
	material = FxResources.unshaded_material()


## Visual only: per point, the item last seen there and when it appeared (seconds), for
## the spawn bounce.
var _seen_item: Array[int] = []
var _appear_time: Array[float] = []


func _process(_delta: float) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	while _seen_item.size() < points.size():
		_seen_item.append(-1)
		_appear_time.append(-10.0)
	for i: int in points.size():
		if point_weapon[i] != _seen_item[i]:
			_seen_item[i] = point_weapon[i]
			if point_weapon[i] >= 0:
				_appear_time[i] = now
	queue_redraw()


## Spawn bounce: drops in squashed-and-stretched like jelly, then settles (visual only).
func _spawn_scale(i: int, now: float) -> Vector2:
	var t: float = (now - _appear_time[i]) / 0.5
	if t >= 1.0 or t < 0.0:
		return Vector2.ONE
	var wobble: float = sin(t * PI * 4.0) * (1.0 - t) * 0.45
	return Vector2(1.0 - wobble, 1.0 + wobble) * minf(t * 4.0, 1.0)


func _draw() -> void:
	var time: float = Time.get_ticks_msec() / 1000.0
	for i: int in points.size():
		if point_weapon[i] < 0:
			continue
		var item_col: Color = item_color(point_weapon[i])
		var pos: Vector2 = points[i] + Vector2(0, roundf(sin(time * 3.0 + i) * 2.0))
		var pop: Vector2 = _spawn_scale(i, time) if i < _appear_time.size() else Vector2.ONE
		draw_circle(pos, 11.0 * pop.x, Color(item_col, 0.12))
		draw_arc(pos, 11.0 * pop.x, 0.0, TAU, 20, Color(item_col, 0.45), 1.0)
		if is_throwable(point_weapon[i]):
			draw_set_transform(pos, 0.0, pop)
			Throwables.draw(self, throwable_of(point_weapon[i]), Vector2.ZERO)
			draw_set_transform(Vector2.ZERO)
			continue
		var half: float = Weapons.visual_length(point_weapon[i]) * 0.5 * pop.x
		Weapons.draw_gun(self, point_weapon[i], pos - Vector2(half, 0), Vector2.RIGHT, 1.0, pop)
		_draw_swap_hint(points[i])
	for l: Loose in loose:
		# Blink during the last 2 seconds before vanishing.
		var left: int = loose_lifetime_ticks - l.age
		if left < 120 and left % 12 < 6:
			continue
		var spin: Vector2 = Vector2.RIGHT if l.resting else Vector2.RIGHT.rotated(l.age * 0.5)
		Weapons.draw_gun(self, l.weapon_id, l.pos - spin * Weapons.visual_length(l.weapon_id) * 0.5, spin)
		if l.age >= loose_pickup_delay_ticks:
			_draw_swap_hint(l.pos)
