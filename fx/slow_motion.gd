class_name SlowMotion
extends Node
## Visual side of slow motion. The time scale itself (proximity slow-mo, catch window,
## killcam, safety valve) is computed by the SIMULATION in GameWorld._update_time_scale,
## so it's deterministic and identical online. This only mirrors it for visuals:
## GameWorld.slowmo_amount (drives the circles around slowing projectiles) and spark
## particle speed.

var world: GameWorld


func _process(_delta: float) -> void:
	if world == null:
		return
	var normal: float = world.normal_time_scale
	var current: float = world.time_scale
	world.slowmo_amount = clampf((normal - current) / maxf(normal - world.slow_min_scale, 0.001), 0.0, 1.0)
	for node: Node in get_tree().get_nodes_in_group(&"fx_particles"):
		(node as GPUParticles2D).speed_scale = current
