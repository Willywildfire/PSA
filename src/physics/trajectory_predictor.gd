class_name TrajectoryPredictor
extends RefCounted
## Unified ballistic / orbital trajectory predictor (v0.03).
## Shares exact 64-bit GravitySystem, AtmosphereSystem, and CelestialBodyData terrain.
##  - Outside atmosphere (alt >= 50 km) with e < 1 & r_p > R + 50 km: exact Keplerian ellipse.
##  - Specific energy >= 0 (e >= 1): classifies ESCAPE and traces hyperbola branch.
##  - Atmospheric flight or intersecting periapsis: integrates forward with drag to
##    predict impact location, apoapsis, and flight classification (SUBORBITAL / ORBIT / ESCAPE).

enum TrajectoryType {
	LANDED,
	SUBORBITAL,
	ORBIT,
	ESCAPE,
}


static func type_to_catalan_label(traj_type: int) -> String:
	match traj_type:
		TrajectoryType.LANDED:
			return "EN SUPERFÍCIE"
		TrajectoryType.SUBORBITAL:
			return "SUBORBITAL"
		TrajectoryType.ORBIT:
			return "ÒRBITA"
		TrajectoryType.ESCAPE:
			return "ESCAPAMENT"
		_:
			return "INDETERMINAT"


static func compute_orbital_elements(
	position_m: Vec2D,
	velocity_mps: Vec2D,
	body: CelestialBodyData,
	bottom_offset_m: float = 0.0
) -> Dictionary:
	var r_vec: Vec2D = position_m.sub(body.position_m)
	var r_mag: float = maxf(r_vec.length(), 1.0)
	var v_sq: float = velocity_mps.length_squared()
	var mu: float = body.mu

	var specific_energy: float = 0.5 * v_sq - (mu / r_mag)
	var h: float = r_vec.x * velocity_mps.y - r_vec.y * velocity_mps.x

	# e_vec = (v x h_vec) / mu - r_hat  (in Godot 2D Y-down coords: v x (0,0,h) = (vy*h, -vx*h))
	var e_x: float = (velocity_mps.y * h) / mu - (r_vec.x / r_mag)
	var e_y: float = (-velocity_mps.x * h) / mu - (r_vec.y / r_mag)
	var e_vec: Vec2D = Vec2D.new(e_x, e_y)
	var ecc: float = e_vec.length()

	var p_m: float = (h * h) / mu
	var semi_major_m: float = INF
	var apoapsis_r_m: float = INF
	var periapsis_r_m: float = r_mag
	var period_s: float = INF

	if absf(specific_energy) > 1e-4:
		semi_major_m = -mu / (2.0 * specific_energy)

	if ecc < 0.999999 and specific_energy < -1e-4:
		periapsis_r_m = semi_major_m * (1.0 - ecc)
		apoapsis_r_m = semi_major_m * (1.0 + ecc)
		period_s = TAU * sqrt((semi_major_m * semi_major_m * semi_major_m) / mu)
	else:
		# Parabolic or hyperbolic
		periapsis_r_m = p_m / maxf(1.0 + ecc, 1e-6)
		apoapsis_r_m = INF
		period_s = INF

	var alt_ref: float = body.radius_m + bottom_offset_m
	var ap_alt_m: float = INF if is_inf(apoapsis_r_m) else (apoapsis_r_m - alt_ref)
	var pe_alt_m: float = periapsis_r_m - alt_ref

	# True anomaly & time to AP / PE
	var vr: float = r_vec.dot(velocity_mps) / r_mag
	var theta_pe: float = atan2(e_vec.x, -e_vec.y) if ecc > 1e-6 else body.get_angle_from_position(position_m)
	var nu: float = 0.0
	if ecc > 1e-6:
		var cos_nu: float = clampf(e_vec.dot(r_vec) / (ecc * r_mag), -1.0, 1.0)
		nu = acos(cos_nu)
		if vr < 0.0:
			nu = -nu

	var time_to_pe_s: float = INF
	var time_to_ap_s: float = INF
	if ecc < 0.999999 and not is_inf(semi_major_m) and semi_major_m > 0.0:
		var n: float = sqrt(mu / (semi_major_m * semi_major_m * semi_major_m))
		var e_anom: float = 2.0 * atan2(sqrt(maxf(1.0 - ecc, 0.0)) * sin(nu * 0.5), sqrt(1.0 + ecc) * cos(nu * 0.5))
		var m_anom: float = e_anom - ecc * sin(e_anom)
		if m_anom < 0.0:
			time_to_pe_s = -m_anom / n
		else:
			time_to_pe_s = (TAU - m_anom) / n
		if m_anom <= PI:
			time_to_ap_s = (PI - m_anom) / n
		else:
			time_to_ap_s = (3.0 * PI - m_anom) / n
	elif vr < 0.0 and ecc >= 0.999999:
		# Approaching hyperbolic periapsis
		time_to_pe_s = maxf(r_mag - periapsis_r_m, 0.0) / maxf(absf(vr), 1.0)

	var ap_world_m: Vec2D = null
	if not is_inf(apoapsis_r_m):
		var dir_orb: float = 1.0 if h >= 0.0 else -1.0
		ap_world_m = body.position_m.add(Vec2D.from_polar_north(apoapsis_r_m, theta_pe + dir_orb * PI))
	var pe_world_m: Vec2D = body.position_m.add(Vec2D.from_polar_north(maxf(periapsis_r_m, body.radius_m * 0.05), theta_pe))

	var escape_speed_mps: float = sqrt(2.0 * mu / r_mag)
	var traj_type: int = TrajectoryType.SUBORBITAL
	if specific_energy >= 0.0 or ecc >= 1.0:
		traj_type = TrajectoryType.ESCAPE
	elif pe_alt_m > SimConfig.TRAJ_MIN_SAFE_ORBIT_ALT_M:
		traj_type = TrajectoryType.ORBIT
	else:
		traj_type = TrajectoryType.SUBORBITAL

	return {
		"type": traj_type,
		"label": type_to_catalan_label(traj_type),
		"specific_energy": specific_energy,
		"angular_momentum": h,
		"eccentricity": ecc,
		"ecc_vec": e_vec,
		"semi_latus_m": p_m,
		"semi_major_m": semi_major_m,
		"apoapsis_r_m": apoapsis_r_m,
		"periapsis_r_m": periapsis_r_m,
		"apoapsis_alt_m": ap_alt_m,
		"periapsis_alt_m": pe_alt_m,
		"period_s": period_s,
		"time_to_ap_s": time_to_ap_s,
		"time_to_pe_s": time_to_pe_s,
		"escape_speed_mps": escape_speed_mps,
		"theta_pe": theta_pe,
		"true_anomaly": nu,
		"orbit_dir": 1.0 if h >= 0.0 else -1.0,
		"ap_world_m": ap_world_m,
		"pe_world_m": pe_world_m,
	}


static func predict(
	body_sim: SimBody,
	planet: CelestialBodyData,
	include_drag: bool = true
) -> Dictionary:
	if body_sim == null or planet == null:
		return {
			"type": TrajectoryType.LANDED,
			"label": type_to_catalan_label(TrajectoryType.LANDED),
			"points_m": [],
			"has_impact": false,
			"impact_pos_m": Vec2D.zero(),
			"impact_time_s": 0.0,
			"apoapsis_alt_m": 0.0,
			"periapsis_alt_m": 0.0,
			"ap_world_m": null,
			"pe_world_m": null,
			"eccentricity": 0.0,
			"period_s": INF,
			"time_to_ap_s": INF,
			"time_to_pe_s": INF,
			"escape_speed_mps": sqrt(2.0 * planet.mu / planet.radius_m),
			"is_closed": false,
		}

	if body_sim.is_grounded:
		return {
			"type": TrajectoryType.LANDED,
			"label": type_to_catalan_label(TrajectoryType.LANDED),
			"points_m": [],
			"has_impact": false,
			"impact_pos_m": body_sim.position_m.duplicate_vec(),
			"impact_time_s": 0.0,
			"apoapsis_alt_m": 0.0,
			"periapsis_alt_m": 0.0,
			"ap_world_m": null,
			"pe_world_m": null,
			"eccentricity": 0.0,
			"period_s": INF,
			"time_to_ap_s": INF,
			"time_to_pe_s": INF,
			"escape_speed_mps": sqrt(2.0 * planet.mu / maxf(body_sim.position_m.distance_to(planet.position_m), 1.0)),
			"is_closed": false,
		}

	var elems: Dictionary = compute_orbital_elements(body_sim.position_m, body_sim.velocity_mps, planet, body_sim.bottom_offset_m)
	var traj_type: int = int(elems["type"])
	var r0: float = body_sim.position_m.distance_to(planet.position_m)
	var alt0: float = r0 - planet.radius_m - body_sim.bottom_offset_m

	# Fast path: pure vacuum orbit or escape (no drag effects ahead on current branch)
	var pure_kepler: bool = (not include_drag) or (not body_sim.aero_enabled) or (alt0 >= planet.atmosphere_height_m and float(elems["periapsis_alt_m"]) > planet.atmosphere_height_m)
	if pure_kepler:
		var pts: Array[Vec2D] = _sample_kepler_points(body_sim.position_m, elems, planet, body_sim.bottom_offset_m)
		var has_imp: bool = false
		var imp_pos: Vec2D = Vec2D.zero()
		if traj_type == TrajectoryType.SUBORBITAL and not pts.is_empty():
			has_imp = true
			imp_pos = pts[pts.size() - 1]
		return {
			"type": traj_type,
			"label": elems["label"],
			"points_m": pts,
			"has_impact": has_imp,
			"impact_pos_m": imp_pos,
			"impact_time_s": INF,
			"apoapsis_alt_m": float(elems["apoapsis_alt_m"]),
			"periapsis_alt_m": float(elems["periapsis_alt_m"]),
			"ap_world_m": elems["ap_world_m"],
			"pe_world_m": elems["pe_world_m"],
			"eccentricity": float(elems["eccentricity"]),
			"period_s": float(elems["period_s"]),
			"time_to_ap_s": float(elems["time_to_ap_s"]),
			"time_to_pe_s": float(elems["time_to_pe_s"]),
			"escape_speed_mps": float(elems["escape_speed_mps"]),
			"is_closed": (traj_type == TrajectoryType.ORBIT),
		}

	# Numerical forward prediction inside atmosphere / suborbital reentry (ballistic, thrust=0)
	var pos: Vec2D = body_sim.position_m.duplicate_vec()
	var vel: Vec2D = body_sim.velocity_mps.duplicate_vec()
	var points: Array[Vec2D] = [pos.duplicate_vec()]
	var max_alt_seen: float = alt0
	var ap_world: Vec2D = pos.duplicate_vec()
	var prev_vr: float = pos.sub(planet.position_m).dot(vel)
	var has_impact: bool = false
	var impact_pos: Vec2D = Vec2D.zero()
	var impact_time: float = 0.0
	var t_accum: float = 0.0
	var mass_kg: float = maxf(body_sim.mass_kg, 1.0)
	var cda_ballistic: float = SimConfig.AERO_CD_FRONT * SimConfig.AERO_FRONT_AREA_M2

	var max_steps: int = SimConfig.TRAJ_MAX_ATMO_STEPS
	var step_idx: int = 0
	var exited_atmo_to_orbit: bool = false
	var exited_to_escape: bool = false
	var final_elems: Dictionary = elems

	while step_idx < max_steps and t_accum < SimConfig.TRAJ_SUBORBITAL_MAX_TIME_S:
		step_idx += 1
		var rel: Vec2D = pos.sub(planet.position_m)
		var r_mag: float = maxf(rel.length(), 1.0)
		var alt: float = r_mag - planet.radius_m - body_sim.bottom_offset_m
		var spd: float = vel.length()

		var dt: float = SimConfig.TRAJ_ATMO_STEP_DT_MIN_S
		if alt >= planet.atmosphere_height_m:
			dt = clampf(alt / maxf(spd, 20.0) * 0.12, 1.5, SimConfig.TRAJ_ATMO_STEP_DT_MAX_S)
		else:
			dt = clampf(120.0 / maxf(spd, 20.0), SimConfig.TRAJ_ATMO_STEP_DT_MIN_S, 2.0)

		var g0: Vec2D = GravitySystem.compute_acceleration_for_body(pos, planet)
		var d0: Vec2D = _compute_simple_drag(vel, alt, mass_kg, cda_ballistic, dt, planet)
		var a0: Vec2D = g0.add(d0)
		var v_half: Vec2D = vel.add(a0.mul(0.5 * dt))
		var p_next: Vec2D = pos.add(v_half.mul(dt))
		var alt_next: float = p_next.distance_to(planet.position_m) - planet.radius_m - body_sim.bottom_offset_m
		var g1: Vec2D = GravitySystem.compute_acceleration_for_body(p_next, planet)
		var d1: Vec2D = _compute_simple_drag(v_half, alt_next, mass_kg, cda_ballistic, dt, planet)
		var v_next: Vec2D = v_half.add(g1.add(d1).mul(0.5 * dt))

		var theta_n: float = planet.get_angle_from_position(p_next)
		var surf_r_n: float = planet.get_surface_radius_at_angle(theta_n) + body_sim.bottom_offset_m
		var clr_n: float = p_next.distance_to(planet.position_m) - surf_r_n

		if clr_n <= 0.0:
			var theta_p: float = planet.get_angle_from_position(pos)
			var surf_r_p: float = planet.get_surface_radius_at_angle(theta_p) + body_sim.bottom_offset_m
			var clr_p: float = pos.distance_to(planet.position_m) - surf_r_p
			var frac: float = clampf(clr_p / maxf(clr_p - clr_n, 1e-4), 0.0, 1.0)
			impact_pos = pos.lerp_to(p_next, frac)
			var imp_theta: float = planet.get_angle_from_position(impact_pos)
			impact_pos = planet.get_surface_point_m(imp_theta)
			impact_time = t_accum + dt * frac
			points.append(impact_pos)
			has_impact = true
			break

		var vr_next: float = p_next.sub(planet.position_m).dot(v_next)
		if alt_next > max_alt_seen:
			max_alt_seen = alt_next
			ap_world = p_next.duplicate_vec()

		pos = p_next
		vel = v_next
		t_accum += dt
		points.append(pos.duplicate_vec())

		# Once climbing cleanly past the atmosphere, hand off analytically to Kepler!
		if alt_next > planet.atmosphere_height_m + 500.0 and vr_next > 0.0:
			final_elems = compute_orbital_elements(pos, vel, planet, body_sim.bottom_offset_m)
			var post_type: int = int(final_elems["type"])
			if post_type == TrajectoryType.ESCAPE:
				exited_to_escape = true
				var esc_pts: Array[Vec2D] = _sample_kepler_points(pos, final_elems, planet, body_sim.bottom_offset_m)
				for i: int in range(1, esc_pts.size()):
					points.append(esc_pts[i])
				break
			elif post_type == TrajectoryType.ORBIT:
				exited_atmo_to_orbit = true
				var orb_pts: Array[Vec2D] = _sample_kepler_points(pos, final_elems, planet, body_sim.bottom_offset_m)
				for i: int in range(1, orb_pts.size()):
					points.append(orb_pts[i])
				break
			elif prev_vr > 0.0 and vr_next <= 0.0:
				# Reached apogee outside atmo
				pass
		prev_vr = vr_next

	var out_type: int = TrajectoryType.SUBORBITAL
	var out_ap_alt: float = max_alt_seen
	var out_pe_alt: float = float(final_elems["periapsis_alt_m"])
	var out_ap_world: Vec2D = ap_world
	var out_pe_world: Vec2D = final_elems["pe_world_m"]
	var is_closed: bool = false

	if exited_to_escape:
		out_type = TrajectoryType.ESCAPE
		out_ap_alt = INF
		out_ap_world = null
	elif exited_atmo_to_orbit:
		out_type = TrajectoryType.ORBIT
		out_ap_alt = float(final_elems["apoapsis_alt_m"])
		out_ap_world = final_elems["ap_world_m"]
		is_closed = true
	else:
		# If numerical branch ran out of steps while still climbing high above atmosphere, append analytic descent
		if not has_impact:
			var tail_elems: Dictionary = compute_orbital_elements(pos, vel, planet, body_sim.bottom_offset_m)
			final_elems = tail_elems
			if int(tail_elems["type"]) == TrajectoryType.ESCAPE:
				out_type = TrajectoryType.ESCAPE
				out_ap_alt = INF
				out_ap_world = null
			elif int(tail_elems["type"]) == TrajectoryType.ORBIT:
				out_type = TrajectoryType.ORBIT
				out_ap_alt = float(tail_elems["apoapsis_alt_m"])
				out_ap_world = tail_elems["ap_world_m"]
				is_closed = true
			else:
				var tail_pts: Array[Vec2D] = _sample_kepler_points(pos, tail_elems, planet, body_sim.bottom_offset_m)
				for i: int in range(1, tail_pts.size()):
					points.append(tail_pts[i])
				if not tail_pts.is_empty():
					impact_pos = tail_pts[tail_pts.size() - 1]
					has_impact = true
				out_ap_alt = maxf(max_alt_seen, float(tail_elems["apoapsis_alt_m"]))
				if float(tail_elems["apoapsis_alt_m"]) >= max_alt_seen and tail_elems["ap_world_m"] != null:
					out_ap_world = tail_elems["ap_world_m"]

	return {
		"type": out_type,
		"label": type_to_catalan_label(out_type),
		"points_m": points,
		"has_impact": has_impact,
		"impact_pos_m": impact_pos,
		"impact_time_s": impact_time,
		"apoapsis_alt_m": out_ap_alt,
		"periapsis_alt_m": out_pe_alt,
		"ap_world_m": out_ap_world,
		"pe_world_m": out_pe_world,
		"eccentricity": float(final_elems["eccentricity"]),
		"period_s": float(final_elems["period_s"]),
		"time_to_ap_s": float(final_elems["time_to_ap_s"]),
		"time_to_pe_s": float(final_elems["time_to_pe_s"]),
		"escape_speed_mps": float(elems["escape_speed_mps"]),
		"is_closed": is_closed,
	}


static func _compute_simple_drag(
	vel: Vec2D,
	alt_m: float,
	mass_kg: float,
	cda: float,
	dt_s: float,
	planet: CelestialBodyData
) -> Vec2D:
	var spd: float = vel.length()
	if spd <= 1e-4 or alt_m >= planet.atmosphere_height_m:
		return Vec2D.zero()
	var rho: float = AtmosphereSystem.get_density_kg_m3(alt_m, planet)
	if rho <= 1e-10:
		return Vec2D.zero()
	var drag_a: float = (0.5 * rho * spd * spd * cda) / maxf(mass_kg, 1.0)
	drag_a = minf(drag_a, (spd / maxf(dt_s, 1e-4)) * SimConfig.AERO_MAX_DRAG_VEL_FRAC)
	return vel.mul(-drag_a / spd)


static func _sample_kepler_points(
	start_pos_m: Vec2D,
	elems: Dictionary,
	planet: CelestialBodyData,
	bottom_offset_m: float
) -> Array[Vec2D]:
	var pts: Array[Vec2D] = []
	var ecc: float = float(elems["eccentricity"])
	var p_m: float = float(elems["semi_latus_m"])
	var theta_pe: float = float(elems["theta_pe"])
	var nu0: float = float(elems["true_anomaly"])
	var dir_orb: float = float(elems["orbit_dir"])
	var traj_type: int = int(elems["type"])
	var samples: int = SimConfig.TRAJ_ORBIT_SAMPLES

	if p_m < 1.0:
		# Near-radial vertical trajectory fallback (zero angular momentum)
		pts.append(start_pos_m.duplicate_vec())
		if elems["ap_world_m"] != null:
			pts.append(elems["ap_world_m"])
		var theta_vert: float = planet.get_angle_from_position(start_pos_m)
		pts.append(planet.get_surface_point_m(theta_vert))
		return pts

	if traj_type == TrajectoryType.ORBIT and ecc < 0.9999:
		for i: int in range(samples + 1):
			var nu: float = nu0 + (TAU * float(i) / float(samples))
			var r: float = p_m / maxf(1.0 + ecc * cos(nu), 1e-6)
			pts.append(planet.position_m.add(Vec2D.from_polar_north(r, theta_pe + dir_orb * nu)))
		return pts

	if traj_type == TrajectoryType.ESCAPE:
		var max_nu: float = PI - 0.12
		if ecc > 1.0001:
			max_nu = acos(clampf(-1.0 / ecc, -0.9999, 0.9999)) - 0.08
		var span: float = maxf(max_nu - nu0, 0.1)
		pts.append(start_pos_m.duplicate_vec())
		for i: int in range(1, samples + 1):
			var nu: float = nu0 + span * (float(i) / float(samples))
			var denom: float = 1.0 + ecc * cos(nu)
			if denom <= 0.03:
				break
			var r: float = p_m / denom
			if r > planet.radius_m * 14.0:
				break
			if r < planet.radius_m + bottom_offset_m:
				var th_hit: float = theta_pe + dir_orb * nu
				pts.append(planet.get_surface_point_m(th_hit))
				break
			pts.append(planet.position_m.add(Vec2D.from_polar_north(r, theta_pe + dir_orb * nu)))
		return pts

	# Suborbital arc: march forward in true anomaly until hitting planet surface
	pts.append(start_pos_m.duplicate_vec())
	var prev_pt: Vec2D = start_pos_m.duplicate_vec()
	var prev_clr: float = start_pos_m.distance_to(planet.position_m) - (planet.get_surface_radius_at_angle(planet.get_angle_from_position(start_pos_m)) + bottom_offset_m)
	var max_step_nu: float = TAU / float(samples)
	for i: int in range(1, samples + 1):
		var nu: float = nu0 + float(i) * max_step_nu
		var denom: float = 1.0 + ecc * cos(nu)
		if denom <= 0.02:
			break
		var r: float = p_m / denom
		var th: float = theta_pe + dir_orb * nu
		var pt: Vec2D = planet.position_m.add(Vec2D.from_polar_north(r, th))
		var surf_r: float = planet.get_surface_radius_at_angle(th) + bottom_offset_m
		var clr: float = r - surf_r
		if clr <= 0.0:
			var frac: float = clampf(prev_clr / maxf(prev_clr - clr, 1e-4), 0.0, 1.0)
			var hit_approx: Vec2D = prev_pt.lerp_to(pt, frac)
			pts.append(planet.get_surface_point_m(planet.get_angle_from_position(hit_approx)))
			break
		pts.append(pt)
		prev_pt = pt
		prev_clr = clr
	return pts
