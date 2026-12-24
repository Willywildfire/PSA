class_name TestProbe
extends Node2D
## Temporary v0.01 free-fall test probe (no engines, no fuel).

const PROBE_TEX: Texture2D = preload("res://assets/svg/test_probe.svg")
const BEACON_TEX: Texture2D = preload("res://assets/svg/beacon_icon.svg")

var sim_body: SimBody = null
var planet: CelestialBodyData = null
var origin: FloatingOrigin = null

var current_spawn_altitude_m: float = SimConfig.DEFAULT_SPAWN_ALTITUDE_M
var _anim_time: float = 0.0
var _dust_puffs: Array[Dictionary] = []


func setup(p_world: PhysicsWorld, p_planet: CelestialBodyData, p_origin: FloatingOrigin) -> void:
	planet = p_planet
	origin = p_origin

	sim_body = SimBody.new(&"test_probe")
	sim_body.mass_kg = SimConfig.PROBE_MASS_KG
	sim_body.bottom_offset_m = SimConfig.PROBE_BOTTOM_OFFSET_M
	sim_body.restitution = SimConfig.PROBE_RESTITUTION

	p_world.register_body(sim_body)
	if not p_world.body_impacted.is_connected(_on_body_impacted):
		p_world.body_impacted.connect(_on_body_impacted)

	spawn_at_altitude(SimConfig.DEFAULT_SPAWN_ALTITUDE_M, p_world)


func spawn_at_altitude(altitude_m: float, p_world: PhysicsWorld) -> void:
	current_spawn_altitude_m = maxf(altitude_m, 0.0)
	_dust_puffs.clear()

	var surf_r: float = planet.get_surface_radius_at_angle(0.0)
	var spawn_r: float = surf_r + sim_body.bottom_offset_m + current_spawn_altitude_m
	var spawn_pos: Vec2D = planet.position_m.add(Vec2D.from_polar_north(spawn_r, 0.0))

	sim_body.reset_kinematics(spawn_pos, Vec2D.zero())
	p_world.refresh_body_gravity(sim_body)
	queue_redraw()


func get_altitude_m() -> float:
	if sim_body == null or planet == null:
		return 0.0
	var theta: float = planet.get_angle_from_position(sim_body.position_m)
	var surf_r: float = planet.get_surface_radius_at_angle(theta)
	var r_center: float = sim_body.position_m.distance_to(planet.position_m)
	return maxf(r_center - surf_r - sim_body.bottom_offset_m, 0.0)


func get_distance_to_center_m() -> float:
	if sim_body == null or planet == null:
		return 0.0
	return sim_body.position_m.distance_to(planet.position_m)


func get_speed_mps() -> float:
	if sim_body == null:
		return 0.0
	return sim_body.velocity_mps.length()


func get_gravity_mps2() -> float:
	if sim_body == null:
		return 0.0
	return sim_body.gravity_accel_mps2.length()


func update_visuals(delta: float) -> void:
	_anim_time += delta
	_update_dust_puffs(delta)
	queue_redraw()


func _on_body_impacted(body: SimBody, impact_speed_mps: float, contact_pos_m: Vec2D) -> void:
	if body != sim_body or impact_speed_mps < 1.0:
		return

	var count: int = clampi(int(6 + impact_speed_mps * 0.12), 6, 16)
	for i: int in range(count):
		var dir_sign: float = -1.0 if (i % 2 == 0) else 1.0
		var spread: float = (float(i) / float(count)) * 0.9 + 0.25
		var speed_scale: float = clampf(impact_speed_mps * 0.08, 1.5, 11.0)
		_dust_puffs.append({
			"pos_m": contact_pos_m.duplicate_vec(),
			"vel_m": Vec2D.new(dir_sign * speed_scale * spread, -speed_scale * (0.25 + 0.35 * spread)),
			"radius_m": 0.45 + spread * 0.65,
			"life": 0.0,
			"max_life": 0.75 + spread * 0.45,
		})


func _update_dust_puffs(delta: float) -> void:
	var i: int = _dust_puffs.size() - 1
	while i >= 0:
		var puff: Dictionary = _dust_puffs[i]
		puff["life"] = float(puff["life"]) + delta
		if float(puff["life"]) >= float(puff["max_life"]):
			_dust_puffs.remove_at(i)
		else:
			var pos_m: Vec2D = puff["pos_m"]
			var vel_m: Vec2D = puff["vel_m"]
			puff["pos_m"] = pos_m.add(vel_m.mul(delta))
			puff["vel_m"] = vel_m.mul(maxf(0.0, 1.0 - 2.6 * delta))
			puff["radius_m"] = float(puff["radius_m"]) + delta * 1.4
		i -= 1


func _draw() -> void:
	if sim_body == null or planet == null or origin == null:
		return

	var screen_pos: Vector2 = origin.world_to_screen(sim_body.position_m)
	var ppm: float = origin.pixels_per_meter

	for puff: Dictionary in _dust_puffs:
		var p_px: Vector2 = origin.world_to_screen(puff["pos_m"])
		var r_px: float = maxf(float(puff["radius_m"]) * ppm, 1.5)
		var life_norm: float = clampf(float(puff["life"]) / float(puff["max_life"]), 0.0, 1.0)
		var alpha: float = (1.0 - life_norm) * 0.65
		draw_circle(p_px, r_px, Color(0.851, 0.957, 1.0, alpha))

	var alt_m: float = get_altitude_m()
	if alt_m < 45.0 and ppm >= 1.5:
		var theta: float = planet.get_angle_from_position(sim_body.position_m)
		var surf_pt: Vec2D = planet.get_surface_point_m(theta)
		var shadow_px: Vector2 = origin.world_to_screen(surf_pt)
		var prox: float = clampf(1.0 - alt_m / 45.0, 0.0, 1.0)
		var sh_rx: float = (1.1 + 1.5 * (1.0 - prox)) * ppm
		var sh_ry: float = maxf(0.24 * ppm, 1.5)
		draw_set_transform(shadow_px, theta, Vector2(1.0, sh_ry / maxf(sh_rx, 0.01)))
		draw_circle(Vector2.ZERO, sh_rx, Color(0.043, 0.098, 0.188, 0.42 * prox * prox))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var probe_px_size: float = SimConfig.PROBE_VISUAL_HEIGHT_M * ppm
	if PROBE_TEX != null and probe_px_size >= 6.0 and origin.is_screen_point_near_viewport(screen_pos, probe_px_size + 40.0):
		draw_set_transform(screen_pos, sim_body.rotation_rad, Vector2.ONE)
		var half: float = probe_px_size * 0.5
		draw_texture_rect(PROBE_TEX, Rect2(-half, -half, probe_px_size, probe_px_size), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if probe_px_size < 22.0 and origin.is_screen_point_near_viewport(screen_pos, 48.0):
		var reticle_alpha: float = clampf(1.0 - (probe_px_size - 6.0) / 16.0, 0.25, 1.0)
		var pulse_scale: float = 1.0 + 0.08 * sin(_anim_time * 3.8)
		var r_size: float = 34.0 * pulse_scale

		if BEACON_TEX != null:
			draw_set_transform(screen_pos, _anim_time * 0.45, Vector2.ONE)
			draw_texture_rect(
				BEACON_TEX,
				Rect2(-r_size * 0.5, -r_size * 0.5, r_size, r_size),
				false,
				Color(1.0, 1.0, 1.0, reticle_alpha)
			)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_arc(screen_pos, 14.0, 0.0, TAU, 24, Color(0.329, 0.875, 0.788, reticle_alpha), 2.0, true)
			draw_circle(screen_pos, 3.5, Color(1.0, 0.569, 0.239, reticle_alpha))
