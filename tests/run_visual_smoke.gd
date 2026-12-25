extends SceneTree
## Scene-level regression smoke test. Run after importing the project:
## godot --headless --path . --script res://tests/run_visual_smoke.gd
## On a graphical machine, omit --headless and append -- --captures for real PNGs.
var _errors: int = 0
var _passed: int = 0
var _main: MainWorld
var _captures: bool = false

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("[OK] ", message)
	else:
		_errors += 1
		push_error("[FAIL] " + message)

func _advance(seconds: float) -> void:
	# Step the existing physics world at its normal 60 Hz. Never change global time scale.
	for i: int in range(int(round(seconds * 60.0))):
		_main.physics_world.step(1.0 / 60.0)
		_main._process(1.0 / 60.0)

func _settle(name: String) -> void:
	# Drawing notifications are serviced on successive frames. Screenshots require
	# a real renderer; the dummy headless renderer is not a visual validation.
	await process_frame
	await process_frame
	await process_frame
	if _captures:
		await RenderingServer.frame_post_draw
		var path: String = "user://visual_validation/%s.png" % name
		var img: Image = root.get_texture().get_image()
		if img == null or img.is_empty():
			push_error("No framebuffer: " + name)
			_errors += 1
		else:
			var err: Error = img.save_png(path)
			_check(err == OK, "Captura " + ProjectSettings.globalize_path(path))

func _set_camera(altitude_m: float, ppm: float, arc_m: float = 0.0) -> void:
	var pos_m: Vec2D = _main.planet.position_m.add(Vec2D.from_polar_north(_main.planet.radius_m + altitude_m, arc_m / _main.planet.radius_m))
	_main.orbital_camera.origin.update_state(pos_m, ppm, root.get_visible_rect().size)
	_main.atmosphere_renderer.update_visuals(1.0 / 60.0)
	_main.planet_renderer.update_visuals(1.0 / 60.0)
	_main.cloud_renderer.update_visuals(1.0 / 60.0)
	_main.launchpad_renderer.update_visuals(1.0 / 60.0)
	_main.penguin_rocket.update_visuals(1.0 / 60.0, true)

func _run() -> void:
	print("=== PSA 0.03.1 — prova d'integració gràfica ===")
	_captures = "--captures" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	if _captures:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://visual_validation"))
	_main = load("res://scenes/main.tscn").instantiate() as MainWorld
	root.add_child(_main)
	_main.set_process(false)
	_main.physics_world.set_physics_process(false)
	var rocket: PenguinRocket = _main.penguin_rocket
	var pad: LaunchpadRenderer = _main.launchpad_renderer
	var fx: RocketEffects = rocket.effects_node
	_check(rocket.sim_body != null and rocket.flight_state == PenguinRocket.FlightState.PRELAUNCH, "Escena principal i coet inicialitzats")
	_main._process(1.0 / 60.0)
	await _settle("01_launchpad")
	_main._toggle_ui()
	_check(not _main.flight_hud.is_visible_in_tree() and not _main.trajectory_renderer.visible and _main._eye.is_visible_in_tree(), "Mode cinematogràfic conserva el control de retorn")
	_main._toggle_ui()
	_check(_main.flight_hud.is_visible_in_tree() and _main.trajectory_renderer.visible, "HUD i trajectòria recuperats")
	rocket.start_countdown()
	_advance(1.8)
	await _settle("02_countdown")
	_check(pad._retract > 0.6 and pad._purge > 0.6, "Braços i purga durant compte enrere")
	rocket.cancel_countdown()
	_advance(1.8)
	_check(pad._retract < 0.05 and rocket.flight_state == PenguinRocket.FlightState.PRELAUNCH, "Cancel·lació restaura els braços")
	rocket.start_countdown()
	_advance(3.35)
	await _settle("03_ignition")
	_check(rocket.flight_state == PenguinRocket.FlightState.FLIGHT and fx._flame_throttle > 0.5 and fx._smoke.size() > 0, "Ignició, vapor i flama")
	_advance(5.5)
	_check(rocket.get_altitude_m() > 30.0 and rocket.get_fuel_ratio() < 1.0, "Ascens i consum real del motor")
	rocket.cut_engine()
	_advance(0.35)
	_check(fx._flame_throttle < 0.01, "Apagada visual del motor")
	# Altitudes and zoom levels are test-camera views, not claims of a flown trajectory.
	rocket.reset_to_launchpad()
	for spec: Array in [[50.0, 5.0], [1000.0, 0.32], [10000.0, 0.055], [30000.0, 0.018], [50000.0, 0.012], [100000.0, 0.006]]:
		_set_camera(float(spec[0]), float(spec[1]))
		await _settle("alt_%06d_m" % int(spec[0]))
		_check(absf(_main.orbital_camera.origin.camera_pos_m.distance_to(_main.planet.position_m) - _main.planet.radius_m - float(spec[0])) < 0.01, "Càmera a %d m" % int(spec[0]))
	# Ocean, glacier and south lighthouse scenes exercise local renderer culling.
	_set_camera(40.0, 1.5, 245.0)
	await _settle("04_coast")
	_set_camera(40.0, 0.8, 2000.0)
	await _settle("05_island")
	_main.orbital_camera.origin.update_state(_main.planet.position_m, 0.0011, root.get_visible_rect().size)
	_main.planet_renderer.update_visuals(0.016)
	_main.atmosphere_renderer.update_visuals(0.016)
	await _settle("06_planet")
	_check(_main.planet_renderer._globe.visible, "Globus orbital visible")
	# Check all settings without changing the model.
	for quality: int in range(3):
		SimConfig.quality = quality
		_set_camera(8.5, 38.0)
		await _settle("quality_%d" % quality)
		_check(SimConfig.quality == quality and absf(_main.planet.radius_m - SimConfig.PLANET_RADIUS_M) < 0.001, "Qualitat %d sense canvis físics" % quality)
	SimConfig.quality = 2
	_set_camera(10.0, 25.0)
	fx.trigger_explosion(_main.planet.get_launchpad_position_m(), 37.0, 0.0, 0.6, 7500.0)
	fx.update_engine_state(0.16, 0.0, 0.0, _main.planet.get_launchpad_position_m(), 0.0, Vec2D.zero(), false, true, false)
	await _settle("07_impact")
	_check(fx._debris.size() > 0 and fx._explosions.size() > 0 and fx._blast_pos_m != null, "Impacte genera fragments, foc i flaix")
	fx.clear_effects()
	_check(fx._debris.is_empty() and fx._explosions.is_empty() and fx._blast_pos_m == null, "Reinici elimina efectes persistents")
	print("=== Resultat: %d OK | %d ERRORS ===" % [_passed, _errors])
	quit(1 if _errors > 0 else 0)
