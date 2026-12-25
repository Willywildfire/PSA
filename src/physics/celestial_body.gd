class_name CelestialBodyData
extends RefCounted
## Data model and deterministic terrain profile for a 2D circular celestial body.

var body_id: StringName
var display_name: String
var position_m: Vec2D
var radius_m: float
var surface_gravity: float
var atmosphere_height_m: float
var mu: float  # Standard gravitational parameter: g0 * R^2 (m^3 / s^2)


func _init(
	p_id: StringName = SimConfig.PLANET_ID,
	p_name: String = SimConfig.PLANET_NAME,
	p_pos_m: Vec2D = null,
	p_radius_m: float = SimConfig.PLANET_RADIUS_M,
	p_surface_gravity: float = SimConfig.SURFACE_GRAVITY_MPS2,
	p_atmo_height_m: float = SimConfig.ATMOSPHERE_HEIGHT_M
) -> void:
	body_id = p_id
	display_name = p_name
	position_m = p_pos_m if p_pos_m != null else Vec2D.zero()
	radius_m = p_radius_m
	surface_gravity = p_surface_gravity
	atmosphere_height_m = p_atmo_height_m
	mu = surface_gravity * radius_m * radius_m


func get_angle_from_position(world_pos_m: Vec2D) -> float:
	var dx: float = world_pos_m.x - position_m.x
	var dy: float = world_pos_m.y - position_m.y
	return atan2(dx, -dy)


func get_radial_up_at_angle(theta: float) -> Vec2D:
	return Vec2D.new(sin(theta), -cos(theta))


func get_launchpad_position_m() -> Vec2D:
	return Vec2D.new(position_m.x, position_m.y - radius_m)


func get_raw_continent_signal(theta: float) -> float:
	var s1: float = cos(theta * 2.0 + 0.35) * 0.48
	var s2: float = cos(theta * 5.0 - 0.72) * 0.28
	var s3: float = sin(theta * 9.0 + 1.15) * 0.16
	var s4: float = cos(theta * 17.0 - 0.4) * 0.08
	return s1 + s2 + s3 + s4


func is_ocean_at_angle(theta: float) -> bool:
	var wrapped: float = wrapf(theta, -PI, PI)
	var arc_m: float = wrapped * radius_m

	if absf(arc_m) <= 240.0:
		return false

	# Scenic Arctic Ocean bay East of the spaceport (+240 m to +16 km),
	# with a snowy islet at +2,000 m (prepared for future Mission 02: El far del sud).
	if arc_m > 240.0 and arc_m < 16000.0:
		if absf(arc_m - 2000.0) < 110.0:
			return false
		return true

	if arc_m < -240.0 and arc_m > -18000.0:
		return false

	return get_raw_continent_signal(wrapped) < -0.06


func get_terrain_elevation_m(theta: float) -> float:
	var wrapped: float = wrapf(theta, -PI, PI)
	var arc_m: float = wrapped * radius_m

	if absf(arc_m) <= SimConfig.LAUNCHPAD_FLAT_ZONE_HALF_M:
		return 0.0

	if is_ocean_at_angle(wrapped):
		return 0.0

	var pad_blend: float = clampf((absf(arc_m) - SimConfig.LAUNCHPAD_FLAT_ZONE_HALF_M) / 260.0, 0.0, 1.0)
	pad_blend = pad_blend * pad_blend * (3.0 - 2.0 * pad_blend)

	if arc_m > 1880.0 and arc_m < 2120.0:
		var t_islet: float = clampf(1.0 - absf(arc_m - 2000.0) / 110.0, 0.0, 1.0)
		return 24.0 * t_islet * t_islet

	if arc_m < -SimConfig.LAUNCHPAD_FLAT_ZONE_HALF_M and arc_m > -18000.0:
		var ridge1: float = maxf(0.0, sin(arc_m * 0.0022 + 0.6)) * 220.0
		var ridge2: float = maxf(0.0, cos(arc_m * 0.00085 - 0.9)) * 480.0
		var ridge3: float = maxf(0.0, sin(arc_m * 0.0061 + 2.1)) * 65.0
		var envelope: float = clampf(1.0 - absf(arc_m + 5500.0) / 13500.0, 0.12, 1.0)
		return (14.0 + (ridge1 + ridge2 + ridge3) * envelope) * pad_blend

	var macro: float = maxf(0.0, get_raw_continent_signal(wrapped) + 0.06)
	var peaks: float = (0.5 + 0.5 * sin(wrapped * 43.0 + 0.7)) * (0.5 + 0.5 * cos(wrapped * 117.0 - 0.3))
	return (45.0 + macro * 920.0 + macro * peaks * 680.0) * pad_blend


func get_surface_radius_at_angle(theta: float) -> float:
	return radius_m + maxf(get_terrain_elevation_m(theta), 0.0)


func get_surface_point_m(theta: float) -> Vec2D:
	var r: float = get_surface_radius_at_angle(theta)
	return position_m.add(Vec2D.from_polar_north(r, theta))


func get_surface_normal_at_angle(theta: float) -> Vec2D:
	var wrapped: float = wrapf(theta, -PI, PI)
	if absf(wrapped * radius_m) <= SimConfig.LAUNCHPAD_FLAT_ZONE_HALF_M or is_ocean_at_angle(wrapped):
		return get_radial_up_at_angle(theta)

	var d_theta: float = 2.0 / radius_m
	var p_left: Vec2D = get_surface_point_m(theta - d_theta)
	var p_right: Vec2D = get_surface_point_m(theta + d_theta)
	var tangent: Vec2D = p_right.sub(p_left)
	var normal: Vec2D = Vec2D.new(tangent.y, -tangent.x).normalized()
	if normal.dot(get_radial_up_at_angle(theta)) < 0.0:
		normal = normal.negated()
	return normal
