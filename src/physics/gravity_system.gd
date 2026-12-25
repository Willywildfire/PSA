class_name GravitySystem
extends RefCounted
## Central Newtonian gravity engine using SI units (m, s, m/s^2).
## Implements: g(r) = g0 * (R / r)^2 pointing strictly toward each body's center.

const MIN_SAFE_DISTANCE_M: float = 1.0


static func compute_gravity_magnitude(distance_m: float, body: CelestialBodyData) -> float:
	var safe_r: float = maxf(distance_m, MIN_SAFE_DISTANCE_M)
	var ratio: float = body.radius_m / safe_r
	return body.surface_gravity * ratio * ratio


static func compute_acceleration_for_body(pos_m: Vec2D, body: CelestialBodyData) -> Vec2D:
	var to_center: Vec2D = body.position_m.sub(pos_m)
	var dist_sq: float = to_center.length_squared()
	if dist_sq <= MIN_SAFE_DISTANCE_M * MIN_SAFE_DISTANCE_M:
		return Vec2D.zero()

	var dist: float = sqrt(dist_sq)
	var g_mag: float = compute_gravity_magnitude(dist, body)
	var inv_dist: float = 1.0 / dist
	return Vec2D.new(to_center.x * inv_dist * g_mag, to_center.y * inv_dist * g_mag)


static func compute_total_acceleration(pos_m: Vec2D, bodies: Array[CelestialBodyData]) -> Vec2D:
	var total_x: float = 0.0
	var total_y: float = 0.0
	for body: CelestialBodyData in bodies:
		var accel: Vec2D = compute_acceleration_for_body(pos_m, body)
		total_x += accel.x
		total_y += accel.y
	return Vec2D.new(total_x, total_y)


static func get_dominant_body(pos_m: Vec2D, bodies: Array[CelestialBodyData]) -> CelestialBodyData:
	var best_body: CelestialBodyData = null
	var best_g: float = -1.0
	for body: CelestialBodyData in bodies:
		var dist: float = pos_m.distance_to(body.position_m)
		var g_val: float = compute_gravity_magnitude(dist, body)
		if g_val > best_g:
			best_g = g_val
			best_body = body
	return best_body


static func compute_circular_orbital_speed(altitude_m: float, body: CelestialBodyData) -> float:
	var r: float = maxf(body.radius_m + altitude_m, MIN_SAFE_DISTANCE_M)
	return sqrt(body.mu / r)
