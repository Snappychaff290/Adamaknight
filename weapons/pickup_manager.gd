class_name PickupManager
extends Node2D
## Weapon pickups. Each spawn point holds at most one weapon; walking over it with a free
## inventory slot picks it up (full clips), and the point respawns a random weapon later.
## Simulation state: point_weapon / point_timer (advanced by tick(), seeded RNG).

## Ticks until an emptied point spawns a new weapon.
@export var respawn_ticks: int = 420
## Ticks before the first weapons appear at the start.
@export var first_spawn_ticks: int = 90
## Distance from the player's center at which a pickup is collected.
@export var pickup_radius: float = 13.0

var world: GameWorld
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
	for i: int in points.size():
		if point_weapon[i] < 0:
			point_timer[i] -= 1
			if point_timer[i] <= 0:
				point_weapon[i] = world.rng.randi_range(0, Weapons.COUNT - 1)
			continue
		for p: Player in players:
			if not p.alive or p.global_position.distance_to(points[i]) > pickup_radius:
				continue
			var weapon_id: int = point_weapon[i]
			if p.give_weapon(weapon_id):
				point_weapon[i] = -1
				point_timer[i] = respawn_ticks
				world.weapon_picked_up.emit(p.player_id, points[i], weapon_id)
				break


## Position of the closest waiting pickup, or Vector2.INF if there is none.
func nearest_available(from: Vector2) -> Vector2:
	var best := Vector2.INF
	var best_d: float = INF
	for i: int in points.size():
		if point_weapon[i] >= 0:
			var d: float = from.distance_to(points[i])
			if d < best_d:
				best_d = d
				best = points[i]
	return best


# ---------------------------------------------------------------- visuals only

func _ready() -> void:
	material = FxResources.unshaded_material()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var time: float = Time.get_ticks_msec() / 1000.0
	for i: int in points.size():
		if point_weapon[i] < 0:
			continue
		var def: WeaponDef = Weapons.get_def(point_weapon[i])
		var pos: Vector2 = points[i] + Vector2(0, roundf(sin(time * 3.0 + i) * 2.0))
		draw_circle(pos, 8.0, Color(def.color, 0.12))
		draw_arc(pos, 8.0, 0.0, TAU, 20, Color(def.color, 0.45), 1.0)
		Weapons.draw_gun(self, point_weapon[i], pos - Vector2(def.gun_length * 0.5, 0), Vector2.RIGHT)
