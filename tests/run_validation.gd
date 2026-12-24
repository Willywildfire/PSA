extends SceneTree
## Headless unit & integration validation suite for Penguin Space Agency (v0.03).
## Run with: godot --headless --path . --script res://tests/run_validation.gd

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	print("=== Penguin Space Agency v0.03 — Validació ===")
	_test_atmosphere_model()
	_test_propulsion_and_mass_properties()
	_test_aerodynamics_and_stability()
	_test_trajectory_predictor()
	_test_physics_world_integration()
	_test_impact_classification()

	print("=== Resultat: %d OK | %d ERRORS ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[OK] ", label)
	else:
		_failed += 1
		printerr("[ERROR] ", label)


func _assert_near(actual: float, expected: float, tol: float, label: String) -> void:
	var ok: bool = absf(actual - expected) <= tol
	if ok:
		_passed += 1
		print("[OK] %s (%.4f ≈ %.4f)" % [label, actual, expected])
	else:
		_failed += 1
		printerr("[ERROR] %s (actual=%.4f expected=%.4f tol=%.4f)" % [label, actual, expected, tol])


func _make_planet() -> CelestialBodyData:
	return CelestialBodyData.new(
		SimConfig.PLANET_ID,
		SimConfig.PLANET_NAME,
		Vec2D.zero(),
		SimConfig.PLANET_RADIUS_M,
		SimConfig.SURFACE_GRAVITY_MPS2,
		SimConfig.ATMOSPHERE_HEIGHT_M
	)


func _test_atmosphere_model() -> void:
	var planet: CelestialBodyData = _make_planet()
	_assert_near(AtmosphereSystem.get_density_kg_m3(0.0, planet), 1.225, 0.001, "Densitat a nivell del mar")
	_assert_near(AtmosphereSystem.get_pressure_pa(0.0, planet), 101325.0, 1.0, "Pressió a nivell del mar")

	var ratio_h: float = AtmosphereSystem.get_density_ratio(SimConfig.ATMOSPHERE_SCALE_HEIGHT_M, planet)
	_assert_near(ratio_h, exp(-1.0), 0.001, "Escala exponencial a H = 7.500 m")

	var rho_47k: float = AtmosphereSystem.get_density_ratio(47500.0, planet)
	var rho_44k: float = AtmosphereSystem.get_density_ratio(44000.0, planet)
	_assert_true(rho_47k > 0.0 and rho_47k < rho_44k, "Suavitzat entre 45 km i 50 km")

	_assert_near(AtmosphereSystem.get_density_kg_m3(50000.0, planet), 0.0, 1e-9, "Densitat nul·la a >= 50 km")
	_assert_near(AtmosphereSystem.get_pressure_pa(60000.0, planet), 0.0, 1e-9, "Pressió nul·la a 60 km")
	_assert_near(AtmosphereSystem.get_mach_number(1000.0, 50000.0, planet), 0.0, 1e-9, "Mach nul al buit")


func _test_propulsion_and_mass_properties() -> void:
	var eng_sl: Dictionary = PropulsionSystem.compute_engine_performance(
		SimConfig.ATMOSPHERE_SEA_LEVEL_PRESSURE_PA, 1.0, SimConfig.ROCKET_FUEL_MASS_KG
	)
	var eng_vac: Dictionary = PropulsionSystem.compute_engine_performance(
		0.0, 1.0, SimConfig.ROCKET_FUEL_MASS_KG
	)
	var eng_empty: Dictionary = PropulsionSystem.compute_engine_performance(
		0.0, 1.0, 0.0
	)

	_assert_near(float(eng_sl["thrust_n"]), 180000.0, 0.1, "Empenta a nivell del mar (180 kN)")
	_assert_near(float(eng_vac["thrust_n"]), 200000.0, 0.1, "Empenta al buit (200 kN)")
	_assert_near(float(eng_sl["isp_s"]), 270.0, 0.01, "Isp a nivell del mar (270 s)")
	_assert_near(float(eng_vac["isp_s"]), 300.0, 0.01, "Isp al buit (300 s)")
	_assert_near(float(eng_sl["mass_flow_kg_s"]), float(eng_vac["mass_flow_kg_s"]), 0.01, "Cabal màssic constant SL vs VAC")
	_assert_true(not bool(eng_empty["active"]) and float(eng_empty["thrust_n"]) == 0.0, "Motor apagat sense combustible")

	var burn_s: float = PropulsionSystem.compute_burn_time_remaining_s(
		SimConfig.ROCKET_FUEL_MASS_KG, float(eng_sl["mass_flow_kg_s"])
	)
	_assert_near(burn_s, 102.97, 0.05, "Temps de cremat total ~102.97 s")

	var dv_vac: float = PropulsionSystem.compute_delta_v_remaining_mps(
		SimConfig.ROCKET_FUEL_MASS_KG, SimConfig.ROCKET_DRY_MASS_KG, SimConfig.ROCKET_ISP_VAC_S
	)
	_assert_near(dv_vac, 3542.08, 0.5, "Delta-v total al buit (Tsiolkovsky)")

	var mp_wet_fins: Dictionary = PropulsionSystem.compute_mass_properties(SimConfig.ROCKET_FUEL_MASS_KG, true)
	var mp_wet_nofins: Dictionary = PropulsionSystem.compute_mass_properties(SimConfig.ROCKET_FUEL_MASS_KG, false)
	var mp_dry_fins: Dictionary = PropulsionSystem.compute_mass_properties(0.0, true)

	_assert_near(float(mp_wet_fins["total_mass_kg"]), 10000.0, 0.1, "Massa humida 10.000 kg")
	_assert_near(float(mp_dry_fins["total_mass_kg"]), 3000.0, 0.1, "Massa seca 3.000 kg")
	_assert_near(float(mp_wet_fins["com_from_base_m"]), 5.465, 0.01, "CoM humit 5.465 m")
	_assert_near(float(mp_wet_fins["cop_from_base_m"]), 2.840, 0.01, "CoP amb aletes 2.840 m")
	_assert_true(float(mp_wet_fins["static_margin_m"]) > 0.0, "Estable amb aletes (SM > 0)")
	_assert_true(float(mp_wet_nofins["static_margin_m"]) < 0.0, "Inestable sense aletes (SM < 0)")


func _test_aerodynamics_and_stability() -> void:
	var planet: CelestialBodyData = _make_planet()
	_assert_near(AerodynamicsSystem.get_transonic_cd_multiplier(0.5), 1.0, 1e-6, "Sense wave drag a Mach 0.5")
	_assert_near(AerodynamicsSystem.get_transonic_cd_multiplier(1.02), 1.22, 0.001, "Pic transònic a Mach 1.02")
	_assert_near(AerodynamicsSystem.get_transonic_cd_multiplier(2.0), 1.0, 1e-6, "Sense wave drag a Mach 2.0")

	var mp_fins: Dictionary = PropulsionSystem.compute_mass_properties(SimConfig.ROCKET_FUEL_MASS_KG, true)
	var mp_nofins: Dictionary = PropulsionSystem.compute_mass_properties(SimConfig.ROCKET_FUEL_MASS_KG, false)
	var vel_up: Vec2D = Vec2D.new(0.0, -300.0)
	var tilted_rot: float = deg_to_rad(15.0)

	var aero_stable: Dictionary = AerodynamicsSystem.compute_aero_state(
		vel_up, tilted_rot, 0.0, 2000.0,
		float(mp_fins["total_mass_kg"]),
		float(mp_fins["static_margin_m"]),
		float(mp_fins["cn_total"]),
		float(mp_fins["moment_of_inertia_kg_m2"]),
		SimConfig.FIXED_PHYSICS_DT, planet
	)
	var aero_unstable: Dictionary = AerodynamicsSystem.compute_aero_state(
		vel_up, tilted_rot, 0.0, 2000.0,
		float(mp_nofins["total_mass_kg"]),
		float(mp_nofins["static_margin_m"]),
		float(mp_nofins["cn_total"]),
		float(mp_nofins["moment_of_inertia_kg_m2"]),
		SimConfig.FIXED_PHYSICS_DT, planet
	)

	_assert_true(float(aero_stable["drag_force_n"]) > 0.0, "Resistència aerodinàmica positiva a 2 km")
	_assert_true(float(aero_stable["aero_ang_accel_rad_s2"]) < 0.0, "Parell restaurador cap al prograd amb aletes")
	_assert_true(float(aero_unstable["aero_ang_accel_rad_s2"]) > 0.0, "Parell desestabilitzador sense aletes")

	var aero_vac: Dictionary = AerodynamicsSystem.compute_aero_state(
		Vec2D.new(0.0, -1500.0), tilted_rot, 0.0, 60000.0,
		3000.0, 2.7, 10.0, 30000.0, SimConfig.FIXED_PHYSICS_DT, planet
	)
	_assert_near(float(aero_vac["drag_force_n"]), 0.0, 1e-6, "Zero drag fora de l'atmosfera (60 km)")
	_assert_near(float(aero_vac["heating_ratio"]), 0.0, 1e-6, "Zero escalfament fora de l'atmosfera")


func _test_trajectory_predictor() -> void:
	var planet: CelestialBodyData = _make_planet()
	var r_orb: float = SimConfig.PLANET_RADIUS_M + 80000.0
	var v_circ: float = sqrt(planet.mu / r_orb)

	var body_orb: SimBody = SimBody.new(&"test_orb")
	body_orb.bottom_offset_m = 0.0
	body_orb.position_m = Vec2D.new(0.0, -r_orb)
	body_orb.velocity_mps = Vec2D.new(v_circ, 0.0)
	body_orb.is_grounded = false
	body_orb.aero_enabled = true
	body_orb.mass_kg = 3000.0

	var traj_orb: Dictionary = TrajectoryPredictor.predict(body_orb, planet, true)
	_assert_true(int(traj_orb["type"]) == TrajectoryPredictor.TrajectoryType.ORBIT, "Òrbita circular classificada com ORBIT")
	_assert_near(float(traj_orb["eccentricity"]), 0.0, 0.005, "Excentricitat gairebé nul·la en òrbita circular")
	_assert_near(float(traj_orb["periapsis_alt_m"]), 80000.0, 100.0, "Periapsi a ~80 km")

	var v_esc: float = sqrt(2.0 * planet.mu / r_orb) * 1.15
	body_orb.velocity_mps = Vec2D.new(v_esc, 0.0)
	var traj_esc: Dictionary = TrajectoryPredictor.predict(body_orb, planet, false)
	_assert_true(int(traj_esc["type"]) == TrajectoryPredictor.TrajectoryType.ESCAPE, "Trajectòria hiperbòlica classificada com ESCAPE")

	body_orb.position_m = Vec2D.new(0.0, -(SimConfig.PLANET_RADIUS_M + 10000.0))
	body_orb.velocity_mps = Vec2D.new(120.0, -400.0)
	var traj_sub: Dictionary = TrajectoryPredictor.predict(body_orb, planet, true)
	_assert_true(int(traj_sub["type"]) == TrajectoryPredictor.TrajectoryType.SUBORBITAL, "Vol atmosfèric classificat com SUBORBITAL")
	_assert_true(bool(traj_sub["has_impact"]), "Predicció suborbital calcula punt d'impacte")


func _test_physics_world_integration() -> void:
	var planet: CelestialBodyData = _make_planet()
	var world: PhysicsWorld = PhysicsWorld.new()
	world.add_celestial_body(planet)

	var rocket: SimBody = SimBody.new(&"test_rocket")
	rocket.dry_mass_kg = SimConfig.ROCKET_DRY_MASS_KG
	rocket.max_fuel_mass_kg = SimConfig.ROCKET_FUEL_MASS_KG
	rocket.fuel_mass_kg = 50.0
	rocket.bottom_offset_m = SimConfig.ROCKET_BOTTOM_OFFSET_M
	rocket.align_to_radial_up = false
	rocket.auto_update_thrust_vector = true
	rocket.propulsion_enabled = true
	rocket.aero_enabled = true
	rocket.has_fins = true
	rocket.throttle = 1.0
	rocket.rotation_rad = 0.0
	rocket.position_m = Vec2D.new(0.0, -(planet.radius_m + rocket.bottom_offset_m))
	rocket.velocity_mps = Vec2D.zero()
	rocket.is_grounded = true
	rocket.grounded_body = planet
	rocket.sync_mass_properties()

	var depleted_fired: Array[bool] = [false]
	world.fuel_exhausted.connect(func(b: SimBody) -> void:
		if b == rocket:
			depleted_fired[0] = true
	)
	world.register_body(rocket)
	world.refresh_body_gravity(rocket)

	var start_y: float = rocket.position_m.y
	for _i: int in range(60):
		world.step(SimConfig.FIXED_PHYSICS_DT)

	_assert_true(rocket.position_m.y < start_y, "PhysicsWorld.step() eleva el coet amb empenta")
	_assert_true(rocket.fuel_depleted and depleted_fired[0], "PhysicsWorld emet fuel_exhausted en esgotar el combustible")
	_assert_near(rocket.fuel_mass_kg, 0.0, 1e-6, "Combustible clamped a 0 kg després d'esgotar-se")
	_assert_near(rocket.current_thrust_n, 0.0, 1e-4, "Empenta nul·la després d'esgotar combustible")
	world.free()


func _test_impact_classification() -> void:
	_assert_true(PenguinRocket.classify_impact(3.2, 5.0) == PenguinRocket.ImpactOutcome.SAFE_LANDING, "Aterrament segur (<5 m/s, <=18°)")
	_assert_true(PenguinRocket.classify_impact(8.5, 10.0) == PenguinRocket.ImpactOutcome.DAMAGED_LANDING, "Aterrament amb danys (5-12 m/s)")
	_assert_true(PenguinRocket.classify_impact(4.0, 25.0) == PenguinRocket.ImpactOutcome.DAMAGED_LANDING, "Aterrament amb danys per inclinació")
	_assert_true(PenguinRocket.classify_impact(15.0, 0.0) == PenguinRocket.ImpactOutcome.DESTROYED, "Destruït (>12 m/s)")
	_assert_true(PenguinRocket.classify_impact(5.0, 60.0) == PenguinRocket.ImpactOutcome.DESTROYED, "Destruït per bolcada severa (>50°)")
