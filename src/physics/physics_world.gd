class_name PhysicsWorld
extends Node
## Fixed-timestep, 64-bit central-gravity physics world with adaptive substepping,
## variable-mass propulsion, atmospheric drag & weathercock stability, SAS damping,
## and binary-search CCD against terrain (v0.03).
## Uses symplectic Velocity Verlet integration for orbital energy conservation.

signal body_impacted(sim_body: SimBody, impact_speed_mps: float, contact_pos_m: Vec2D)
signal fuel_exhausted(sim_body: SimBody)
signal simulation_stepped(sim_time_s: float)

var celestial_bodies: Array[CelestialBodyData] = []
var sim_bodies: Array[SimBody] = []
var paused: bool = false
var simulation_time_s: float = 0.0
var last_step_dt_s: float = SimConfig.FIXED_PHYSICS_DT
var time_warp: TimeWarp


func _init() -> void:
	time_warp = TimeWarp.new(self)


func add_celestial_body(body: CelestialBodyData) -> void:
	if not celestial_bodies.has(body):
		celestial_bodies.append(body)


func get_primary_planet() -> CelestialBodyData:
	if celestial_bodies.is_empty():
		return null
	return celestial_bodies[0]


func register_body(body: SimBody) -> void:
	if not sim_bodies.has(body):
		sim_bodies.append(body)
		_refresh_body_static_telemetry(body)


func unregister_body(body: SimBody) -> void:
	sim_bodies.erase(body)


func _physics_process(delta: float) -> void:
	# The only automatic caller of step(): the time manager decides how many fixed steps run.
	time_warp.tick(delta)


func step(dt: float) -> void:
	if dt <= 0.0 or celestial_bodies.is_empty():
		return

	last_step_dt_s = dt
	simulation_time_s += dt
	for body: SimBody in sim_bodies:
		if not body.active:
			continue
		_integrate_body(body, dt)

	simulation_stepped.emit(simulation_time_s)


func refresh_body_gravity(body: SimBody) -> void:
	_refresh_body_static_telemetry(body)


func _get_altitude_above_body(pos_m: Vec2D, body: SimBody, planet: CelestialBodyData) -> float:
	return pos_m.distance_to(planet.position_m) - planet.radius_m - body.bottom_offset_m


func _refresh_body_static_telemetry(body: SimBody) -> void:
	if celestial_bodies.is_empty():
		return
	var dominant: CelestialBodyData = GravitySystem.get_dominant_body(body.position_m, celestial_bodies)
	if dominant == null:
		return
	body.gravity_accel_mps2 = GravitySystem.compute_total_acceleration(body.position_m, celestial_bodies)
	if body.align_to_radial_up:
		body.rotation_rad = dominant.get_angle_from_position(body.position_m)
	var alt_m: float = _get_altitude_above_body(body.position_m, body, dominant)
	body.atmo_density_kg_m3 = AtmosphereSystem.get_density_kg_m3(alt_m, dominant)
	body.atmo_pressure_pa = AtmosphereSystem.get_pressure_pa(alt_m, dominant)
	if body.propulsion_enabled:
		body.sync_mass_properties()
		var eng: Dictionary = PropulsionSystem.compute_engine_performance(
			body.atmo_pressure_pa,
			body.throttle,
			body.fuel_mass_kg,
			body.thrust_sl_n,
			body.thrust_vac_n,
			body.isp_sl_s,
			body.isp_vac_s
		)
		body.current_thrust_n = float(eng["thrust_n"])
		body.current_isp_s = float(eng["isp_s"])
		body.current_mass_flow_kg_s = float(eng["mass_flow_kg_s"])
		body.thrust_accel_mag_mps2 = body.current_thrust_n / maxf(body.mass_kg, 1.0)
	if body.auto_update_thrust_vector or body.propulsion_enabled:
		body.sync_thrust_vector()


func _integrate_body(body: SimBody, dt: float) -> void:
	var dominant: CelestialBodyData = GravitySystem.get_dominant_body(body.position_m, celestial_bodies)
	if dominant == null:
		return

	var accel_now: Vec2D = GravitySystem.compute_total_acceleration(body.position_m, celestial_bodies)
	body.gravity_accel_mps2 = accel_now
	var alt_now: float = _get_altitude_above_body(body.position_m, body, dominant)
	body.atmo_density_kg_m3 = AtmosphereSystem.get_density_kg_m3(alt_now, dominant)
	body.atmo_pressure_pa = AtmosphereSystem.get_pressure_pa(alt_now, dominant)

	if body.propulsion_enabled:
		body.sync_mass_properties()
		var eng_now: Dictionary = PropulsionSystem.compute_engine_performance(
			body.atmo_pressure_pa,
			body.throttle,
			body.fuel_mass_kg,
			body.thrust_sl_n,
			body.thrust_vac_n,
			body.isp_sl_s,
			body.isp_vac_s
		)
		body.current_thrust_n = float(eng_now["thrust_n"])
		body.current_isp_s = float(eng_now["isp_s"])
		body.current_mass_flow_kg_s = float(eng_now["mass_flow_kg_s"])
		body.thrust_accel_mag_mps2 = body.current_thrust_n / maxf(body.mass_kg, 1.0)
		body.sync_thrust_vector()
	elif body.auto_update_thrust_vector:
		body.sync_thrust_vector()

	if body.is_grounded and body.grounded_body != null:
		body.angular_velocity_rad_s = 0.0
		body.angular_accel_rad_s2 = 0.0
		body.drag_accel_mps2 = Vec2D.zero()
		body.drag_force_n = 0.0
		body.dynamic_pressure_pa = 0.0
		body.mach_number = 0.0
		body.aero_heating_ratio = 0.0
		var g_body: CelestialBodyData = body.grounded_body
		var theta: float = g_body.get_angle_from_position(body.position_m)
		var radial_up: Vec2D = g_body.get_radial_up_at_angle(theta)
		var net_radial_accel: float = accel_now.add(body.external_accel_mps2).dot(radial_up)
		if net_radial_accel <= 0.0:
			# Real engines still burn fuel while resting at TWR < 1.0 on the launchpad
			if body.propulsion_enabled and body.current_mass_flow_kg_s > 0.0:
				_consume_fuel(body, body.current_mass_flow_kg_s * dt)
			var surf_r: float = g_body.get_surface_radius_at_angle(theta)
			body.position_m = g_body.position_m.add(Vec2D.from_polar_north(surf_r + body.bottom_offset_m, theta))
			body.velocity_mps = Vec2D.zero()
			if body.align_to_radial_up:
				body.rotation_rad = theta
			return
		else:
			body.is_grounded = false
			body.grounded_body = null

	var speed: float = body.velocity_mps.length()
	var dist_to_surface: float = body.position_m.distance_to(dominant.position_m) - dominant.radius_m - body.bottom_offset_m
	var substeps: int = 1
	if dist_to_surface < maxf(speed * dt * 2.5, 500.0):
		var needed: int = int(ceil((speed * dt) / SimConfig.MAX_SUBSTEP_DISPLACEMENT_M))
		substeps = clampi(needed, 1, SimConfig.MAX_SUBSTEPS_PER_TICK)
	if dt > SimConfig.FIXED_PHYSICS_DT * 1.25:
		var dt_substeps: int = clampi(int(ceil(dt / SimConfig.FIXED_PHYSICS_DT)), 1, SimConfig.MAX_SUBSTEPS_PER_TICK)
		substeps = maxi(substeps, dt_substeps)

	var sub_dt: float = dt / float(substeps)

	for _i: int in range(substeps):
		if body.is_grounded:
			break
		_step_verlet_substep(body, sub_dt)


func _consume_fuel(body: SimBody, burn_kg: float) -> void:
	if burn_kg <= 0.0:
		return
	var had_fuel: bool = body.fuel_mass_kg > 1e-6
	body.fuel_mass_kg = maxf(body.fuel_mass_kg - burn_kg, 0.0)
	body.sync_mass_properties()
	if had_fuel and body.fuel_mass_kg <= 1e-6 and not body.fuel_depleted:
		body.fuel_depleted = true
		body.current_thrust_n = 0.0
		body.current_mass_flow_kg_s = 0.0
		body.thrust_accel_mag_mps2 = 0.0
		body.external_accel_mps2 = Vec2D.zero()
		fuel_exhausted.emit(body)


func _integrate_angular_substep(body: SimBody, h_dt: float, aero_ang_accel: float = 0.0) -> void:
	if body.align_to_radial_up or body.is_grounded:
		body.angular_velocity_rad_s = 0.0
		body.angular_accel_rad_s2 = 0.0
		return

	var inertia: float = maxf(body.moment_of_inertia_factor, 0.05)
	var cmd: float = clampf(body.torque_input, -1.0, 1.0)
	var ang_accel: float = aero_ang_accel

	if absf(cmd) > 0.01:
		ang_accel += (cmd * body.angular_control_accel_rad_s2) / inertia
		var new_omega: float = body.angular_velocity_rad_s + ang_accel * h_dt
		new_omega = clampf(new_omega, -body.max_angular_velocity_rad_s, body.max_angular_velocity_rad_s)
		var avg_omega: float = 0.5 * (body.angular_velocity_rad_s + new_omega)
		body.rotation_rad = wrapf(body.rotation_rad + avg_omega * h_dt, -PI, PI)
		body.angular_velocity_rad_s = new_omega
		body.angular_accel_rad_s2 = ang_accel
	elif body.sas_enabled:
		var omega: float = body.angular_velocity_rad_s + aero_ang_accel * h_dt
		if absf(omega) <= SimConfig.ROCKET_SAS_STOP_EPSILON and absf(aero_ang_accel) <= 0.05:
			body.angular_velocity_rad_s = 0.0
			body.angular_accel_rad_s2 = aero_ang_accel
		else:
			var damping_accel: float = body.sas_damping_rad_s2 / inertia
			var delta_w: float = damping_accel * h_dt
			if absf(omega) <= delta_w:
				body.rotation_rad = wrapf(body.rotation_rad + 0.5 * omega * (absf(omega) / damping_accel), -PI, PI)
				body.angular_velocity_rad_s = 0.0
				body.angular_accel_rad_s2 = aero_ang_accel
			else:
				var sign_w: float = -1.0 if omega > 0.0 else 1.0
				ang_accel = aero_ang_accel + sign_w * damping_accel
				var new_omega: float = clampf(
					body.angular_velocity_rad_s + ang_accel * h_dt,
					-body.max_angular_velocity_rad_s,
					body.max_angular_velocity_rad_s
				)
				body.rotation_rad = wrapf(body.rotation_rad + 0.5 * (body.angular_velocity_rad_s + new_omega) * h_dt, -PI, PI)
				body.angular_velocity_rad_s = new_omega
				body.angular_accel_rad_s2 = ang_accel
	else:
		var new_omega: float = body.angular_velocity_rad_s + aero_ang_accel * h_dt
		new_omega = clampf(new_omega, -body.max_angular_velocity_rad_s * 3.0, body.max_angular_velocity_rad_s * 3.0)
		var avg_omega: float = 0.5 * (body.angular_velocity_rad_s + new_omega)
		body.rotation_rad = wrapf(body.rotation_rad + avg_omega * h_dt, -PI, PI)
		body.angular_velocity_rad_s = new_omega
		body.angular_accel_rad_s2 = aero_ang_accel


func _step_verlet_substep(body: SimBody, h_dt: float) -> void:
	var dominant0: CelestialBodyData = GravitySystem.get_dominant_body(body.position_m, celestial_bodies)
	var alt0: float = _get_altitude_above_body(body.position_m, body, dominant0) if dominant0 != null else 0.0
	var p0_pa: float = AtmosphereSystem.get_pressure_pa(alt0, dominant0)
	var rho0: float = AtmosphereSystem.get_density_kg_m3(alt0, dominant0)
	body.atmo_pressure_pa = p0_pa
	body.atmo_density_kg_m3 = rho0

	# --- Start-of-step propulsion ---
	var mdot0: float = 0.0
	var thrust_a0_mag: float = 0.0
	if body.propulsion_enabled:
		var eng0: Dictionary = PropulsionSystem.compute_engine_performance(
			p0_pa, body.throttle, body.fuel_mass_kg,
			body.thrust_sl_n, body.thrust_vac_n, body.isp_sl_s, body.isp_vac_s
		)
		body.current_thrust_n = float(eng0["thrust_n"])
		body.current_isp_s = float(eng0["isp_s"])
		mdot0 = float(eng0["mass_flow_kg_s"])
		body.current_mass_flow_kg_s = mdot0
		thrust_a0_mag = body.current_thrust_n / maxf(body.mass_kg, 1.0)
		body.thrust_accel_mag_mps2 = thrust_a0_mag
		body.sync_thrust_vector()
	elif body.auto_update_thrust_vector:
		body.sync_thrust_vector()

	# --- Start-of-step aerodynamics ---
	var drag0: Vec2D = Vec2D.zero()
	var aero_ang_accel: float = 0.0
	if body.aero_enabled:
		var aero0: Dictionary = AerodynamicsSystem.compute_aero_state(
			body.velocity_mps,
			body.rotation_rad,
			body.angular_velocity_rad_s,
			alt0,
			body.mass_kg,
			body.static_margin_m,
			body.cn_total,
			body.moment_of_inertia_kg_m2,
			h_dt,
			dominant0,
			body.aero_cd_multiplier
		)
		drag0 = aero0["drag_accel_mps2"]
		aero_ang_accel = float(aero0["aero_ang_accel_rad_s2"])
		body.drag_accel_mps2 = drag0
		body.drag_force_n = float(aero0["drag_force_n"])
		body.dynamic_pressure_pa = float(aero0["dynamic_pressure_pa"])
		body.mach_number = float(aero0["mach"])
		body.aoa_rad = float(aero0["aoa_rad"])
		body.aero_heating_ratio = float(aero0["heating_ratio"])
		if body.dynamic_pressure_pa > body.max_q_pa:
			body.max_q_pa = body.dynamic_pressure_pa
		if body.mach_number > body.max_mach:
			body.max_mach = body.mach_number
		if body.aero_heating_ratio > body.max_heating_ratio:
			body.max_heating_ratio = body.aero_heating_ratio
	else:
		body.drag_accel_mps2 = Vec2D.zero()
		body.drag_force_n = 0.0
		body.dynamic_pressure_pa = 0.0
		body.mach_number = 0.0
		body.aero_heating_ratio = 0.0

	var g0: Vec2D = GravitySystem.compute_total_acceleration(body.position_m, celestial_bodies)
	var a0: Vec2D = g0.add(body.external_accel_mps2).add(drag0)
	var v_half: Vec2D = body.velocity_mps.add(a0.mul(0.5 * h_dt))
	var pos0: Vec2D = body.position_m
	var pos1: Vec2D = pos0.add(v_half.mul(h_dt))

	# Rotational integration (combines player command + SAS + weathercock aero torque)
	_integrate_angular_substep(body, h_dt, aero_ang_accel)

	# Accumulate propulsion telemetry (during active burn)
	if body.propulsion_enabled and thrust_a0_mag > 0.0:
		body.dv_delivered_mps += thrust_a0_mag * h_dt
		body.dv_gravity_loss_mps += g0.length() * h_dt
		body.dv_drag_loss_mps += drag0.length() * h_dt

	# Burn propellant before CCD check
	if body.propulsion_enabled and mdot0 > 0.0:
		_consume_fuel(body, mdot0 * h_dt)

	# Continuous Collision Detection (binary search)
	for planet: CelestialBodyData in celestial_bodies:
		var theta1: float = planet.get_angle_from_position(pos1)
		var clearance1: float = pos1.distance_to(planet.position_m) - body.bottom_offset_m - planet.get_surface_radius_at_angle(theta1)

		if clearance1 <= 0.0:
			var t_lo: float = 0.0
			var t_hi: float = h_dt
			for _iter: int in range(SimConfig.CCD_BINARY_SEARCH_ITERS):
				var t_mid: float = 0.5 * (t_lo + t_hi)
				var p_mid: Vec2D = pos0.add(body.velocity_mps.mul(t_mid)).add(a0.mul(0.5 * t_mid * t_mid))
				var th_mid: float = planet.get_angle_from_position(p_mid)
				var clr_mid: float = p_mid.distance_to(planet.position_m) - body.bottom_offset_m - planet.get_surface_radius_at_angle(th_mid)
				if clr_mid > 0.0:
					t_lo = t_mid
				else:
					t_hi = t_mid

			var t_hit: float = t_lo
			var p_hit: Vec2D = pos0.add(body.velocity_mps.mul(t_hit)).add(a0.mul(0.5 * t_hit * t_hit))
			var v_hit: Vec2D = body.velocity_mps.add(a0.mul(t_hit))
			var hit_theta: float = planet.get_angle_from_position(p_hit)
			var surf_r: float = planet.get_surface_radius_at_angle(hit_theta)

			var contact_center: Vec2D = planet.position_m.add(Vec2D.from_polar_north(surf_r + body.bottom_offset_m, hit_theta))
			var contact_surface: Vec2D = planet.position_m.add(Vec2D.from_polar_north(surf_r, hit_theta))
			var normal: Vec2D = planet.get_surface_normal_at_angle(hit_theta)

			var v_normal: float = v_hit.dot(normal)
			var impact_normal_speed: float = maxf(-v_normal, 0.0)
			var hit_speed_total: float = v_hit.length()
			var tilt_deg: float = absf(rad_to_deg(wrapf(body.rotation_rad - hit_theta, -PI, PI)))

			body.position_m = contact_center
			if body.align_to_radial_up:
				body.rotation_rad = hit_theta
			body.angular_velocity_rad_s = 0.0
			body.angular_accel_rad_s2 = 0.0
			body.fall_time_s += t_hit

			if hit_speed_total > body.max_speed_mps:
				body.max_speed_mps = hit_speed_total

			if impact_normal_speed > 0.35 or (hit_speed_total > 0.35 and v_normal <= 0.0):
				if body.last_impact_speed_mps <= 0.0:
					body.last_impact_speed_mps = hit_speed_total
				body.last_impact_total_speed_mps = hit_speed_total
				body.last_impact_normal_speed_mps = impact_normal_speed
				body.last_impact_tilt_deg = tilt_deg
				body_impacted.emit(body, hit_speed_total, contact_surface)

			var rebound_speed: float = minf(impact_normal_speed * body.restitution, SimConfig.PROBE_MAX_REBOUND_MPS)
			var tangent_vel: Vec2D = v_hit.sub(normal.mul(v_normal)).mul(1.0 - body.surface_friction)

			if rebound_speed < SimConfig.GROUND_SETTLE_SPEED_MPS and tangent_vel.length() < 0.25:
				body.velocity_mps = Vec2D.zero()
				body.is_grounded = true
				body.grounded_body = planet
			else:
				body.velocity_mps = tangent_vel.add(normal.mul(rebound_speed))
				body.is_grounded = false

			body.gravity_accel_mps2 = GravitySystem.compute_total_acceleration(body.position_m, celestial_bodies)
			return

	# --- End-of-step Velocity Verlet acceleration ---
	var dominant1: CelestialBodyData = GravitySystem.get_dominant_body(pos1, celestial_bodies)
	var alt1: float = _get_altitude_above_body(pos1, body, dominant1) if dominant1 != null else 0.0
	var p1_pa: float = AtmosphereSystem.get_pressure_pa(alt1, dominant1)
	var rho1: float = AtmosphereSystem.get_density_kg_m3(alt1, dominant1)

	if body.propulsion_enabled:
		var eng1: Dictionary = PropulsionSystem.compute_engine_performance(
			p1_pa, body.throttle, body.fuel_mass_kg,
			body.thrust_sl_n, body.thrust_vac_n, body.isp_sl_s, body.isp_vac_s
		)
		body.current_thrust_n = float(eng1["thrust_n"])
		body.current_isp_s = float(eng1["isp_s"])
		body.current_mass_flow_kg_s = float(eng1["mass_flow_kg_s"])
		body.thrust_accel_mag_mps2 = body.current_thrust_n / maxf(body.mass_kg, 1.0)
		body.sync_thrust_vector()
	elif body.auto_update_thrust_vector:
		body.sync_thrust_vector()

	var drag1: Vec2D = Vec2D.zero()
	if body.aero_enabled:
		var aero1: Dictionary = AerodynamicsSystem.compute_aero_state(
			v_half,
			body.rotation_rad,
			body.angular_velocity_rad_s,
			alt1,
			body.mass_kg,
			body.static_margin_m,
			body.cn_total,
			body.moment_of_inertia_kg_m2,
			h_dt,
			dominant1,
			body.aero_cd_multiplier
		)
		drag1 = aero1["drag_accel_mps2"]

	var g1: Vec2D = GravitySystem.compute_total_acceleration(pos1, celestial_bodies)
	var a1: Vec2D = g1.add(body.external_accel_mps2).add(drag1)
	var v1: Vec2D = v_half.add(a1.mul(0.5 * h_dt))

	body.position_m = pos1
	body.velocity_mps = v1
	body.gravity_accel_mps2 = g1
	body.atmo_pressure_pa = p1_pa
	body.atmo_density_kg_m3 = rho1
	body.fall_time_s += h_dt

	var spd: float = v1.length()
	if spd > body.max_speed_mps:
		body.max_speed_mps = spd

	if body.align_to_radial_up and dominant1 != null:
		body.rotation_rad = dominant1.get_angle_from_position(pos1)
