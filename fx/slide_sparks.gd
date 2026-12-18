class_name SlideSparks
extends Node2D
## Sparks thrown off the shield while a player slides on it FASTER than they can sprint
## (max run speed incl. the full run build-up), with a flickering light at the contact
## point. Slower slides only kick up a little dust: sparks need extra speed (recoil,
## roll boosts, wall bounces, slopes later...). Visual only for now.
##
## Built to grow: `surface_sparks()` decides per contact point whether the surface throws
## sparks. Today every solid does; later it can look up the level material under the
## point (e.g. stone/metal spark, wood/dirt don't). If sparks ever need to ignite
## flammable materials, that has to move into the SIMULATION (deterministic, rollback-
## saved, seeded RNG), with this node only drawing what the sim spawns.

@export var color: Color = Color(1.0, 0.78, 0.35)
## Seconds between spark bursts at normal run speed (faster slides spark more often).
@export var interval: float = 0.045
@export var light_energy: float = 0.9
@export var light_scale: float = 0.8
@export var dust_color: Color = Color(0.62, 0.58, 0.54)
## Seconds between dust puffs on a slide too slow to spark.
@export var dust_interval: float = 0.12

var world: GameWorld
## player_id -> seconds until the next burst.
var _timers: Dictionary = {}
## player_id -> PointLight2D at the contact point.
var _lights: Dictionary = {}


## Materials that throw sparks when slid on (the rest only kick up dust).
const SPARK_MATERIALS: PackedStringArray = ["stone", "metal"]


## Is there ground under `pos`, and does its material throw sparks?
func surface_sparks(pos: Vector2) -> bool:
	return SPARK_MATERIALS.has(surface_material(pos))


## Material of the ground under `pos` ("" = none), from the level's LevelGeometry.
func surface_material(pos: Vector2) -> String:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters2D.create(pos + Vector2(0, -2), pos + Vector2(0, 4), Layers.WORLD))
	if hit.is_empty():
		return ""
	var level: Node = get_tree().get_first_node_in_group(&"level_geometry")
	if level == null:
		return "stone"
	return str(level.call("material_at", (hit["position"] as Vector2) + Vector2(0, 1)))


func _process(delta: float) -> void:
	if world == null:
		return
	var dt: float = delta * world.time_scale  # slow motion slows the sparks too
	for p: Player in world.players:
		var light: PointLight2D = _light_for(p.player_id)
		var dir: float = p.slide_direction()
		var contact: Vector2 = p.feet_position() + Vector2(-dir * 6.0, -1.0)
		var sliding_now: bool = p.is_sledding() and surface_material(contact) != ""
		var sparky: bool = surface_sparks(contact)
		# Sparks only above full sprint speed; the ratio is how far past it (1 = just over).
		var sprint: float = p.tuning.max_run_speed * (1.0 + p.tuning.run_speed_bonus)
		var speed: float = absf(p.velocity.x)
		var on: bool = sliding_now and sparky and speed > sprint
		var speed_ratio: float = clampf(speed / maxf(sprint, 1.0), 1.0, 2.0)
		if sliding_now and not on:
			# Too slow to spark: a little dust now and then.
			var dust_left: float = float(_timers.get(p.player_id, 0.0)) - dt
			if dust_left <= 0.0:
				dust_left = dust_interval
				Sparks.burst(self, contact, Vector2(-dir, -0.8), dust_color, 2, 40.0, 40.0, 0.3)
			_timers[p.player_id] = dust_left
		if on:
			var left: float = float(_timers.get(p.player_id, 0.0)) - dt
			if left <= 0.0:
				left = interval / speed_ratio
				var amount: int = 2 + roundi(2.0 * speed_ratio)
				# Fly off behind the slide and up a little; hotter (whiter) when faster.
				var hot: Color = color.lerp(Color(1, 1, 0.85), clampf(speed_ratio - 1.0, 0.0, 0.6))
				Sparks.burst(self, contact, Vector2(-dir, -0.55), hot, amount, 22.0, 90.0 + 70.0 * speed_ratio, 0.28)
			_timers[p.player_id] = left
			light.position = contact + Vector2(-dir * 4.0, -3.0)
			# Flicker (visual-only randomness).
			light.energy = lerpf(light.energy, light_energy * speed_ratio * randf_range(0.6, 1.2), 0.5)
		else:
			light.energy = maxf(light.energy - delta * 6.0, 0.0)
		light.visible = light.energy > 0.02


func _light_for(id: int) -> PointLight2D:
	if _lights.has(id):
		return _lights[id]
	var l := PointLight2D.new()
	l.texture = FxResources.light_texture()
	l.color = color
	l.texture_scale = light_scale
	l.energy = 0.0
	l.visible = false
	add_child(l)
	_lights[id] = l
	return l
