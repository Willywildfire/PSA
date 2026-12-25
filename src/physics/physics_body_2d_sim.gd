class_name SimBody
extends RefCounted
## Generic 64-bit simulated rigid-point body in SI coordinates.
## Reused by TestProbe (v0.01), PENGUIN-1 (v0.02/v0.03), and future modular vessels.

var body_id: StringName = &"body"
var position_m: Vec2D = Vec2D.zero()
var velocity_mps: Vec2D = Vec2D.zero()
var gravity_accel_mps2: Vec2D = Vec2D.zero()
var external_accel_mps2: Vec2D = Vec2D.zero()

var mass_kg: float = SimConfig.PROBE_MASS_KG
var bottom_offset_m: float = SimConfig.PROBE_BOTTOM_OFFSET_M
var restitution: float = SimConfig.PROBE_RESTITUTION
var surface_friction: float = 0.85

# Orientation & Rotational Dynamics (v0.02)
var rotation_rad: float = 0.0
var align_to_radial_up: bool = true
var angular_velocity_rad_s: float = 0.0
var angular_accel_rad_s2: float = 0.0
var torque_input: float = 0.0
var angular_control_accel_rad_s2: float = SimConfig.ROCKET_ANGULAR_ACCEL_RAD_S2
var max_angular_velocity_rad_s: float = SimConfig.ROCKET_MAX_ANGULAR_VEL_RAD_S
var moment_of_inertia_factor: float = SimConfig.ROCKET_INERTIA_FACTOR
var sas_enabled: bool = true
var sas_damping_rad_s2: float = SimConfig.ROCKET_SAS_DAMPING_RAD_S2

# Optional automatic thrust-vector alignment inside PhysicsWorld substeps (v0.02 legacy path)
var auto_update_thrust_vector: bool = false
var thrust_accel_mag_mps2: float = 0.0

# --- v0.03 Variable-Mass Propulsion & Fuel ---
var propulsion_enabled: bool = false
var dry_mass_kg: float = SimConfig.ROCKET_DRY_MASS_KG
var fuel_mass_kg: float = 0.0
var max_fuel_mass_kg: float = SimConfig.ROCKET_FUEL_MASS_KG
var throttle: float = 0.0
var thrust_sl_n: float = SimConfig.ROCKET_THRUST_SL_N
var thrust_vac_n: float = SimConfig.ROCKET_THRUST_VAC_N
var isp_sl_s: float = SimConfig.ROCKET_ISP_SL_S
var isp_vac_s: float = SimConfig.ROCKET_ISP_VAC_S
var current_thrust_n: float = 0.0
var current_isp_s: float = SimConfig.ROCKET_ISP_SL_S
var current_mass_flow_kg_s: float = 0.0
var fuel_depleted: bool = false

# --- v0.03 Aerodynamics, CoM/CoP & Heating ---
var aero_enabled: bool = false
var has_fins: bool = true
var aero_cd_multiplier: float = 1.0
var com_from_base_m: float = 5.465
var cop_from_base_m: float = 2.840
var static_margin_m: float = 2.625
var cn_total: float = SimConfig.AERO_CN_BODY + SimConfig.AERO_CN_FINS
var moment_of_inertia_kg_m2: float = 55668.1

var atmo_density_kg_m3: float = SimConfig.ATMOSPHERE_SEA_LEVEL_DENSITY_KG_M3
var atmo_pressure_pa: float = SimConfig.ATMOSPHERE_SEA_LEVEL_PRESSURE_PA
var dynamic_pressure_pa: float = 0.0
var mach_number: float = 0.0
var drag_force_n: float = 0.0
var drag_accel_mps2: Vec2D = Vec2D.zero()
var aoa_rad: float = 0.0
var aero_heating_ratio: float = 0.0

var is_grounded: bool = false
var grounded_body: CelestialBodyData = null
var active: bool = true

# Impact & Flight Telemetry
var last_impact_speed_mps: float = 0.0
var last_impact_total_speed_mps: float = 0.0
var last_impact_normal_speed_mps: float = 0.0
var last_impact_tilt_deg: float = 0.0
var max_speed_mps: float = 0.0
var max_q_pa: float = 0.0
var max_mach: float = 0.0
var max_heating_ratio: float = 0.0
var dv_delivered_mps: float = 0.0
var dv_gravity_loss_mps: float = 0.0
var dv_drag_loss_mps: float = 0.0
var fall_time_s: float = 0.0


func _init(p_id: StringName = &"body") -> void:
	body_id = p_id


func get_forward_vector() -> Vec2D:
	## Unit vector pointing along the body's nose (rotation_rad = 0 -> North / (0, -1)).
	return Vec2D.new(sin(rotation_rad), -cos(rotation_rad))


func sync_thrust_vector() -> void:
	## Computes external_accel_mps2 from scalar thrust acceleration and current heading.
	if thrust_accel_mag_mps2 > 0.0:
		external_accel_mps2 = get_forward_vector().mul(thrust_accel_mag_mps2)
	else:
		external_accel_mps2 = Vec2D.zero()


func sync_mass_properties() -> void:
	## Updates mass, CoM, CoP, static margin, and moment of inertia from remaining fuel.
	if not propulsion_enabled:
		return
	var props: Dictionary = PropulsionSystem.compute_mass_properties(
		fuel_mass_kg,
		has_fins,
		max_fuel_mass_kg,
		dry_mass_kg
	)
	mass_kg = float(props["total_mass_kg"])
	fuel_mass_kg = float(props["fuel_mass_kg"])
	com_from_base_m = float(props["com_from_base_m"])
	cop_from_base_m = float(props["cop_from_base_m"])
	static_margin_m = float(props["static_margin_m"])
	cn_total = float(props["cn_total"])
	moment_of_inertia_kg_m2 = float(props["moment_of_inertia_kg_m2"])
	moment_of_inertia_factor = float(props["inertia_factor"])


func get_fuel_ratio() -> float:
	if max_fuel_mass_kg <= 1e-6:
		return 0.0
	return clampf(fuel_mass_kg / max_fuel_mass_kg, 0.0, 1.0)


func get_delta_v_remaining_mps(use_vacuum_isp: bool = true) -> float:
	var isp: float = isp_vac_s if use_vacuum_isp else current_isp_s
	return PropulsionSystem.compute_delta_v_remaining_mps(fuel_mass_kg, dry_mass_kg, isp)


func reset_kinematics(new_pos_m: Vec2D, new_vel_mps: Vec2D = null) -> void:
	position_m = new_pos_m.duplicate_vec()
	velocity_mps = new_vel_mps.duplicate_vec() if new_vel_mps != null else Vec2D.zero()
	external_accel_mps2 = Vec2D.zero()
	thrust_accel_mag_mps2 = 0.0
	current_thrust_n = 0.0
	current_mass_flow_kg_s = 0.0
	drag_accel_mps2 = Vec2D.zero()
	drag_force_n = 0.0
	dynamic_pressure_pa = 0.0
	mach_number = 0.0
	aoa_rad = 0.0
	aero_heating_ratio = 0.0
	angular_velocity_rad_s = 0.0
	angular_accel_rad_s2 = 0.0
	torque_input = 0.0
	is_grounded = false
	grounded_body = null
	last_impact_speed_mps = 0.0
	last_impact_total_speed_mps = 0.0
	last_impact_normal_speed_mps = 0.0
	last_impact_tilt_deg = 0.0
	max_speed_mps = 0.0
	max_q_pa = 0.0
	max_mach = 0.0
	max_heating_ratio = 0.0
	dv_delivered_mps = 0.0
	dv_gravity_loss_mps = 0.0
	dv_drag_loss_mps = 0.0
	fall_time_s = 0.0
	if propulsion_enabled:
		fuel_depleted = fuel_mass_kg <= 1e-6
		sync_mass_properties()
