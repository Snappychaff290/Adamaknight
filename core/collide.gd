class_name Collide
extends RefCounted
## Swept overlap helpers used by the projectile system (no physics engine involved,
## so results are deterministic and tunneling-free at any speed).


## True if segment a->b passes within `radius` of `center`.
static func segment_circle(a: Vector2, b: Vector2, center: Vector2, radius: float) -> bool:
	var closest: Vector2 = Geometry2D.get_closest_point_to_segment(center, a, b)
	return closest.distance_squared_to(center) <= radius * radius


## True if segment a->b intersects `rect`.
static func segment_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	return segment_rect_t(a, b, rect) >= 0.0


## Entry fraction t in [0, 1] where segment a->b first touches `rect`, or -1.0 if it
## misses (Liang-Barsky slab test). t = 0 when `a` starts inside the rect.
static func segment_rect_t(a: Vector2, b: Vector2, rect: Rect2) -> float:
	var d: Vector2 = b - a
	var t0: float = 0.0
	var t1: float = 1.0
	for axis: int in 2:
		var start: float = a[axis]
		var delta: float = d[axis]
		var lo: float = rect.position[axis]
		var hi: float = rect.end[axis]
		if absf(delta) < 0.000001:
			if start < lo or start > hi:
				return -1.0
		else:
			var ta: float = (lo - start) / delta
			var tb: float = (hi - start) / delta
			if ta > tb:
				var tmp: float = ta
				ta = tb
				tb = tmp
			t0 = maxf(t0, ta)
			t1 = minf(t1, tb)
			if t0 > t1:
				return -1.0
	return t0
