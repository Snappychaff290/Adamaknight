class_name Sparks
extends RefCounted
## One-shot GPUParticles2D bursts of 1-2 px sparks.
##
## Particle materials are CACHED and shared (keyed by spread/speed): building a new
## ParticleProcessMaterial for every burst can make the GPU compile shaders mid-fight,
## which shows up as hitches. Direction comes from the node's rotation and color from its
## modulate, so a handful of shared materials cover every burst.

static var _materials: Dictionary = {}


static func burst(parent: Node, pos: Vector2, dir: Vector2, color: Color, amount: int,
		spread_degrees: float, speed: float, lifetime: float = 0.35) -> void:
	var d: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.UP
	var p := GPUParticles2D.new()
	p.process_material = _material(spread_degrees, speed)
	p.texture = FxResources.pixel_texture()
	p.material = FxResources.unshaded_material()
	p.modulate = color
	p.amount = maxi(amount, 1)
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.position = pos
	p.rotation = d.angle()  # materials emit along +X
	p.add_to_group(&"fx_particles")
	parent.add_child(p)
	p.emitting = true
	# Freed when done (not on a real-time timer, since slow motion stretches its life).
	p.finished.connect(p.queue_free)


static func _material(spread_degrees: float, speed: float) -> ParticleProcessMaterial:
	# Quantize so near-identical bursts share one material.
	var key := Vector2i(roundi(spread_degrees / 10.0), roundi(speed / 20.0))
	if _materials.has(key):
		return _materials[key]
	var mat := ParticleProcessMaterial.new()
	mat.particle_flag_disable_z = true
	mat.direction = Vector3(1.0, 0.0, 0.0)
	mat.spread = key.x * 10.0
	var quantized_speed: float = key.y * 20.0
	mat.initial_velocity_min = quantized_speed * 0.4
	mat.initial_velocity_max = quantized_speed
	mat.gravity = Vector3(0.0, 400.0, 0.0)
	mat.damping_min = 40.0
	mat.damping_max = 120.0
	mat.scale_min = 1.0
	mat.scale_max = 2.0
	mat.color = Color.WHITE
	_materials[key] = mat
	return mat
