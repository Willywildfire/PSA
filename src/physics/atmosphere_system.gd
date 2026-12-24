class_name AtmosphereSystem
extends RefCounted
## Single-source-of-truth 64-bit SI atmospheric model for Polàris (v0.03).
## Exponential decay with scale height H = 7,500 m, smooth cubic Hermite taper
## from 45,000 m to 50,000 m, and strictly zero density/pressure at >= 50,000 m.


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(edge1 - edge0, 1e-6), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func get_atmosphere_height_m(body: CelestialBodyData = null) -> float:
	if body != null:
		return maxf(body.atmosphere_height_m, 0.0)
	return SimConfig.ATMOSPHERE_HEIGHT_M


static func get_density_ratio(altitude_m: float, body: CelestialBodyData = null) -> float:
	var atmo_h: float = get_atmosphere_height_m(body)
	if atmo_h <= 0.0 or altitude_m >= atmo_h:
		return 0.0

	var h: float = maxf(altitude_m, 0.0)
	var exp_val: float = exp(-h / SimConfig.ATMOSPHERE_SCALE_HEIGHT_M)
	var fade_start: float = minf(SimConfig.ATMOSPHERE_FADE_START_M, atmo_h * 0.9)
	if atmo_h == SimConfig.ATMOSPHERE_HEIGHT_M:
		fade_start = SimConfig.ATMOSPHERE_FADE_START_M
	if h <= fade_start:
		return exp_val
	var fade: float = 1.0 - _smoothstep(fade_start, atmo_h, h)
	return exp_val * fade


static func get_density_kg_m3(altitude_m: float, body: CelestialBodyData = null) -> float:
	return SimConfig.ATMOSPHERE_SEA_LEVEL_DENSITY_KG_M3 * get_density_ratio(altitude_m, body)


static func get_pressure_pa(altitude_m: float, body: CelestialBodyData = null) -> float:
	return SimConfig.ATMOSPHERE_SEA_LEVEL_PRESSURE_PA * get_density_ratio(altitude_m, body)


static func get_pressure_ratio(altitude_m: float, body: CelestialBodyData = null) -> float:
	return get_density_ratio(altitude_m, body)


static func get_temperature_k(altitude_m: float, body: CelestialBodyData = null) -> float:
	var atmo_h: float = get_atmosphere_height_m(body)
	if altitude_m >= atmo_h:
		return SimConfig.ATMOSPHERE_MIN_TEMP_K
	var h: float = maxf(altitude_m, 0.0)
	if h <= 11000.0:
		return maxf(SimConfig.ATMOSPHERE_SEA_LEVEL_TEMP_K - SimConfig.ATMOSPHERE_TEMP_LAPSE_K_M * h, SimConfig.ATMOSPHERE_MIN_TEMP_K)
	if h <= 28000.0:
		return SimConfig.ATMOSPHERE_MIN_TEMP_K
	# Mild stratospheric warming toward upper mesosphere blend
	var t: float = clampf((h - 28000.0) / 17000.0, 0.0, 1.0)
	return SimConfig.ATMOSPHERE_MIN_TEMP_K + t * 28.0


static func get_speed_of_sound_mps(altitude_m: float, body: CelestialBodyData = null) -> float:
	var temp_k: float = get_temperature_k(altitude_m, body)
	return sqrt(SimConfig.ATMOSPHERE_ADIABATIC_GAMMA * SimConfig.ATMOSPHERE_GAS_CONSTANT_AIR * temp_k)


static func get_mach_number(speed_mps: float, altitude_m: float, body: CelestialBodyData = null) -> float:
	if altitude_m >= get_atmosphere_height_m(body):
		return 0.0
	var a: float = maxf(get_speed_of_sound_mps(altitude_m, body), 1.0)
	return maxf(speed_mps, 0.0) / a


static func get_dynamic_pressure_pa(speed_mps: float, altitude_m: float, body: CelestialBodyData = null) -> float:
	var rho: float = get_density_kg_m3(altitude_m, body)
	return 0.5 * rho * speed_mps * speed_mps


static func sample_at(altitude_m: float, speed_mps: float = 0.0, body: CelestialBodyData = null) -> Dictionary:
	var ratio: float = get_density_ratio(altitude_m, body)
	var rho: float = SimConfig.ATMOSPHERE_SEA_LEVEL_DENSITY_KG_M3 * ratio
	var pressure: float = SimConfig.ATMOSPHERE_SEA_LEVEL_PRESSURE_PA * ratio
	var temp_k: float = get_temperature_k(altitude_m, body)
	var sound_spd: float = sqrt(SimConfig.ATMOSPHERE_ADIABATIC_GAMMA * SimConfig.ATMOSPHERE_GAS_CONSTANT_AIR * temp_k)
	var mach: float = (maxf(speed_mps, 0.0) / maxf(sound_spd, 1.0)) if ratio > 0.0 else 0.0
	var q_pa: float = 0.5 * rho * speed_mps * speed_mps
	return {
		"ratio": ratio,
		"density_kg_m3": rho,
		"pressure_pa": pressure,
		"temperature_k": temp_k,
		"speed_of_sound_mps": sound_spd,
		"mach": mach,
		"dynamic_pressure_pa": q_pa,
		"in_atmosphere": ratio > 0.0,
	}
