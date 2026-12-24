class_name PenguinRocket
extends Node2D
## PENGUIN-1 — Functional rocket for Penguin Space Agency (v0.03).
## Integrates variable-mass propulsion, fuel depletion, altitude-compensated Isp/thrust,
## atmospheric drag, CoM/CoP weathercock stability, aerodynamic heating, and trajectory prediction.

enum FlightState {
	PRELAUNCH,
	COUNTDOWN,
	FLIGHT,
	LANDED_SAFE,
	LANDED_DAMAGED,
	DESTROYED,
}

enum ImpactOutcome {
	NONE,
	SAFE_LANDING,
	DAMAGED_LANDING,
	DESTROYED,
}

signal state_changed(new_state: int)
signal countdown_tick(label_text: String, remaining_s: float)
signal liftoff_triggered()
signal flight_ended(report: Dictionary)
signal throttle_changed(throttle: float)
signal sas_changed(enabled: bool)
signal fuel_exhausted_triggered()
signal fins_changed(enabled: bool)
signal aero_changed(enabled: bool)

const TEX_CAPSULE: Texture2D = preload("res://assets/svg/penguin1_capsule.svg")
const TEX_TANK: Texture2D = preload("res://assets/svg/penguin1_tank.svg")
const TEX_FINS: Texture2D = preload("res://assets/svg/penguin1_fins.svg")
const TEX_ENGINE: Texture2D = preload("res://assets/svg/penguin1_engine.svg")
const TEX_BEACON: Texture2D = preload("res://assets/svg/beacon_icon.svg")

const MAX_TRAIL_POINTS: int = 500
const TRAJ_UPDATE_INTERVAL_S: float = 0.08

var sim_body: SimBody = null
var physics_world: PhysicsWorld = null
var planet: CelestialBodyData = null
var origin: FloatingOrigin = null

var visual_root: Node2D = null
var capsule_node: RocketPartVisual = null
var tank_node: RocketPartVisual = null
var fins_node: RocketPartVisual = null
var engine_node: RocketPartVisual = null
var effects_node: RocketEffects = null

var flight_state: int = FlightState.PRELAUNCH
var impact_outcome: int = ImpactOutcome.NONE
var max_thrust_n: float = SimConfig.ROCKET_THRUST_SL_N
var throttle: float = 0.0
var countdown_remaining_s: float = 0.0
var _last_countdown_display: String = ""
var _ignition_banner_timer: float = 0.0

var has_fins_installed: bool = true
var aero_enabled: bool = true
var propulsion_enabled: bool = true
var show_debug_vectors: bool = false

var flight_time_s: float = 0.0
var max_altitude_m: float = 0.0
var max_speed_mps: float = 0.0
var distance_traveled_m: float = 0.0
var impact_speed_mps: float = 0.0
var impact_tilt_deg: float = 0.0
var max_q_altitude_m: float = 0.0
var fuel_depleted_notified: bool = false

var last_trajectory: Dictionary = {}
var flight_trail_m: Array[Vec2D] = []

var _prev_pos_m: Vec2D = Vec2D.zero()
var _last_trail_pos_m: Vec2D = Vec2D.zero()
var _has_lifted_off: bool = false
var _anim_time: float = 0.0
var _traj_accum: float = 0.0
var _prev_max_q: float = 0.0


static func classify_impact(total_speed_mps: float, tilt_deg: float) -> int:
	var spd: float = maxf(total_speed_mps, 0.0)
	var abs_tilt: float = absf(tilt_deg)
	if spd > SimConfig.IMPACT_DAMAGE_MAX_SPEED_MPS:
		return ImpactOutcome.DESTROYED
	if abs_tilt > SimConfig.IMPACT_SEVERE_TILT_DEG and spd >= 4.0:
		return ImpactOutcome.DESTROYED
	if spd < SimConfig.IMPACT_SAFE_MAX_SPEED_MPS and abs_tilt <= SimConfig.IMPACT_SAFE_MAX_TILT_DEG:
		return ImpactOutcome.SAFE_LANDING
	return ImpactOutcome.DAMAGED_LANDING


static func outcome_to_catalan_label(outcome: int) -> String:
	match outcome:
		ImpactOutcome.SAFE_LANDING:
			return "ATERRATGE SEGUR"
		ImpactOutcome.DAMAGED_LANDING:
			return "ATERRATGE AMB DANYS"
		ImpactOutcome.DESTROYED:
			return "COET DESTRUÏT"
		_:
			return "EN VOL"


func setup(p_world: PhysicsWorld, p_planet: CelestialBodyData, p_origin: FloatingOrigin) -> void:
	physics_world = p_world
	planet = p_planet
	origin = p_origin

	_ensure_modular_nodes()
	if effects_node != null:
		effects_node.setup(planet, origin)

	sim_body = SimBody.new(&"penguin_1")
	sim_body.dry_mass_kg = SimConfig.ROCKET_DRY_MASS_KG
	sim_body.max_fuel_mass_kg = SimConfig.ROCKET_FUEL_MASS_KG
	sim_body.fuel_mass_kg = SimConfig.ROCKET_FUEL_MASS_KG
	sim_body.mass_kg = SimConfig.ROCKET_MASS_KG
	sim_body.bottom_offset_m = SimConfig.ROCKET_BOTTOM_OFFSET_M
	sim_body.restitution = SimConfig.ROCKET_RESTITUTION
	sim_body.surface_friction = SimConfig.ROCKET_SURFACE_FRICTION
	sim_body.align_to_radial_up = false
	sim_body.auto_update_thrust_vector = true
	sim_body.propulsion_enabled = propulsion_enabled
	sim_body.aero_enabled = aero_enabled
	sim_body.has_fins = has_fins_installed
	sim_body.thrust_sl_n = SimConfig.ROCKET_THRUST_SL_N
	sim_body.thrust_vac_n = SimConfig.ROCKET_THRUST_VAC_N
	sim_body.isp_sl_s = SimConfig.ROCKET_ISP_SL_S
	sim_body.isp_vac_s = SimConfig.ROCKET_ISP_VAC_S
	sim_body.angular_control_accel_rad_s2 = SimConfig.ROCKET_ANGULAR_ACCEL_RAD_S2
	sim_body.max_angular_velocity_rad_s = SimConfig.ROCKET_MAX_ANGULAR_VEL_RAD_S
	sim_body.moment_of_inertia_factor = SimConfig.ROCKET_INERTIA_FACTOR
	sim_body.sas_damping_rad_s2 = SimConfig.ROCKET_SAS_DAMPING_RAD_S2
	sim_body.sas_enabled = true
	sim_body.sync_mass_properties()

	physics_world.register_body(sim_body)
	if not physics_world.body_impacted.is_connected(_on_body_impacted):
		physics_world.body_impacted.connect(_on_body_impacted)
	if not physics_world.fuel_exhausted.is_connected(_on_fuel_exhausted):
		physics_world.fuel_exhausted.connect(_on_fuel_exhausted)
	if not physics_world.simulation_stepped.is_connected(_on_simulation_stepped):
		physics_world.simulation_stepped.connect(_on_simulation_stepped)

	reset_to_launchpad()


func _ensure_modular_nodes() -> void:
	visual_root = get_node_or_null("VisualRoot") as Node2D
	if visual_root == null:
		visual_root = Node2D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)

	fins_node = visual_root.get_node_or_null("FinsComponent") as RocketPartVisual
	if fins_node == null:
		fins_node = RocketPartVisual.new()
		fins_node.name = "FinsComponent"
		visual_root.add_child(fins_node)
	fins_node.configure(&"fins", TEX_FINS, Vector2(0.0, 2.25), Vector2(5.0, 3.7))

	engine_node = visual_root.get_node_or_null("EngineComponent") as RocketPartVisual
	if engine_node == null:
		engine_node = RocketPartVisual.new()
		engine_node.name = "EngineComponent"
		visual_root.add_child(engine_node)
	engine_node.configure(&"engine", TEX_ENGINE, Vector2(0.0, 4.9), Vector2(2.5, 2.2))

	tank_node = visual_root.get_node_or_null("TankComponent") as RocketPartVisual
	if tank_node == null:
		tank_node = RocketPartVisual.new()
		tank_node.name = "TankComponent"
		visual_root.add_child(tank_node)
	tank_node.configure(&"tank", TEX_TANK, Vector2(0.0, 0.6), Vector2(2.5, 6.4))

	capsule_node = visual_root.get_node_or_null("CapsuleComponent") as RocketPartVisual
	if capsule_node == null:
		capsule_node = RocketPartVisual.new()
		capsule_node.name = "CapsuleComponent"
		visual_root.add_child(capsule_node)
	capsule_node.configure(&"capsule", TEX_CAPSULE, Vector2(0.0, -4.3), Vector2(2.5, 3.4))

	effects_node = get_node_or_null("EffectsNode") as RocketEffects
	if effects_node == null:
		effects_node = RocketEffects.new()
		effects_node.name = "EffectsNode"
		add_child(effects_node)


func reset_to_launchpad() -> void:
	if sim_body == null or planet == null:
		return

	var surf_r: float = planet.get_surface_radius_at_angle(0.0)
	var spawn_r: float = surf_r + sim_body.bottom_offset_m
	var spawn_pos: Vec2D = planet.position_m.add(Vec2D.from_polar_north(spawn_r, 0.0))

	sim_body.propulsion_enabled = propulsion_enabled
	sim_body.aero_enabled = aero_enabled
	sim_body.has_fins = has_fins_installed
	sim_body.dry_mass_kg = SimConfig.ROCKET_DRY_MASS_KG
	sim_body.max_fuel_mass_kg = SimConfig.ROCKET_FUEL_MASS_KG
	sim_body.fuel_mass_kg = SimConfig.ROCKET_FUEL_MASS_KG
	sim_body.fuel_depleted = false
	sim_body.throttle = 0.0
	sim_body.reset_kinematics(spawn_pos, Vec2D.zero())
	sim_body.rotation_rad = 0.0
	sim_body.is_grounded = true
	sim_body.grounded_body = planet
	sim_body.sas_enabled = true
	sim_body.active = true
	if propulsion_enabled:
		sim_body.sync_mass_properties()
	else:
		sim_body.mass_kg = SimConfig.ROCKET_MASS_KG

	throttle = 0.0
	_apply_thrust_to_sim_body()

	flight_state = FlightState.PRELAUNCH
	impact_outcome = ImpactOutcome.NONE
	countdown_remaining_s = 0.0
	_last_countdown_display = ""
	_ignition_banner_timer = 0.0

	flight_time_s = 0.0
	max_altitude_m = 0.0
	max_speed_mps = 0.0
	distance_traveled_m = 0.0
	impact_speed_mps = 0.0
	impact_tilt_deg = 0.0
	max_q_altitude_m = 0.0
	_prev_max_q = 0.0
	fuel_depleted_notified = false
	_prev_pos_m = spawn_pos.duplicate_vec()
	_last_trail_pos_m = spawn_pos.duplicate_vec()
	flight_trail_m.clear()
	last_trajectory = {}
	_traj_accum = TRAJ_UPDATE_INTERVAL_S
	_has_lifted_off = false

	if physics_world != null:
		physics_world.refresh_body_gravity(sim_body)

	if visual_root != null:
		visual_root.visible = true
	if effects_node != null:
		effects_node.clear_effects()

	throttle_changed.emit(throttle)
	sas_changed.emit(sim_body.sas_enabled)
	fins_changed.emit(has_fins_installed)
	aero_changed.emit(aero_enabled)
	state_changed.emit(flight_state)
	queue_redraw()


func set_throttle(value: float) -> void:
	if sim_body == null:
		return
	if flight_state == FlightState.DESTROYED:
		throttle = 0.0
		_apply_thrust_to_sim_body()
		return
	var target: float = clampf(value, 0.0, 1.0)
	if sim_body.propulsion_enabled and sim_body.fuel_mass_kg <= 1e-6:
		target = 0.0
	if not is_equal_approx(throttle, target):
		throttle = target
		_apply_thrust_to_sim_body()
		throttle_changed.emit(throttle)
	else:
		_apply_thrust_to_sim_body()


func adjust_throttle(delta_value: float) -> void:
	set_throttle(throttle + delta_value)


func cut_engine() -> void:
	if flight_state == FlightState.COUNTDOWN:
		cancel_countdown()
		return
	set_throttle(0.0)


func set_full_throttle() -> void:
	if flight_state == FlightState.DESTROYED:
		return
	if flight_state == FlightState.COUNTDOWN:
		cancel_countdown()
	set_throttle(1.0)


func set_torque_input(input_val: float) -> void:
	if sim_body == null:
		return
	if flight_state == FlightState.DESTROYED or sim_body.is_grounded:
		sim_body.torque_input = 0.0
		return
	sim_body.torque_input = clampf(input_val, -1.0, 1.0)


func set_sas_enabled(enabled: bool) -> void:
	if sim_body == null:
		return
	sim_body.sas_enabled = enabled
	sas_changed.emit(enabled)


func toggle_sas() -> void:
	if sim_body == null:
		return
	set_sas_enabled(not sim_body.sas_enabled)


func is_sas_enabled() -> bool:
	return sim_body.sas_enabled if sim_body != null else true


func set_fins_enabled(enabled: bool) -> void:
	has_fins_installed = enabled
	if sim_body != null:
		sim_body.has_fins = enabled
		if sim_body.propulsion_enabled:
			sim_body.sync_mass_properties()
	fins_changed.emit(enabled)
	queue_redraw()


func set_aero_enabled(enabled: bool) -> void:
	aero_enabled = enabled
	if sim_body != null:
		sim_body.aero_enabled = enabled
		if not enabled:
			sim_body.drag_accel_mps2 = Vec2D.zero()
			sim_body.drag_force_n = 0.0
			sim_body.dynamic_pressure_pa = 0.0
			sim_body.mach_number = 0.0
			sim_body.aero_heating_ratio = 0.0
	aero_changed.emit(enabled)
	_traj_accum = TRAJ_UPDATE_INTERVAL_S
	queue_redraw()


func set_debug_vectors_visible(enabled: bool) -> void:
	show_debug_vectors = enabled
	queue_redraw()


func set_fuel_mass_kg(new_fuel_kg: float) -> void:
	if sim_body == null:
		return
	sim_body.fuel_mass_kg = clampf(new_fuel_kg, 0.0, sim_body.max_fuel_mass_kg)
	sim_body.fuel_depleted = sim_body.fuel_mass_kg <= 1e-6
	if sim_body.fuel_depleted:
		throttle = 0.0
	if sim_body.propulsion_enabled:
		sim_body.sync_mass_properties()
	_apply_thrust_to_sim_body()


func toggle_launch_countdown() -> void:
	if flight_state == FlightState.PRELAUNCH:
		start_countdown()
	elif flight_state == FlightState.COUNTDOWN:
		cancel_countdown()


func start_countdown() -> void:
	if flight_state != FlightState.PRELAUNCH:
		return
	flight_state = FlightState.COUNTDOWN
	countdown_remaining_s = SimConfig.LAUNCH_COUNTDOWN_SECONDS
	_last_countdown_display = ""
	set_throttle(0.0)
	state_changed.emit(flight_state)
	_emit_countdown_label()


func cancel_countdown() -> void:
	if flight_state != FlightState.COUNTDOWN:
		return
	flight_state = FlightState.PRELAUNCH
	countdown_remaining_s = 0.0
	_last_countdown_display = ""
	set_throttle(0.0)
	countdown_tick.emit("", 0.0)
	state_changed.emit(flight_state)


func _ignite_from_countdown() -> void:
	countdown_remaining_s = 0.0
	_ignition_banner_timer = 1.35
	countdown_tick.emit("IGNICIÓ!", 0.0)
	set_throttle(1.0)
	flight_state = FlightState.FLIGHT
	state_changed.emit(flight_state)
	if effects_node != null:
		effects_node.trigger_ignition_burst(get_nozzle_world_position_m())
	liftoff_triggered.emit()


func _apply_thrust_to_sim_body() -> void:
	if sim_body == null:
		return
	sim_body.throttle = throttle
	if sim_body.propulsion_enabled:
		var eng: Dictionary = PropulsionSystem.compute_engine_performance(
			sim_body.atmo_pressure_pa,
			throttle,
			sim_body.fuel_mass_kg,
			sim_body.thrust_sl_n,
			sim_body.thrust_vac_n,
			sim_body.isp_sl_s,
			sim_body.isp_vac_s
		)
		sim_body.current_thrust_n = float(eng["thrust_n"])
		sim_body.current_isp_s = float(eng["isp_s"])
		sim_body.current_mass_flow_kg_s = float(eng["mass_flow_kg_s"])
		sim_body.thrust_accel_mag_mps2 = sim_body.current_thrust_n / maxf(sim_body.mass_kg, 1.0)
		sim_body.sync_thrust_vector()
	else:
		var force_n: float = max_thrust_n * throttle
		var accel_mps2: float = force_n / maxf(sim_body.mass_kg, 1.0)
		sim_body.thrust_accel_mag_mps2 = accel_mps2
		sim_body.sync_thrust_vector()


func _emit_countdown_label() -> void:
	var sec_int: int = int(ceil(countdown_remaining_s))
	var txt: String = "%d..." % clampi(sec_int, 1, 3)
	if txt != _last_countdown_display:
		_last_countdown_display = txt
		countdown_tick.emit(txt, countdown_remaining_s)


func _on_fuel_exhausted(body: SimBody) -> void:
	if body != sim_body:
		return
	fuel_depleted_notified = true
	throttle = 0.0
	sim_body.throttle = 0.0
	_apply_thrust_to_sim_body()
	throttle_changed.emit(0.0)
	fuel_exhausted_triggered.emit()


func _on_simulation_stepped(_sim_time: float) -> void:
	if sim_body == null or planet == null or not sim_body.active:
		return

	var dt: float = physics_world.last_step_dt_s if physics_world != null else SimConfig.FIXED_PHYSICS_DT

	if flight_state == FlightState.COUNTDOWN:
		countdown_remaining_s -= dt
		if countdown_remaining_s <= 0.0:
			_ignite_from_countdown()
		else:
			_emit_countdown_label()
	elif _ignition_banner_timer > 0.0:
		_ignition_banner_timer -= dt
		if _ignition_banner_timer <= 0.0:
			countdown_tick.emit("", 0.0)

	if not sim_body.is_grounded:
		if not _has_lifted_off:
			_has_lifted_off = true
			flight_trail_m.clear()
			flight_trail_m.append(sim_body.position_m.duplicate_vec())
			_last_trail_pos_m.copy_from(sim_body.position_m)
			if flight_state == FlightState.PRELAUNCH:
				flight_state = FlightState.FLIGHT
				state_changed.emit(flight_state)
				if effects_node != null:
					effects_node.trigger_ignition_burst(get_nozzle_world_position_m())
				liftoff_triggered.emit()

	if flight_state == FlightState.FLIGHT:
		flight_time_s += dt
		var step_dist: float = sim_body.position_m.distance_to(_prev_pos_m)
		distance_traveled_m += step_dist
		var alt: float = get_altitude_m()
		if alt > max_altitude_m:
			max_altitude_m = alt
		var spd: float = get_speed_mps()
		if spd > max_speed_mps:
			max_speed_mps = spd
		if sim_body.max_q_pa > _prev_max_q:
			_prev_max_q = sim_body.max_q_pa
			max_q_altitude_m = alt

		# Adaptive flight trail sampling (dense near launch, sparse in high orbit)
		var sample_step_m: float = clampf(alt * 0.015 + 15.0, 15.0, 1800.0)
		if sim_body.position_m.distance_to(_last_trail_pos_m) >= sample_step_m:
			flight_trail_m.append(sim_body.position_m.duplicate_vec())
			_last_trail_pos_m.copy_from(sim_body.position_m)
			if flight_trail_m.size() > MAX_TRAIL_POINTS:
				flight_trail_m.remove_at(0)

	_prev_pos_m.copy_from(sim_body.position_m)


func _on_body_impacted(body: SimBody, total_impact_speed_mps: float, contact_pos_m: Vec2D) -> void:
	if body != sim_body:
		return
	if not _has_lifted_off:
		return
	if flight_state == FlightState.DESTROYED or flight_state == FlightState.LANDED_SAFE or flight_state == FlightState.LANDED_DAMAGED:
		return

	impact_speed_mps = total_impact_speed_mps
	impact_tilt_deg = sim_body.last_impact_tilt_deg
	impact_outcome = classify_impact(impact_speed_mps, impact_tilt_deg)

	throttle = 0.0
	sim_body.throttle = 0.0
	sim_body.torque_input = 0.0
	_apply_thrust_to_sim_body()
	throttle_changed.emit(0.0)

	match impact_outcome:
		ImpactOutcome.SAFE_LANDING:
			flight_state = FlightState.LANDED_SAFE
			sim_body.velocity_mps = Vec2D.zero()
			sim_body.is_grounded = true
			sim_body.grounded_body = planet
			var theta_safe: float = planet.get_angle_from_position(sim_body.position_m)
			sim_body.rotation_rad = theta_safe
		ImpactOutcome.DAMAGED_LANDING:
			flight_state = FlightState.LANDED_DAMAGED
			sim_body.velocity_mps = Vec2D.zero()
			sim_body.is_grounded = true
			sim_body.grounded_body = planet
		ImpactOutcome.DESTROYED:
			flight_state = FlightState.DESTROYED
			sim_body.velocity_mps = Vec2D.zero()
			sim_body.is_grounded = true
			sim_body.grounded_body = planet
			if visual_root != null:
				visual_root.visible = false
			if effects_node != null:
				effects_node.trigger_explosion(contact_pos_m, impact_speed_mps, sim_body.rotation_rad, sim_body.get_fuel_ratio(), sim_body.mass_kg)

	last_trajectory = {}
	state_changed.emit(flight_state)
	flight_ended.emit(get_flight_report())


func refresh_trajectory() -> Dictionary:
	if sim_body == null or planet == null or sim_body.is_grounded or flight_state == FlightState.DESTROYED:
		last_trajectory = {}
		return last_trajectory
	last_trajectory = TrajectoryPredictor.predict(sim_body, planet, aero_enabled)
	return last_trajectory


func get_flight_report() -> Dictionary:
	return {
		"outcome": impact_outcome,
		"outcome_label": outcome_to_catalan_label(impact_outcome),
		"max_altitude_m": max_altitude_m,
		"max_speed_mps": max_speed_mps,
		"flight_time_s": flight_time_s,
		"impact_speed_mps": impact_speed_mps,
		"impact_tilt_deg": impact_tilt_deg,
		"distance_traveled_m": distance_traveled_m,
		"max_q_pa": sim_body.max_q_pa if sim_body != null else 0.0,
		"max_q_altitude_m": max_q_altitude_m,
		"max_mach": sim_body.max_mach if sim_body != null else 0.0,
		"max_heating_ratio": sim_body.max_heating_ratio if sim_body != null else 0.0,
		"dv_delivered_mps": sim_body.dv_delivered_mps if sim_body != null else 0.0,
		"dv_gravity_loss_mps": sim_body.dv_gravity_loss_mps if sim_body != null else 0.0,
		"dv_drag_loss_mps": sim_body.dv_drag_loss_mps if sim_body != null else 0.0,
		"fuel_remaining_kg": sim_body.fuel_mass_kg if sim_body != null else 0.0,
		"fuel_ratio": get_fuel_ratio(),
	}


func get_v03_telemetry() -> Dictionary:
	if sim_body == null:
		return {}
	var alt_m: float = get_altitude_m()
	var ap_alt_m: float = float(last_trajectory.get("apoapsis_alt_m", alt_m))
	var pe_alt_m: float = float(last_trajectory.get("periapsis_alt_m", 0.0))
	var traj_type: int = int(last_trajectory.get("type", TrajectoryPredictor.TrajectoryType.LANDED))
	var traj_label: String = String(last_trajectory.get("label", "PLATAFORMA"))
	var time_to_ap_s: float = float(last_trajectory.get("time_to_ap_s", INF))
	var burn_rem_s: float = PropulsionSystem.compute_burn_time_remaining_s(sim_body.fuel_mass_kg, sim_body.current_mass_flow_kg_s)

	return {
		"fuel_kg": sim_body.fuel_mass_kg,
		"max_fuel_kg": sim_body.max_fuel_mass_kg,
		"fuel_ratio": get_fuel_ratio(),
		"fuel_depleted": sim_body.fuel_depleted,
		"mass_kg": sim_body.mass_kg,
		"isp_s": sim_body.current_isp_s,
		"mass_flow_kg_s": sim_body.current_mass_flow_kg_s,
		"burn_time_remaining_s": burn_rem_s,
		"delta_v_remaining_mps": get_delta_v_remaining_mps(),
		"mach": sim_body.mach_number,
		"dynamic_pressure_pa": sim_body.dynamic_pressure_pa,
		"drag_force_n": sim_body.drag_force_n,
		"atmo_density_kg_m3": sim_body.atmo_density_kg_m3,
		"atmo_pressure_pa": sim_body.atmo_pressure_pa,
		"atmo_ratio": AtmosphereSystem.get_density_ratio(alt_m, planet),
		"aoa_deg": rad_to_deg(sim_body.aoa_rad),
		"heating_ratio": sim_body.aero_heating_ratio,
		"static_margin_m": sim_body.static_margin_m,
		"com_from_base_m": sim_body.com_from_base_m,
		"cop_from_base_m": sim_body.cop_from_base_m,
		"has_fins": has_fins_installed,
		"aero_enabled": aero_enabled,
		"traj_type": traj_type,
		"traj_label": traj_label,
		"apoapsis_alt_m": ap_alt_m,
		"periapsis_alt_m": pe_alt_m,
		"time_to_ap_s": time_to_ap_s,
	}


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
	return sim_body.velocity_mps.length() if sim_body != null else 0.0


func get_vertical_speed_mps() -> float:
	if sim_body == null or planet == null:
		return 0.0
	var theta: float = planet.get_angle_from_position(sim_body.position_m)
	var radial_up: Vec2D = planet.get_radial_up_at_angle(theta)
	return sim_body.velocity_mps.dot(radial_up)


func get_horizontal_speed_mps() -> float:
	if sim_body == null or planet == null:
		return 0.0
	var theta: float = planet.get_angle_from_position(sim_body.position_m)
	var tangent_east: Vec2D = Vec2D.new(cos(theta), sin(theta))
	return sim_body.velocity_mps.dot(tangent_east)


func get_gravity_mps2() -> float:
	return sim_body.gravity_accel_mps2.length() if sim_body != null else SimConfig.SURFACE_GRAVITY_MPS2


func get_current_thrust_n() -> float:
	if sim_body == null:
		return 0.0
	if sim_body.propulsion_enabled:
		return sim_body.current_thrust_n
	return max_thrust_n * throttle


func get_instant_twr() -> float:
	if sim_body == null:
		return 0.0
	var g: float = maxf(get_gravity_mps2(), 0.0001)
	var engine_a: float = get_current_thrust_n() / maxf(sim_body.mass_kg, 1.0)
	return engine_a / g


func get_fuel_ratio() -> float:
	return sim_body.get_fuel_ratio() if sim_body != null else 0.0


func get_delta_v_remaining_mps() -> float:
	return sim_body.get_delta_v_remaining_mps(true) if sim_body != null else 0.0


func get_local_tilt_rad() -> float:
	if sim_body == null or planet == null:
		return 0.0
	var theta: float = planet.get_angle_from_position(sim_body.position_m)
	return wrapf(sim_body.rotation_rad - theta, -PI, PI)


func get_local_tilt_deg() -> float:
	return rad_to_deg(get_local_tilt_rad())


func get_angular_velocity_deg_s() -> float:
	return rad_to_deg(sim_body.angular_velocity_rad_s) if sim_body != null else 0.0


func get_nozzle_world_position_m() -> Vec2D:
	if sim_body == null:
		return Vec2D.zero()
	var back_dir: Vec2D = sim_body.get_forward_vector().negated()
	return sim_body.position_m.add(back_dir.mul(SimConfig.ROCKET_BOTTOM_OFFSET_M - 0.08))


func get_ignition_shake_intensity_px() -> float:
	if throttle <= 0.01 or flight_state == FlightState.DESTROYED or (sim_body != null and sim_body.fuel_depleted):
		return 0.0
	var alt: float = get_altitude_m()
	var pad_boost: float = clampf(1.0 - alt / 65.0, 0.0, 1.0)
	var base_shake: float = (0.35 + 0.65 * pad_boost) * SimConfig.IGNITION_SHAKE_INTENSITY_PX * throttle
	var zoom_scale: float = clampf(origin.pixels_per_meter / 12.0, 0.25, 1.15) if origin != null else 1.0
	var q_buffet: float = 0.0
	if sim_body != null and sim_body.dynamic_pressure_pa > 12000.0:
		q_buffet = clampf((sim_body.dynamic_pressure_pa - 12000.0) / 30000.0, 0.0, 1.6) * zoom_scale
	return base_shake * zoom_scale + q_buffet


func update_visuals(delta: float, sim_paused: bool) -> void:
	_anim_time += delta
	if sim_body == null or planet == null or origin == null:
		return

	_traj_accum += delta
	if _traj_accum >= TRAJ_UPDATE_INTERVAL_S or (last_trajectory.is_empty() and not sim_body.is_grounded):
		_traj_accum = 0.0
		refresh_trajectory()

	var screen_pos: Vector2 = origin.world_to_screen(sim_body.position_m)
	var ppm: float = origin.pixels_per_meter
	var rocket_px_h: float = SimConfig.ROCKET_HEIGHT_M * ppm
	var show_detail: bool = (
		flight_state != FlightState.DESTROYED
		and rocket_px_h >= 7.0
		and origin.is_screen_point_near_viewport(screen_pos, rocket_px_h + 60.0)
	)

	var heat_r: float = sim_body.aero_heating_ratio if flight_state != FlightState.DESTROYED else 0.0
	var motor_heat: float = throttle if is_producing_thrust() else 0.0

	if visual_root != null:
		visual_root.visible = show_detail
		if show_detail:
			visual_root.position = screen_pos
			visual_root.rotation = sim_body.rotation_rad
			var dmg_tint: Color = Color(0.86, 0.84, 0.82, 1.0) if flight_state == FlightState.LANDED_DAMAGED else Color.WHITE
			if fins_node != null:
				fins_node.update_scale(ppm, true and has_fins_installed, dmg_tint, heat_r * 0.5)
			if engine_node != null:
				engine_node.update_scale(ppm, true, dmg_tint, maxf(heat_r * 0.35, motor_heat * 0.9))
			if tank_node != null:
				tank_node.update_scale(ppm, true, dmg_tint, heat_r * 0.65)
			if capsule_node != null:
				capsule_node.update_scale(ppm, true, dmg_tint, heat_r)

	if effects_node != null:
		effects_node.update_engine_state(
			delta,
			throttle if is_producing_thrust() else 0.0,
			get_altitude_m(),
			get_nozzle_world_position_m(),
			sim_body.rotation_rad,
			sim_body.velocity_mps,
			flight_state == FlightState.LANDED_DAMAGED,
			flight_state == FlightState.DESTROYED,
			sim_paused,
			sim_body.mach_number,
			heat_r,
			sim_body.aoa_rad,
			sim_body.position_m
		)

	queue_redraw()


func _draw() -> void:
	if sim_body == null or planet == null or origin == null or not visible:
		return

	var screen_pos: Vector2 = origin.world_to_screen(sim_body.position_m)
	var ppm: float = origin.pixels_per_meter
	var alt_m: float = get_altitude_m()

	# Ground contact shadow near launchpad / low altitude
	if flight_state != FlightState.DESTROYED and alt_m < 65.0 and ppm >= 1.2:
		var theta: float = planet.get_angle_from_position(sim_body.position_m)
		var surf_pt: Vec2D = planet.get_surface_point_m(theta)
		var shadow_px: Vector2 = origin.world_to_screen(surf_pt)
		if origin.is_screen_point_near_viewport(shadow_px, 80.0):
			var prox: float = clampf(1.0 - alt_m / 65.0, 0.0, 1.0)
			var sh_rx: float = (1.9 + 2.2 * (1.0 - prox)) * ppm
			var sh_ry: float = maxf(0.32 * ppm, 1.8)
			draw_set_transform(shadow_px, theta, Vector2(1.0, sh_ry / maxf(sh_rx, 0.01)))
			draw_circle(Vector2.ZERO, sh_rx, Color(0.043, 0.098, 0.188, 0.45 * prox * prox))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# CoM / CoP & aerodynamic vector overlay (debug toggle)
	var rocket_px_h: float = SimConfig.ROCKET_HEIGHT_M * ppm
	if show_debug_vectors and flight_state != FlightState.DESTROYED and rocket_px_h >= 18.0 and origin.is_screen_point_near_viewport(screen_pos, rocket_px_h + 120.0):
		_draw_debug_vectors(screen_pos, ppm)

	# Orbital beacon reticle when zoomed far out
	if rocket_px_h < 24.0 and origin.is_screen_point_near_viewport(screen_pos, 48.0):
		var reticle_alpha: float = clampf(1.0 - (rocket_px_h - 7.0) / 17.0, 0.30, 1.0)
		var pulse: float = 1.0 + 0.07 * sin(_anim_time * 3.8)
		var r_size: float = 34.0 * pulse

		if TEX_BEACON != null:
			draw_set_transform(screen_pos, _anim_time * 0.4, Vector2.ONE)
			draw_texture_rect(
				TEX_BEACON,
				Rect2(-r_size * 0.5, -r_size * 0.5, r_size, r_size),
				false,
				Color(1.0, 1.0, 1.0, reticle_alpha)
			)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_arc(screen_pos, 15.0, 0.0, TAU, 24, Color(0.329, 0.875, 0.788, reticle_alpha), 2.0, true)

		if flight_state != FlightState.DESTROYED:
			draw_set_transform(screen_pos, sim_body.rotation_rad, Vector2.ONE)
			var chev: PackedVector2Array = PackedVector2Array([
				Vector2(0.0, -9.0),
				Vector2(5.5, 6.0),
				Vector2(0.0, 2.5),
				Vector2(-5.5, 6.0),
			])
			var chev_col: Color = SimConfig.COLOR_PSA_ORANGE if throttle > 0.01 else SimConfig.COLOR_ICE_WHITE
			chev_col.a = reticle_alpha
			draw_colored_polygon(chev, chev_col)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_debug_vectors(screen_pos: Vector2, ppm: float) -> void:
	# Local frame: base/nozzle is +6.0 m along Y, nose tip is -6.0 m along Y
	var com_local_y_px: float = (SimConfig.ROCKET_BOTTOM_OFFSET_M - sim_body.com_from_base_m) * ppm
	var cop_local_y_px: float = (SimConfig.ROCKET_BOTTOM_OFFSET_M - sim_body.cop_from_base_m) * ppm

	draw_set_transform(screen_pos, sim_body.rotation_rad, Vector2.ONE)
	# CoM crosshair (orange/gold)
	var com_pt: Vector2 = Vector2(0.0, com_local_y_px)
	draw_circle(com_pt, 6.0, Color(1.0, 0.78, 0.22, 0.92))
	draw_line(com_pt + Vector2(-10.0, 0.0), com_pt + Vector2(10.0, 0.0), SimConfig.COLOR_SPACE_BLUE, 2.0, true)
	draw_line(com_pt + Vector2(0.0, -10.0), com_pt + Vector2(0.0, 10.0), SimConfig.COLOR_SPACE_BLUE, 2.0, true)
	# CoP diamond (turquoise if stable, red if unstable)
	var cop_pt: Vector2 = Vector2(0.0, cop_local_y_px)
	var cop_col: Color = SimConfig.COLOR_TURQUOISE if sim_body.static_margin_m >= 0.0 else SimConfig.COLOR_ALERT_RED
	draw_colored_polygon(PackedVector2Array([
		cop_pt + Vector2(0.0, -6.5),
		cop_pt + Vector2(6.5, 0.0),
		cop_pt + Vector2(0.0, 6.5),
		cop_pt + Vector2(-6.5, 0.0),
	]), cop_col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# World-aligned arrows anchored at CoM screen position
	var rot_vec: Vector2 = Vector2(0.0, com_local_y_px).rotated(sim_body.rotation_rad)
	var anchor: Vector2 = screen_pos + rot_vec
	var font: Font = ThemeDB.fallback_font

	if sim_body.velocity_mps.length() > 1.0:
		var v_vec: Vector2 = Vector2(sim_body.velocity_mps.x, sim_body.velocity_mps.y)
		var v_len: float = clampf(v_vec.length() * 0.14, 18.0, 110.0)
		var v_end: Vector2 = anchor + v_vec.normalized() * v_len
		draw_line(anchor, v_end, SimConfig.COLOR_TURQUOISE, 2.4, true)
		draw_string(font, v_end + Vector2(4.0, -2.0), "V", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, SimConfig.COLOR_TURQUOISE)

	if sim_body.drag_force_n > 20.0:
		var d_vec: Vector2 = Vector2(sim_body.drag_accel_mps2.x, sim_body.drag_accel_mps2.y)
		if d_vec.length_squared() > 1e-6:
			var d_len: float = clampf(sim_body.drag_force_n * 0.0025, 16.0, 110.0)
			var d_end: Vector2 = anchor + d_vec.normalized() * d_len
			draw_line(anchor, d_end, SimConfig.COLOR_ALERT_RED, 2.6, true)
			draw_string(font, d_end + Vector2(4.0, 10.0), "D", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, SimConfig.COLOR_ALERT_RED)

	if sim_body.current_thrust_n > 10.0:
		var fwd: Vec2D = sim_body.get_forward_vector()
		var t_len: float = clampf(sim_body.current_thrust_n * 0.00055, 20.0, 120.0)
		var t_end: Vector2 = anchor + Vector2(fwd.x, fwd.y) * t_len
		draw_line(anchor, t_end, SimConfig.COLOR_PSA_ORANGE, 2.6, true)
		draw_string(font, t_end + Vector2(4.0, -2.0), "F", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, SimConfig.COLOR_PSA_ORANGE)

	draw_string(font, anchor + Vector2(14.0, 4.0), "CoM", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.78, 0.22, 0.95))
	var cop_screen: Vector2 = screen_pos + Vector2(0.0, cop_local_y_px).rotated(sim_body.rotation_rad)
	draw_string(font, cop_screen + Vector2(12.0, 4.0), "CoP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, cop_col)


## Read-only helper for visual effects.
func is_producing_thrust() -> bool:
	return propulsion_enabled and throttle > 0.0 and sim_body != null and sim_body.fuel_mass_kg > 0.0
