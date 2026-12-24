class_name RocketEffects
extends Node2D
## Optimized 2D procedural engine, aero & explosion visual effects in SI space (v0.03.1).
## Features:
##  - Single-source-of-truth AtmosphereSystem density ratio (H = 7,500 m, zero at >= 50 km)
##  - Multi-zone dynamic exhaust flames with low-pressure / vacuum plume expansion
##    and up to 4 animated Mach shock diamonds in dense atmosphere
##  - Volume-shaded billowing smoke puffs & launchpad snow spray particles
##  - Idle cryogenic tank/nozzle boil-off mist on the launchpad prior to ignition
##  - Transonic condensation cone around Mach 1
##  - Aerodynamic ascent/reentry plasma bow-shock glow & ionized sparks/streaks
##  - Dynamic crash explosion (initial flash, double shockwave, tumbling fragments,
##    smoke, sparks, and persistent scorch crater with cooling embers)

const VAPOR: Texture2D = preload("res://assets/svg/vapor_puff.svg")
const MAX_SMOKE_PARTICLES: int = 110
const MAX_SNOW_PARTICLES: int = 55
const MAX_SPARK_PARTICLES: int = 80
const MAX_DEBRIS_PIECES: int = 14
const MAX_CRATERS: int = 6

var planet: CelestialBodyData = null
var origin: FloatingOrigin = null

var _anim_time: float = 0.0
var _smoke_emit_accum: float = 0.0
var _snow_emit_accum: float = 0.0
var _damage_smoke_accum: float = 0.0
var _heat_spark_accum: float = 0.0

var _engine_active: bool = false
var _is_destroyed: bool = false
var _throttle: float = 0.0
var _flame_throttle: float = 0.0
var _altitude_m: float = 0.0
var _nozzle_world_m: Vec2D = Vec2D.zero()
var _body_center_world_m: Vec2D = Vec2D.zero()
var _rocket_rot_rad: float = 0.0
var _exhaust_dir: Vec2D = Vec2D.new(0.0, 1.0)
var _rocket_vel_mps: Vec2D = Vec2D.zero()
var _is_damaged: bool = false
var _mach_number: float = 0.0
var _heating_ratio: float = 0.0
var _aoa_rad: float = 0.0

var _smoke: Array[Dictionary] = []
var _snow: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _debris: Array[Dictionary] = []
var _explosions: Array[Dictionary] = []
var _craters: Array[Dictionary] = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _glow: EngineGlow = null


func setup(p_planet: CelestialBodyData, p_origin: FloatingOrigin) -> void:
	planet = p_planet
	origin = p_origin
	_rng.seed = 20260031
	if _glow == null:
		_glow = EngineGlow.new()
		add_child(_glow)
	clear_effects()


func clear_effects() -> void:
	if _glow != null:
		_glow.visible = false
	_smoke.clear()
	_snow.clear()
	_sparks.clear()
	_debris.clear()
	_explosions.clear()
	_craters.clear()
	_engine_active = false
	_is_destroyed = false
	_throttle = 0.0
	_flame_throttle = 0.0
	_blast_pos_m = null
	_blast_start = -100.0
	_is_damaged = false
	_mach_number = 0.0
	_heating_ratio = 0.0
	_aoa_rad = 0.0
	_smoke_emit_accum = 0.0
	_snow_emit_accum = 0.0
	_damage_smoke_accum = 0.0
	_heat_spark_accum = 0.0
	queue_redraw()


func get_atmosphere_density_ratio(alt_m: float) -> float:
	return AtmosphereSystem.get_density_ratio(alt_m, planet)


func update_engine_state(
	delta: float,
	throttle: float,
	altitude_m: float,
	nozzle_world_m: Vec2D,
	rocket_rot_rad: float,
	rocket_vel_mps: Vec2D,
	is_damaged: bool,
	is_destroyed: bool,
	sim_paused: bool,
	mach_number: float = 0.0,
	heating_ratio: float = 0.0,
	aoa_rad: float = 0.0,
	body_center_world_m: Vec2D = null
) -> void:
	if not sim_paused:
		_anim_time += delta
	_throttle = clampf(throttle, 0.0, 1.0)
	_is_destroyed = is_destroyed
	_engine_active = (_throttle > 0.005) and (not is_destroyed)
	if not sim_paused:
		_flame_throttle = move_toward(_flame_throttle, _throttle if _engine_active else 0.0, delta * (8.0 if _engine_active else 5.0))
	if is_destroyed:
		_flame_throttle = 0.0
	_altitude_m = maxf(altitude_m, 0.0)
	_nozzle_world_m.copy_from(nozzle_world_m)
	if body_center_world_m != null:
		_body_center_world_m.copy_from(body_center_world_m)
	else:
		var fwd: Vec2D = Vec2D.new(sin(rocket_rot_rad), -cos(rocket_rot_rad))
		_body_center_world_m = nozzle_world_m.add(fwd.mul(SimConfig.ROCKET_BOTTOM_OFFSET_M - 0.08))
	_rocket_rot_rad = rocket_rot_rad
	_exhaust_dir = Vec2D.new(-sin(rocket_rot_rad), cos(rocket_rot_rad))
	_rocket_vel_mps.copy_from(rocket_vel_mps)
	_is_damaged = is_damaged and (not is_destroyed)
	_mach_number = maxf(mach_number, 0.0)
	_heating_ratio = 0.0 if is_destroyed else clampf(heating_ratio, 0.0, 1.5)
	_aoa_rad = aoa_rad

	if not sim_paused:
		var atm: float = get_atmosphere_density_ratio(_altitude_m)
		if _engine_active and atm > 0.008:
			_emit_exhaust_smoke_and_snow(delta, atm)
		if _is_damaged and atm > 0.02:
			_emit_damage_smoke(delta)
		if _heating_ratio > 0.22 and atm > 0.002 and not is_destroyed:
			_emit_heating_sparks(delta)
		_update_particles(delta)

	if _glow != null:
		_glow.update_glow(planet, origin, _nozzle_world_m, _flame_throttle, _anim_time)
		_glow.visible = SimConfig.quality > 0
	queue_redraw()


func trigger_ignition_burst(nozzle_world_m: Vec2D) -> void:
	if planet == null:
		return
	var theta: float = planet.get_angle_from_position(nozzle_world_m)
	var surf_pt: Vec2D = planet.get_surface_point_m(theta)
	var tangent: Vec2D = Vec2D.new(cos(theta), sin(theta))
	var up: Vec2D = planet.get_radial_up_at_angle(theta)

	for i: int in range(22):
		var side: float = -1.0 if (i % 2 == 0) else 1.0
		var lat_speed: float = _rng.randf_range(7.0, 26.0) * side
		var up_speed: float = _rng.randf_range(1.2, 5.5)
		_spawn_smoke(
			surf_pt.add(tangent.mul(side * _rng.randf_range(0.5, 3.2))).add(up.mul(_rng.randf_range(0.3, 1.4))),
			tangent.mul(lat_speed).add(up.mul(up_speed)),
			_rng.randf_range(1.3, 2.5),
			_rng.randf_range(2.6, 5.2),
			_rng.randf_range(1.4, 2.8),
			Color(0.92, 0.96, 0.99, 0.74)
		)

	for _j: int in range(18):
		var side_s: float = -1.0 if _rng.randf() < 0.5 else 1.0
		_spawn_snow(
			surf_pt.add(tangent.mul(side_s * _rng.randf_range(4.0, 22.0))).add(up.mul(0.5)),
			tangent.mul(side_s * _rng.randf_range(8.0, 24.0)).add(up.mul(_rng.randf_range(3.0, 11.0))),
			_rng.randf_range(0.18, 0.42),
			_rng.randf_range(0.7, 1.5)
		)


func trigger_explosion(impact_pos_m: Vec2D, impact_speed_mps: float, rocket_rot_rad: float, fuel_ratio: float = 0.5, mass_kg: float = 6500.0) -> void:
	_blast_pos_m = impact_pos_m.duplicate_vec()
	_blast_start = _anim_time
	var energy: float = clampf(sqrt(maxf(mass_kg, 1.0) / 6500.0) * (0.50 + 0.85 * clampf(fuel_ratio, 0.0, 1.0)), 0.4, 1.65)
	_blast_power = clampf(impact_speed_mps / 40.0 * energy, 0.28, 1.75)
	if planet == null:
		return
	var theta: float = planet.get_angle_from_position(impact_pos_m)
	var up: Vec2D = planet.get_radial_up_at_angle(theta)
	var tangent: Vec2D = Vec2D.new(cos(theta), sin(theta))
	var scale_factor: float = clampf(impact_speed_mps / 18.0 * energy, 0.6, 3.0)
	var air: float = get_atmosphere_density_ratio(impact_pos_m.distance_to(planet.position_m) - planet.radius_m)

	_explosions.append({
		"pos_m": impact_pos_m.add(up.mul(2.0)),
		"age": 0.0,
		"duration": 1.25,
		"max_radius_m": 15.5 * scale_factor,
	})

	if _craters.size() >= MAX_CRATERS:
		_craters.remove_at(0)
	_craters.append({
		"pos_m": planet.get_surface_point_m(theta),
		"theta": theta,
		"half_w_m": 4.2 * clampf(scale_factor, 0.9, 2.0),
		"age": 0.0,
	})

	for _i: int in range(int([16, 23, 30][SimConfig.quality] * air)):
		var ang: float = _rng.randf_range(-PI * 0.46, PI * 0.46)
		var spd: float = _rng.randf_range(5.0, 24.0) * scale_factor
		var dir: Vec2D = tangent.mul(sin(ang)).add(up.mul(cos(ang)))
		var dark_t: float = _rng.randf()
		var col: Color = Color(0.22, 0.27, 0.34, 0.84).lerp(Color(0.95, 0.52, 0.22, 0.80), dark_t * 0.48)
		_spawn_smoke(
			impact_pos_m.add(up.mul(_rng.randf_range(0.5, 4.0))).add(tangent.mul(_rng.randf_range(-2.0, 2.0))),
			dir.mul(spd),
			_rng.randf_range(1.4, 3.2),
			_rng.randf_range(3.5, 7.5),
			_rng.randf_range(1.6, 3.6),
			col
		)

	if air > 0.03:
		for i: int in range([8, 14, 22][SimConfig.quality]):
			var side: float = -1.0 if i % 2 == 0 else 1.0
			_spawn_snow(impact_pos_m.add(up.mul(0.7)), tangent.mul(side * _rng.randf_range(3.0, 15.0) * scale_factor).add(up.mul(_rng.randf_range(1.0, 5.0))), _rng.randf_range(0.12, 0.38), _rng.randf_range(0.5, 1.4))

	for _k: int in range([20, 32, 44][SimConfig.quality]):
		var ang_s: float = _rng.randf_range(-PI * 0.48, PI * 0.48)
		var spd_s: float = _rng.randf_range(12.0, 48.0) * scale_factor
		var dir_s: Vec2D = tangent.mul(sin(ang_s)).add(up.mul(cos(ang_s)))
		_spawn_spark(
			impact_pos_m.add(up.mul(_rng.randf_range(0.5, 3.5))),
			dir_s.mul(spd_s),
			_rng.randf_range(0.55, 1.65)
		)

	var debris_colors: Array[Color] = [
		SimConfig.COLOR_ICE_WHITE,
		SimConfig.COLOR_PSA_ORANGE,
		SimConfig.COLOR_ICE_WHITE,
		Color(0.45, 0.58, 0.70, 1.0),
		SimConfig.COLOR_TURQUOISE,
	]
	for d: int in range([6, 10, MAX_DEBRIS_PIECES][SimConfig.quality]):
		var ang_d: float = _rng.randf_range(-PI * 0.44, PI * 0.44)
		var spd_d: float = _rng.randf_range(8.0, 32.0) * clampf(scale_factor, 0.8, 1.8)
		var dir_d: Vec2D = tangent.mul(sin(ang_d)).add(up.mul(cos(ang_d)))
		_debris.append({
			"pos_m": impact_pos_m.add(up.mul(_rng.randf_range(1.0, 5.5))).add(tangent.mul(_rng.randf_range(-1.5, 1.5))),
			"vel_m": dir_d.mul(spd_d),
			"rot": rocket_rot_rad + _rng.randf_range(-1.0, 1.0),
			"omega": _rng.randf_range(-8.5, 8.5),
			"w_m": _rng.randf_range(0.55, 1.7),
			"h_m": _rng.randf_range(0.35, 1.25),
			"color": debris_colors[d % debris_colors.size()],
			"age": 0.0,
			"max_age": _rng.randf_range(5.5, 9.0),
		})


func _emit_exhaust_smoke_and_snow(delta: float, atm: float) -> void:
	var near_pad_factor: float = clampf(1.0 - _altitude_m / 42.0, 0.0, 1.0)
	var smoke_rate: float = (10.0 + 46.0 * near_pad_factor) * _throttle * atm * [0.38, 0.68, 1.0][SimConfig.quality]
	_smoke_emit_accum += smoke_rate * delta

	var theta: float = planet.get_angle_from_position(_nozzle_world_m)
	var surf_pt: Vec2D = planet.get_surface_point_m(theta)
	var tangent: Vec2D = Vec2D.new(cos(theta), sin(theta))
	var up: Vec2D = planet.get_radial_up_at_angle(theta)

	while _smoke_emit_accum >= 1.0:
		_smoke_emit_accum -= 1.0
		if near_pad_factor > 0.12 and _rng.randf() < (0.78 * near_pad_factor):
			var side: float = -1.0 if _rng.randf() < 0.5 else 1.0
			var spread_x: float = side * _rng.randf_range(0.4, 3.6 + 6.0 * (1.0 - near_pad_factor))
			var lat_vel: float = side * _rng.randf_range(8.0, 26.0) * _throttle * near_pad_factor
			var up_vel: float = _rng.randf_range(0.8, 4.8) * _throttle
			var tint_warm: float = _rng.randf_range(0.0, 0.25)
			var col: Color = Color(0.93, 0.97, 1.0, 0.68 * atm).lerp(Color(1.0, 0.78, 0.55, 0.62 * atm), tint_warm)
			_spawn_smoke(
				surf_pt.add(tangent.mul(spread_x)).add(up.mul(_rng.randf_range(0.25, 1.2))),
				tangent.mul(lat_vel).add(up.mul(up_vel)),
				_rng.randf_range(1.0, 2.0),
				_rng.randf_range(2.2, 4.8),
				_rng.randf_range(1.2, 2.5),
				col
			)
		else:
			var jitter: Vec2D = tangent.mul(_rng.randf_range(-0.6, 0.6))
			var exhaust_vel: Vec2D = _rocket_vel_mps.mul(0.25).add(_exhaust_dir.mul(_rng.randf_range(14.0, 30.0) * _throttle))
			exhaust_vel = exhaust_vel.add(tangent.mul(_rng.randf_range(-3.0, 3.0)))
			_spawn_smoke(
				_nozzle_world_m.add(_exhaust_dir.mul(1.8)).add(jitter),
				exhaust_vel,
				_rng.randf_range(0.75, 1.35),
				_rng.randf_range(1.8, 3.6),
				_rng.randf_range(0.75, 1.65) * clampf(atm + 0.25, 0.25, 1.0),
				Color(0.88, 0.95, 0.99, 0.48 * atm)
			)

	if near_pad_factor > 0.15:
		var snow_rate: float = 28.0 * near_pad_factor * _throttle * [0.32, 0.65, 1.0][SimConfig.quality]
		_snow_emit_accum += snow_rate * delta
		while _snow_emit_accum >= 1.0:
			_snow_emit_accum -= 1.0
			var side_s: float = -1.0 if _rng.randf() < 0.5 else 1.0
			var start_x: float = side_s * _rng.randf_range(3.5, 24.0)
			_spawn_snow(
				surf_pt.add(tangent.mul(start_x)).add(up.mul(_rng.randf_range(0.2, 1.0))),
				tangent.mul(side_s * _rng.randf_range(7.0, 22.0) * _throttle).add(up.mul(_rng.randf_range(2.5, 9.5) * _throttle)),
				_rng.randf_range(0.14, 0.36),
				_rng.randf_range(0.6, 1.45)
			)


func _emit_damage_smoke(delta: float) -> void:
	_damage_smoke_accum += 6.5 * delta
	while _damage_smoke_accum >= 1.0:
		_damage_smoke_accum -= 1.0
		var theta: float = planet.get_angle_from_position(_nozzle_world_m)
		var up: Vec2D = planet.get_radial_up_at_angle(theta)
		var tangent: Vec2D = Vec2D.new(cos(theta), sin(theta))
		_spawn_smoke(
			_nozzle_world_m.add(up.mul(_rng.randf_range(0.5, 2.5))).add(tangent.mul(_rng.randf_range(-0.6, 0.6))),
			up.mul(_rng.randf_range(1.6, 3.8)).add(tangent.mul(_rng.randf_range(-1.2, 1.2))),
			_rng.randf_range(0.6, 1.2),
			_rng.randf_range(1.2, 2.2),
			_rng.randf_range(1.4, 2.6),
			Color(0.28, 0.33, 0.40, 0.58)
		)


func _emit_heating_sparks(delta: float) -> void:
	var spd: float = _rocket_vel_mps.length()
	if spd < 100.0:
		return
	var rate: float = clampf((_heating_ratio - 0.20) * 34.0, 0.0, 32.0)
	_heat_spark_accum += rate * delta
	var v_dir: Vec2D = _rocket_vel_mps.mul(1.0 / spd)
	var perp: Vec2D = Vec2D.new(-v_dir.y, v_dir.x)
	while _heat_spark_accum >= 1.0:
		_heat_spark_accum -= 1.0
		var side_off: float = _rng.randf_range(-1.4, 1.4)
		var spawn_pt: Vec2D = _body_center_world_m.add(v_dir.mul(_rng.randf_range(2.5, 5.2))).add(perp.mul(side_off))
		var spark_vel: Vec2D = _rocket_vel_mps.mul(0.82).add(perp.mul(_rng.randf_range(-14.0, 14.0)))
		_spawn_spark(spawn_pt, spark_vel, _rng.randf_range(0.18, 0.42))


func _spawn_smoke(pos_m: Vec2D, vel_m: Vec2D, radius_m: float, grow_rate: float, max_life: float, color: Color) -> void:
	while _smoke.size() >= [36, 72, MAX_SMOKE_PARTICLES][SimConfig.quality]:
		_smoke.remove_at(0)
	_smoke.append({
		"pos_m": pos_m,
		"vel_m": vel_m,
		"radius_m": radius_m,
		"grow_rate": grow_rate,
		"life": 0.0,
		"max_life": max_life,
		"color": color,
	})


func _spawn_snow(pos_m: Vec2D, vel_m: Vec2D, radius_m: float, max_life: float) -> void:
	while _snow.size() >= [18, 35, MAX_SNOW_PARTICLES][SimConfig.quality]:
		_snow.remove_at(0)
	_snow.append({
		"pos_m": pos_m,
		"vel_m": vel_m,
		"radius_m": radius_m,
		"life": 0.0,
		"max_life": max_life,
	})


func _spawn_spark(pos_m: Vec2D, vel_m: Vec2D, max_life: float) -> void:
	while _sparks.size() >= [26, 52, MAX_SPARK_PARTICLES][SimConfig.quality]:
		_sparks.remove_at(0)
	_sparks.append({
		"pos_m": pos_m,
		"vel_m": vel_m,
		"life": 0.0,
		"max_life": max_life,
	})


func _update_particles(delta: float) -> void:
	var i: int = _smoke.size() - 1
	while i >= 0:
		var p: Dictionary = _smoke[i]
		p["life"] = float(p["life"]) + delta
		if float(p["life"]) >= float(p["max_life"]):
			_smoke.remove_at(i)
		else:
			var pos_m: Vec2D = p["pos_m"]
			var vel_m: Vec2D = p["vel_m"]
			p["pos_m"] = pos_m.add(vel_m.mul(delta))
			p["vel_m"] = vel_m.mul(maxf(0.0, 1.0 - 1.55 * delta))
			p["radius_m"] = float(p["radius_m"]) + float(p["grow_rate"]) * delta
		i -= 1

	i = _snow.size() - 1
	while i >= 0:
		var s: Dictionary = _snow[i]
		s["life"] = float(s["life"]) + delta
		if float(s["life"]) >= float(s["max_life"]):
			_snow.remove_at(i)
		else:
			var pos_m: Vec2D = s["pos_m"]
			var vel_m: Vec2D = s["vel_m"]
			var g_vec: Vec2D = GravitySystem.compute_acceleration_for_body(pos_m, planet)
			vel_m = vel_m.add(g_vec.mul(delta * 0.55)).mul(maxf(0.0, 1.0 - 1.2 * delta))
			s["vel_m"] = vel_m
			s["pos_m"] = pos_m.add(vel_m.mul(delta))
		i -= 1

	i = _sparks.size() - 1
	while i >= 0:
		var sp: Dictionary = _sparks[i]
		sp["life"] = float(sp["life"]) + delta
		if float(sp["life"]) >= float(sp["max_life"]):
			_sparks.remove_at(i)
		else:
			var pos_m: Vec2D = sp["pos_m"]
			var vel_m: Vec2D = sp["vel_m"]
			var g_vec: Vec2D = GravitySystem.compute_acceleration_for_body(pos_m, planet)
			vel_m = vel_m.add(g_vec.mul(delta)).mul(maxf(0.0, 1.0 - 0.5 * delta))
			sp["vel_m"] = vel_m
			sp["pos_m"] = pos_m.add(vel_m.mul(delta))
		i -= 1

	i = _debris.size() - 1
	while i >= 0:
		var d: Dictionary = _debris[i]
		d["age"] = float(d["age"]) + delta
		if float(d["age"]) >= float(d["max_age"]):
			_debris.remove_at(i)
		else:
			var pos_m: Vec2D = d["pos_m"]
			var vel_m: Vec2D = d["vel_m"]
			var g_vec: Vec2D = GravitySystem.compute_acceleration_for_body(pos_m, planet)
			vel_m = vel_m.add(g_vec.mul(delta))
			var next_pos: Vec2D = pos_m.add(vel_m.mul(delta))
			var th: float = planet.get_angle_from_position(next_pos)
			var surf_r: float = planet.get_surface_radius_at_angle(th) + 0.35
			if next_pos.distance_to(planet.position_m) <= surf_r:
				next_pos = planet.position_m.add(Vec2D.from_polar_north(surf_r, th))
				var up: Vec2D = planet.get_radial_up_at_angle(th)
				var vn: float = vel_m.dot(up)
				if vn < 0.0:
					vel_m = vel_m.sub(up.mul(vn * 1.32)).mul(0.55)
				d["omega"] = float(d["omega"]) * 0.55
			d["pos_m"] = next_pos
			d["vel_m"] = vel_m
			d["rot"] = float(d["rot"]) + float(d["omega"]) * delta
		i -= 1

	i = _explosions.size() - 1
	while i >= 0:
		var ex: Dictionary = _explosions[i]
		ex["age"] = float(ex["age"]) + delta
		if float(ex["age"]) >= float(ex["duration"]):
			_explosions.remove_at(i)
		i -= 1

	for cr: Dictionary in _craters:
		cr["age"] = float(cr["age"]) + delta


func _draw() -> void:
	if planet == null or origin == null:
		return

	var ppm: float = origin.pixels_per_meter
	var atm: float = get_atmosphere_density_ratio(_altitude_m)

	# Persistent crash scorch craters & cooling embers
	for cr: Dictionary in _craters:
		_draw_crater(cr, ppm)

	# Subtle idle cryogenic boil-off mist near the tank/nozzle on the pad
	if not _engine_active and not _is_destroyed and not _is_damaged and _altitude_m < 3.5 and atm > 0.70 and ppm >= 2.0:
		_draw_pad_cryo_mist(ppm)

	_draw_blast(ppm)
	if _flame_throttle > 0.005 and ppm * SimConfig.ROCKET_HEIGHT_M >= 8.0:
		_draw_engine_flame(ppm, atm)

	if _mach_number >= 0.84 and _mach_number <= 1.38 and atm > 0.03:
		_draw_transonic_cone(ppm, atm)

	if _heating_ratio > 0.02 and atm > 0.002:
		_draw_reentry_heating_glow(ppm, atm)

	# Volume-shaded billowing smoke puffs (soft halo + cool underside + lit crest)
	for p: Dictionary in _smoke:
		var p_px: Vector2 = origin.world_to_screen(p["pos_m"])
		var r_px: float = maxf(float(p["radius_m"]) * ppm, 1.5)
		if not origin.is_screen_point_near_viewport(p_px, r_px + 24.0):
			continue
		var life_t: float = clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var base_col: Color = p["color"]
		var alpha: float = base_col.a * (1.0 - life_t) * (1.0 - life_t * 0.32)
		# Soft, asymmetrical vapor sprite instead of hard-edged repeated discs.
		# Positions remain in Vec2D world metres; the sprite grows at particle age.
		var size: Vector2 = Vector2.ONE * r_px * 3.2
		draw_texture_rect(VAPOR, Rect2(p_px - size * 0.5, size), false, Color(base_col.r, base_col.g, base_col.b, alpha))

	for s: Dictionary in _snow:
		var s_px: Vector2 = origin.world_to_screen(s["pos_m"])
		var sr_px: float = maxf(float(s["radius_m"]) * ppm, 1.3)
		if not origin.is_screen_point_near_viewport(s_px, 24.0):
			continue
		var st: float = clampf(float(s["life"]) / float(s["max_life"]), 0.0, 1.0)
		draw_circle(s_px, sr_px, Color(0.92, 0.98, 1.0, (1.0 - st) * 0.90))

	for d: Dictionary in _debris:
		var d_px: Vector2 = origin.world_to_screen(d["pos_m"])
		if not origin.is_screen_point_near_viewport(d_px, 60.0):
			continue
		var w_px: float = maxf(float(d["w_m"]) * ppm, 2.2)
		var h_px: float = maxf(float(d["h_m"]) * ppm, 1.8)
		var age_t: float = clampf(float(d["age"]) / float(d["max_age"]), 0.0, 1.0)
		var fade: float = clampf(1.0 - maxf((age_t - 0.72) / 0.28, 0.0), 0.0, 1.0)
		var col: Color = d["color"]
		col.a = fade
		draw_set_transform(d_px, float(d["rot"]), Vector2.ONE)
		draw_rect(Rect2(-w_px * 0.5, -h_px * 0.5, w_px, h_px), col, true)
		draw_rect(Rect2(-w_px * 0.5, -h_px * 0.5, w_px, h_px), Color(0.043, 0.098, 0.188, fade * 0.9), false, 1.2)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	for sp: Dictionary in _sparks:
		var sp_px: Vector2 = origin.world_to_screen(sp["pos_m"])
		if not origin.is_screen_point_near_viewport(sp_px, 32.0):
			continue
		var spt: float = clampf(float(sp["life"]) / float(sp["max_life"]), 0.0, 1.0)
		var vel_m: Vec2D = sp["vel_m"]
		var tail_offset: Vector2 = Vector2(vel_m.x, vel_m.y) * clampf(ppm * 0.035, 0.05, 0.9)
		var col_sp: Color = Color(1.0, 0.92, 0.65, 1.0 - spt).lerp(Color(1.0, 0.45, 0.12, 1.0 - spt), spt)
		draw_line(sp_px, sp_px - tail_offset, col_sp, clampf(ppm * 0.08, 1.5, 3.2), true)
		draw_circle(sp_px, clampf(ppm * 0.09, 1.6, 3.0), Color(1.0, 0.98, 0.85, 1.0 - spt))

	for ex: Dictionary in _explosions:
		var ex_px: Vector2 = origin.world_to_screen(ex["pos_m"])
		var t: float = clampf(float(ex["age"]) / float(ex["duration"]), 0.0, 1.0)
		var max_r_px: float = maxf(float(ex["max_radius_m"]) * ppm, 18.0)
		var expand: float = 1.0 - pow(1.0 - t, 2.4)
		var cur_r: float = max_r_px * expand

		# Brief blinding initial ignition flash
		if t < 0.16:
			var flash_t: float = 1.0 - (t / 0.16)
			draw_circle(ex_px, max_r_px * (1.2 + 0.8 * (1.0 - flash_t)), Color(1.0, 0.97, 0.88, flash_t * 0.72))

		# Outer pressure shockwave ring + secondary vapor ring
		if t < 0.68:
			var ring_t: float = t / 0.68
			draw_arc(ex_px, max_r_px * (0.28 + 1.55 * ring_t), 0.0, TAU, 40, Color(0.95, 0.98, 1.0, (1.0 - ring_t) * 0.72), 2.8, true)
		if t > 0.08 and t < 0.82:
			var ring2_t: float = (t - 0.08) / 0.74
			draw_arc(ex_px, max_r_px * (0.18 + 1.05 * ring2_t), 0.0, TAU, 36, Color(1.0, 0.74, 0.44, (1.0 - ring2_t) * 0.48), 2.0, true)

		# Multi-shell fireball
		for k: int in range(4):
			var ang: float = k * 2.399
			var c: Vector2 = ex_px + Vector2(cos(ang), sin(ang)) * cur_r * 0.27
			var sz: Vector2 = Vector2.ONE * cur_r * (2.1 + 0.16 * k)
			if cur_r > 0.05:
				draw_texture_rect(VAPOR, Rect2(c - sz * 0.5, sz), false, Color(1.0, 0.23 + 0.10 * k, 0.05, (1.0 - t) * 0.84))
		if t < 0.58:
			var core_t: float = 1.0 - (t / 0.58)
			draw_circle(ex_px, cur_r * 0.48, Color(1.0, 0.97, 0.86, core_t * 0.95))


func _draw_crater(cr: Dictionary, ppm: float) -> void:
	var c_px: Vector2 = origin.world_to_screen(cr["pos_m"])
	if not origin.is_screen_point_near_viewport(c_px, 120.0):
		return
	var hw_px: float = maxf(float(cr["half_w_m"]) * ppm, 6.0)
	var h_px: float = maxf(0.55 * ppm, 2.5)
	var age: float = float(cr["age"])
	var ember_glow: float = clampf(1.0 - age / 14.0, 0.0, 1.0)
	var scorch_fade: float = clampf(1.0 - maxf((age - 25.0) / 20.0, 0.0), 0.25, 1.0)

	draw_set_transform(c_px, float(cr["theta"]), Vector2(1.0, maxf(h_px / maxf(hw_px * 0.5, 0.1), 0.08)))
	draw_circle(Vector2.ZERO, hw_px * 0.52, Color(0.08, 0.10, 0.14, 0.82 * scorch_fade))
	draw_circle(Vector2.ZERO, hw_px * 0.34, Color(0.18, 0.14, 0.12, 0.72 * scorch_fade))
	if ember_glow > 0.02:
		var pulse: float = 0.75 + 0.25 * sin(_anim_time * 5.2 + float(cr["theta"]) * 12.0)
		draw_circle(Vector2.ZERO, hw_px * 0.24, Color(1.0, 0.42, 0.12, 0.65 * ember_glow * pulse))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_pad_cryo_mist(ppm: float) -> void:
	var nozzle_px: Vector2 = origin.world_to_screen(_nozzle_world_m)
	if not origin.is_screen_point_near_viewport(nozzle_px, 120.0):
		return
	var tank_base_px: Vector2 = nozzle_px + Vector2(0.0, -2.8 * ppm)
	for i: int in range(6):
		var phase: float = fposmod(_anim_time * 0.42 + float(i) / 6.0, 1.0)
		var side: float = 1.0 if (i % 2 == 0) else -1.0
		var ox: float = side * (0.65 + phase * 3.2) * ppm
		var oy: float = phase * 2.1 * ppm
		var r_px: float = maxf((0.40 + phase * 1.15) * ppm, 1.6)
		var alpha: float = sin(phase * PI) * 0.22
		draw_circle(tank_base_px + Vector2(ox, oy), r_px, Color(0.88, 0.96, 1.0, alpha))


func _draw_transonic_cone(ppm: float, atm: float) -> void:
	var center_px: Vector2 = origin.world_to_screen(_body_center_world_m)
	if not origin.is_screen_point_near_viewport(center_px, 140.0):
		return
	var rocket_px_h: float = SimConfig.ROCKET_HEIGHT_M * ppm
	if rocket_px_h < 14.0:
		return

	var peak_dist: float = absf(_mach_number - SimConfig.AERO_TRANSONIC_MACH_PEAK)
	var mach_env: float = clampf(1.0 - peak_dist / 0.30, 0.0, 1.0)
	var alpha: float = mach_env * mach_env * clampf(atm * 1.6, 0.0, 0.55)
	if alpha <= 0.02:
		return

	var cone_w: float = (2.6 + 1.8 * (1.0 - mach_env)) * ppm
	var cone_len: float = 4.6 * ppm
	var y_apex: float = -2.2 * ppm

	draw_set_transform(center_px, _rocket_rot_rad, Vector2.ONE)
	var cone_poly: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, y_apex - 1.2 * ppm),
		Vector2(cone_w, y_apex + cone_len),
		Vector2(0.0, y_apex + cone_len * 0.62),
		Vector2(-cone_w, y_apex + cone_len),
	])
	draw_colored_polygon(cone_poly, Color(0.92, 0.98, 1.0, alpha * 0.42))
	draw_line(Vector2(-cone_w, y_apex + cone_len), Vector2(0.0, y_apex - 1.2 * ppm), Color(1.0, 1.0, 1.0, alpha * 0.65), clampf(ppm * 0.08, 1.2, 2.5), true)
	draw_line(Vector2(0.0, y_apex - 1.2 * ppm), Vector2(cone_w, y_apex + cone_len), Color(1.0, 1.0, 1.0, alpha * 0.65), clampf(ppm * 0.08, 1.2, 2.5), true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_reentry_heating_glow(ppm: float, atm: float) -> void:
	var spd: float = _rocket_vel_mps.length()
	if spd < 50.0:
		return
	var center_px: Vector2 = origin.world_to_screen(_body_center_world_m)
	if not origin.is_screen_point_near_viewport(center_px, 180.0):
		return

	var vel_angle: float = atan2(_rocket_vel_mps.x, -_rocket_vel_mps.y)
	var intensity: float = clampf(_heating_ratio, 0.0, 1.25) * clampf(atm * 4.0, 0.25, 1.0)
	var flicker: float = 0.90 + 0.16 * sin(_anim_time * 49.0)
	var nose_r: float = maxf(2.4 * ppm * (0.9 + 0.35 * intensity), 8.0)
	var arc_y: float = -4.2 * ppm

	draw_set_transform(center_px, vel_angle, Vector2.ONE)
	# Outer ionized orange-red bow envelope
	draw_arc(
		Vector2(0.0, arc_y + nose_r * 0.35),
		nose_r * 1.18 * flicker,
		-PI * 0.88,
		-PI * 0.12,
		22,
		Color(1.0, 0.38, 0.10, clampf(0.55 * intensity, 0.0, 0.72)),
		clampf(nose_r * 0.48, 3.0, 22.0),
		true
	)
	# Bright amber plasma shock front
	draw_arc(
		Vector2(0.0, arc_y + nose_r * 0.25),
		nose_r * 0.92,
		-PI * 0.82,
		-PI * 0.18,
		20,
		Color(1.0, 0.74, 0.28, clampf(0.70 * intensity, 0.0, 0.85)),
		clampf(nose_r * 0.28, 2.0, 13.0),
		true
	)
	# White-hot stagnation cap
	draw_arc(
		Vector2(0.0, arc_y + nose_r * 0.18),
		nose_r * 0.76,
		-PI * 0.72,
		-PI * 0.28,
		16,
		Color(1.0, 0.97, 0.88, clampf(0.78 * intensity, 0.0, 0.92)),
		clampf(nose_r * 0.14, 1.5, 7.0),
		true
	)
	# Trailing ionized slipstream ribbons at high heat flux
	if _heating_ratio > 0.35:
		var streak_a: float = clampf((_heating_ratio - 0.35) * 0.65, 0.0, 0.55)
		var trail_len: float = (6.0 + 7.0 * intensity) * ppm
		for side: int in [-1, 1]:
			var sx: float = float(side) * nose_r * 0.94
			draw_line(
				Vector2(sx, arc_y + nose_r * 0.15),
				Vector2(sx * 1.18, arc_y + trail_len * flicker),
				Color(1.0, 0.56, 0.18, streak_a),
				clampf(ppm * 0.22, 1.6, 5.0),
				true
			)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


var _blast_pos_m: Vec2D = null
var _blast_start: float = -100.0
var _blast_power: float = 1.0


# Flash, shockwave and glowing embers on top of the particle explosion.
func _draw_blast(ppm: float) -> void:
	var age: float = _anim_time - _blast_start
	if _blast_pos_m == null or age < 0.0 or age > 1.8:
		return
	var c: Vector2 = origin.world_to_screen(_blast_pos_m)
	var u: float = ppm * _blast_power
	var flash: float = clampf(1.0 - age / 0.25, 0.0, 1.0)
	draw_circle(c, (4.0 + 20.0 * age) * u, Color(1.0, 0.92, 0.75, 0.8 * flash))
	draw_arc(c, (2.0 + 28.0 * age) * u, 0.0, TAU, 64, Color(1.0, 0.95, 0.9, clampf(0.7 - age, 0.0, 0.7)), maxf(0.5 * u * (1.0 - age), 1.0), true)
	for i: int in range([10, 18, 30][SimConfig.quality]):
		var a: float = -PI * fposmod(i * 0.618, 1.0)
		var v: float = 7.0 + (i * 7) % 11
		var at := func(t: float) -> Vector2:
			return c + (Vector2(cos(a), sin(a)) * v * t + Vector2(0, 4.9 * t * t)) * u
		draw_line(at.call(maxf(age - 0.08, 0.0)), at.call(age), Color(1.0, 0.75 - 0.3 * age, 0.25, 1.0 - age / 1.8), maxf(0.14 * u, 1.5), true)


func _draw_engine_flame(ppm: float, atm: float) -> void:
	var nozzle_px: Vector2 = origin.world_to_screen(_nozzle_world_m)
	if not origin.is_screen_point_near_viewport(nozzle_px, 260.0):
		return
	var vac: float = clampf(1.0 - atm, 0.0, 1.0)
	var length_m: float = (3.0 + 10.0 * _flame_throttle) * (1.0 + 0.7 * vac)
	# Deflector trench catches the jet at liftoff. Prevent the visual flame
	# from painting through the snow and concrete on the launch deck.
	if _altitude_m < 20.0:
		length_m = minf(length_m, _altitude_m + 2.25)
	var length: float = maxf(length_m * ppm, 6.0 * _flame_throttle)
	var width: float = maxf((0.7 + 0.3 * _flame_throttle) * (1.0 + 1.8 * vac) * ppm, 2.2)
	draw_set_transform(nozzle_px, _rocket_rot_rad, Vector2.ONE)
	var glow_size: Vector2 = Vector2(width * 5.0, width * 4.0)
	draw_texture_rect(VAPOR, Rect2(-glow_size * 0.5, glow_size), false, Color(1.0, 0.58, 0.22, 0.70 * _flame_throttle))
	# Outer to inner: [width, length, colour]
	_plume(width * 1.55, length * 1.15, Color(0.95, 0.30, 0.12, (0.45 - 0.2 * vac) * _flame_throttle), 0.0)
	_plume(width * 1.10, length * 0.95, Color(1.0, 0.62, 0.22, (0.80 - 0.3 * vac) * _flame_throttle), 1.7)
	_plume(width * 0.72, length * 0.66, Color(0.45, 0.80, 1.0, 0.90 * _flame_throttle), 3.1)
	_plume(width * 0.40, length * 0.40, Color(0.98, 1.0, 1.0, _flame_throttle), 4.6)
	if atm > 0.3 and length > 26.0:
		for k: int in range(4):
			var c := Vector2(0, length * (0.12 + 0.12 * k))
			var r: float = width * (0.30 - 0.045 * k) * (1.0 + 0.1 * sin(_anim_time * 60.0 + k))
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]),
					Color(1.0, 0.97, 0.90, (0.8 - 0.16 * k) * atm * _flame_throttle))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# Teardrop plume drawn as segments, fading towards the tip, with a travelling ripple.
func _plume(w: float, length: float, col: Color, phase: float) -> void:
	var prev_l := Vector2(-w * 0.55, 0)
	var prev_r := Vector2(w * 0.55, 0)
	var prev_c: Color = col
	var segments: int = [7, 10, 14][SimConfig.quality]
	for i: int in range(1, segments + 1):
		var t: float = float(i) / float(segments)
		var ripple: float = 1.0 + 0.13 * sin(t * 17.0 - _anim_time * 38.0 + phase) * t
		var half: float = w * (0.55 + 0.9 * t) * (1.0 - t) * 1.35 * ripple + 0.3
		var x: float = sin(_anim_time * 23.0 + t * 6.0 + phase) * w * 0.12 * t
		var left := Vector2(x - half, length * t)
		var right := Vector2(x + half, length * t)
		var c := Color(col, col.a * (1.0 - t * t))
		draw_primitive(PackedVector2Array([prev_l, prev_r, right]), PackedColorArray([prev_c, prev_c, c]), PackedVector2Array())
		draw_primitive(PackedVector2Array([prev_l, right, left]), PackedColorArray([prev_c, c, c]), PackedVector2Array())
		prev_l = left
		prev_r = right
		prev_c = c
