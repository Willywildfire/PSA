class_name PropulsionSystem
extends RefCounted
## Variable-mass propulsion, altitude-compensated thrust/Isp, CoM/CoP & inertia model (v0.03).
## At 100% throttle, mass flow rate is constant between sea level (180 kN / 270 s)
## and vacuum (200 kN / 300 s): m_dot = 67.981081 kg/s -> burn time ~ 102.97 s.


static func compute_engine_performance(
	pressure_pa: float,
	throttle: float,
	fuel_remaining_kg: float,
	thrust_sl_n: float = SimConfig.ROCKET_THRUST_SL_N,
	thrust_vac_n: float = SimConfig.ROCKET_THRUST_VAC_N,
	isp_sl_s: float = SimConfig.ROCKET_ISP_SL_S,
	isp_vac_s: float = SimConfig.ROCKET_ISP_VAC_S
) -> Dictionary:
	var p_norm: float = clampf(pressure_pa / SimConfig.ATMOSPHERE_SEA_LEVEL_PRESSURE_PA, 0.0, 1.0)
	var isp_s: float = lerpf(isp_vac_s, isp_sl_s, p_norm)
	var max_thrust_n: float = lerpf(thrust_vac_n, thrust_sl_n, p_norm)
	var th_clamped: float = clampf(throttle, 0.0, 1.0)

	if fuel_remaining_kg <= 1e-6 or th_clamped <= 0.0001:
		return {
			"active": false,
			"thrust_n": 0.0,
			"max_available_thrust_n": max_thrust_n,
			"isp_s": isp_s,
			"mass_flow_kg_s": 0.0,
			"pressure_ratio": p_norm,
		}

	var thrust_n: float = max_thrust_n * th_clamped
	var mass_flow_kg_s: float = thrust_n / maxf(isp_s * SimConfig.STANDARD_GRAVITY_ISP_MPS2, 1.0)
	return {
		"active": true,
		"thrust_n": thrust_n,
		"max_available_thrust_n": max_thrust_n,
		"isp_s": isp_s,
		"mass_flow_kg_s": mass_flow_kg_s,
		"pressure_ratio": p_norm,
	}


static func compute_mass_properties(
	fuel_kg: float,
	has_fins: bool = true,
	max_fuel_kg: float = SimConfig.ROCKET_FUEL_MASS_KG,
	dry_mass_kg: float = SimConfig.ROCKET_DRY_MASS_KG
) -> Dictionary:
	var safe_max_fuel: float = maxf(max_fuel_kg, 1e-6)
	var safe_fuel: float = clampf(fuel_kg, 0.0, safe_max_fuel)
	var f_ratio: float = safe_fuel / safe_max_fuel
	var total_mass: float = maxf(dry_mass_kg + safe_fuel, 1.0)

	var fuel_h: float = SimConfig.COMP_TANK_HEIGHT_M * f_ratio
	var fuel_z: float = SimConfig.COMP_TANK_BOTTOM_Z_M + 0.5 * fuel_h

	# Component-weighted Center of Mass measured from nozzle base (0 m -> 12 m nose)
	var com_num: float = (
		SimConfig.COMP_ENGINE_MASS_KG * SimConfig.COMP_ENGINE_Z_M
		+ SimConfig.COMP_FINS_MASS_KG * SimConfig.COMP_FINS_Z_M
		+ SimConfig.COMP_TANK_DRY_MASS_KG * SimConfig.COMP_TANK_DRY_Z_M
		+ SimConfig.COMP_CAPSULE_MASS_KG * SimConfig.COMP_CAPSULE_Z_M
		+ safe_fuel * fuel_z
	)
	var com_z: float = com_num / total_mass

	# Parallel-axis theorem moment of inertia (kg * m^2)
	var d_eng: float = SimConfig.COMP_ENGINE_Z_M - com_z
	var d_fin: float = SimConfig.COMP_FINS_Z_M - com_z
	var d_tnk: float = SimConfig.COMP_TANK_DRY_Z_M - com_z
	var d_cap: float = SimConfig.COMP_CAPSULE_Z_M - com_z
	var d_ful: float = fuel_z - com_z

	var inertia_kg_m2: float = (
		SimConfig.COMP_ENGINE_MASS_KG * (d_eng * d_eng + 0.4)
		+ SimConfig.COMP_FINS_MASS_KG * (d_fin * d_fin + 0.6)
		+ SimConfig.COMP_TANK_DRY_MASS_KG * ((SimConfig.COMP_TANK_HEIGHT_M * SimConfig.COMP_TANK_HEIGHT_M) / 12.0 + d_tnk * d_tnk)
		+ SimConfig.COMP_CAPSULE_MASS_KG * ((SimConfig.COMP_CAPSULE_HEIGHT_M * SimConfig.COMP_CAPSULE_HEIGHT_M) / 12.0 + d_cap * d_cap)
		+ safe_fuel * ((fuel_h * fuel_h) / 12.0 + d_ful * d_ful)
	)
	inertia_kg_m2 = maxf(inertia_kg_m2, 100.0)

	# Center of Pressure (fins pull CoP strongly aft toward 2.84 m -> positive static margin)
	var cn_tot: float = SimConfig.AERO_CN_BODY + (SimConfig.AERO_CN_FINS if has_fins else 0.0)
	var cp_z: float = SimConfig.AERO_CP_BODY_Z_M
	if has_fins:
		cp_z = (
			SimConfig.AERO_CN_BODY * SimConfig.AERO_CP_BODY_Z_M
			+ SimConfig.AERO_CN_FINS * SimConfig.AERO_CP_FINS_Z_M
		) / cn_tot

	var static_margin_m: float = com_z - cp_z
	# Normalized inertia ratio relative to wet mass reference (55,668 kg*m^2)
	var ref_inertia: float = 55668.1
	var inertia_factor: float = clampf(inertia_kg_m2 / ref_inertia, 0.35, 2.5)

	return {
		"total_mass_kg": total_mass,
		"dry_mass_kg": dry_mass_kg,
		"fuel_mass_kg": safe_fuel,
		"fuel_ratio": f_ratio,
		"com_from_base_m": com_z,
		"cop_from_base_m": cp_z,
		"static_margin_m": static_margin_m,
		"cn_total": cn_tot,
		"moment_of_inertia_kg_m2": inertia_kg_m2,
		"inertia_factor": inertia_factor,
	}


static func compute_delta_v_remaining_mps(
	fuel_kg: float,
	dry_mass_kg: float,
	isp_s: float = SimConfig.ROCKET_ISP_VAC_S
) -> float:
	if fuel_kg <= 0.0 or dry_mass_kg <= 0.0 or isp_s <= 0.0:
		return 0.0
	var m0: float = dry_mass_kg + fuel_kg
	return isp_s * SimConfig.STANDARD_GRAVITY_ISP_MPS2 * log(m0 / dry_mass_kg)


static func compute_burn_time_remaining_s(fuel_kg: float, mass_flow_kg_s: float) -> float:
	if fuel_kg <= 0.0 or mass_flow_kg_s <= 1e-6:
		return 0.0
	return fuel_kg / mass_flow_kg_s
