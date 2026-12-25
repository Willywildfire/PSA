class_name AerodynamicsSystem
extends RefCounted
## 2D aerodynamic drag, dynamic pressure, heating proxy, and weathercock stability (v0.03).
## Weathercock damping uses physical aerodynamic pitch damping floored by a critical
## damping ratio (zeta = 0.72) when statically stable (SM > 0), preventing wild
## oscillation across all altitudes while keeping finless rockets (SM < 0) unstable.


static func get_transonic_cd_multiplier(mach: float) -> float:
	if mach <= SimConfig.AERO_TRANSONIC_MACH_LOW or mach >= SimConfig.AERO_TRANSONIC_MACH_HIGH:
		return 1.0
	if mach <= SimConfig.AERO_TRANSONIC_MACH_PEAK:
		var t_up: float = (mach - SimConfig.AERO_TRANSONIC_MACH_LOW) / maxf(SimConfig.AERO_TRANSONIC_MACH_PEAK - SimConfig.AERO_TRANSONIC_MACH_LOW, 1e-4)
		return 1.0 + SimConfig.AERO_TRANSONIC_CD_BOOST * (t_up * t_up * (3.0 - 2.0 * t_up))
	var t_dn: float = (SimConfig.AERO_TRANSONIC_MACH_HIGH - mach) / maxf(SimConfig.AERO_TRANSONIC_MACH_HIGH - SimConfig.AERO_TRANSONIC_MACH_PEAK, 1e-4)
	return 1.0 + SimConfig.AERO_TRANSONIC_CD_BOOST * (t_dn * t_dn * (3.0 - 2.0 * t_dn))


static func compute_aero_state(
	velocity_mps: Vec2D,
	rotation_rad: float,
	angular_velocity_rad_s: float,
	altitude_m: float,
	mass_kg: float,
	static_margin_m: float,
	cn_total: float,
	inertia_kg_m2: float,
	dt_s: float,
	body: CelestialBodyData = null,
	cd_multiplier: float = 1.0
) -> Dictionary:
	var speed: float = velocity_mps.length()
	var atmo: Dictionary = AtmosphereSystem.sample_at(altitude_m, speed, body)
	var rho: float = float(atmo["density_kg_m3"])
	var mach: float = float(atmo["mach"])
	var q_pa: float = float(atmo["dynamic_pressure_pa"])

	if rho <= 1e-10 or speed <= 1e-5:
		return {
			"drag_accel_mps2": Vec2D.zero(),
			"drag_force_n": 0.0,
			"aero_ang_accel_rad_s2": 0.0,
			"aoa_rad": 0.0,
			"dynamic_pressure_pa": q_pa,
			"mach": mach,
			"density_kg_m3": rho,
			"pressure_pa": float(atmo["pressure_pa"]),
			"heating_ratio": 0.0,
			"heat_flux_proxy": 0.0,
		}

	# Body frame in Godot 2D Y-down polar convention (rot = 0 -> North (0, -1))
	var fwd: Vec2D = Vec2D.new(sin(rotation_rad), -cos(rotation_rad))
	var right: Vec2D = Vec2D.new(cos(rotation_rad), sin(rotation_rad))

	var v_par: float = velocity_mps.dot(fwd)
	var v_perp: float = velocity_mps.dot(right)
	var aoa_rad: float = atan2(v_perp, v_par)

	var cos_a: float = absf(v_par) / speed
	var sin_a: float = absf(v_perp) / speed
	var signed_sin_a: float = clampf(v_perp / speed, -1.0, 1.0)

	# Directional axial Cd (streamlined nose-first vs blunt tail-first reentry)
	var cd_axial: float = SimConfig.AERO_CD_FRONT if v_par >= 0.0 else SimConfig.AERO_CD_TAIL
	var wave_mul: float = get_transonic_cd_multiplier(mach)
	var cda_eff: float = (
		cd_axial * SimConfig.AERO_FRONT_AREA_M2 * cos_a * cos_a
		+ SimConfig.AERO_CD_SIDE * SimConfig.AERO_SIDE_AREA_M2 * sin_a * sin_a
	) * wave_mul * maxf(cd_multiplier, 0.0)

	var drag_force_n: float = q_pa * cda_eff
	var safe_mass: float = maxf(mass_kg, 1.0)
	var raw_drag_accel: float = drag_force_n / safe_mass
	var safe_dt: float = maxf(dt_s, 1e-4)
	var max_drag_accel: float = (speed / safe_dt) * SimConfig.AERO_MAX_DRAG_VEL_FRAC
	var clamped_drag_accel: float = minf(raw_drag_accel, max_drag_accel)
	var drag_dir: Vec2D = velocity_mps.mul(-1.0 / speed)
	var drag_accel: Vec2D = drag_dir.mul(clamped_drag_accel)

	# Weathercock restoring torque + pitch damping
	var safe_inertia: float = maxf(inertia_kg_m2, 100.0)
	var k_slope: float = SimConfig.AERO_STABILITY_GAIN * q_pa * SimConfig.AERO_FRONT_AREA_M2 * cn_total * static_margin_m
	var tau_restore: float = k_slope * signed_sin_a

	var arm_sq: float = static_margin_m * static_margin_m + 2.5
	var c_phys: float = SimConfig.AERO_DAMPING_GAIN * 0.5 * rho * maxf(speed, 1.0) * (cn_total * SimConfig.AERO_FRONT_AREA_M2 * arm_sq)
	var c_eff: float = c_phys
	if static_margin_m > 0.0:
		var c_crit: float = 2.0 * SimConfig.AERO_TARGET_ZETA * sqrt(maxf(k_slope, 0.0) * safe_inertia)
		c_eff = maxf(c_phys, c_crit)

	var a_ang_damp: float = (-c_eff * angular_velocity_rad_s) / safe_inertia
	var max_damp_step: float = (absf(angular_velocity_rad_s) / safe_dt) * 0.85
	a_ang_damp = clampf(a_ang_damp, -max_damp_step, max_damp_step)

	var aero_ang_accel: float = clampf(
		(tau_restore / safe_inertia) + a_ang_damp,
		-SimConfig.AERO_MAX_ANG_ACCEL_RAD_S2,
		SimConfig.AERO_MAX_ANG_ACCEL_RAD_S2
	)

	# Stagnation convective heating proxy ~ sqrt(rho) * v^3
	var heat_flux_proxy: float = sqrt(rho) * speed * speed * speed
	var heating_ratio: float = 0.0
	if heat_flux_proxy > SimConfig.AERO_HEAT_FLUX_ONSET:
		heating_ratio = clampf(
			(heat_flux_proxy - SimConfig.AERO_HEAT_FLUX_ONSET) / maxf(SimConfig.AERO_HEAT_FLUX_MAX - SimConfig.AERO_HEAT_FLUX_ONSET, 1.0),
			0.0,
			1.5
		)

	return {
		"drag_accel_mps2": drag_accel,
		"drag_force_n": clamped_drag_accel * safe_mass,
		"aero_ang_accel_rad_s2": aero_ang_accel,
		"aoa_rad": aoa_rad,
		"dynamic_pressure_pa": q_pa,
		"mach": mach,
		"density_kg_m3": rho,
		"pressure_pa": float(atmo["pressure_pa"]),
		"heating_ratio": heating_ratio,
		"heat_flux_proxy": heat_flux_proxy,
	}
