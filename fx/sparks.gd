class_name Sparks
extends RefCounted
## One-shot GPUParticles2D bursts of 1-2 px sparks.


static func burst(parent: Node, pos: Vector2, dir: Vector2, color: Color, amount: int,
		spread_degrees: float, speed: float, lifetime: float = 0.35) -> void:
	var mat := ParticleProcessMaterial.new()
	mat.particle_flag_disable_z = true
	var d: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.UP
	mat.direction = Vector3(d.x, d.y, 0.0)
	mat.spread = spread_degrees
	mat.initial_velocity_min = speed * 0.4
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0.0, 400.0, 0.0)
	mat.damping_min = 40.0
	mat.damping_max = 120.0
	mat.scale_min = 1.0
	mat.scale_max = 2.0
	mat.color = color

	var p := GPUParticles2D.new()
	p.process_material = mat
	p.texture = FxResources.pixel_texture()
	p.material = FxResources.unshaded_material()
	p.amount = maxi(amount, 1)
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.position = pos
	p.add_to_group(&"fx_particles")
	parent.add_child(p)
	p.emitting = true
	# Freed when done (not on a real-time timer, since slow motion stretches its life).
	p.finished.connect(p.queue_free)
