class_name MainWorld
extends Node
## Composition root for Penguin Space Agency (v0.03 — Atmosphere, Fuel, Aero & Trajectory).

@onready var physics_world: PhysicsWorld = $PhysicsWorld
@onready var orbital_camera: OrbitalCamera = $OrbitalCamera
@onready var touch_controller: TouchCameraController = $TouchCameraController

@onready var starfield_rect: ColorRect = $SkyLayer/StarfieldRect
@onready var atmosphere_rect: ColorRect = $SkyLayer/AtmosphereRect
@onready var atmosphere_renderer: AtmosphereRenderer = $AtmosphereRenderer

@onready var planet_renderer: PlanetRenderer = $WorldLayer/PlanetRenderer
@onready var launchpad_renderer: LaunchpadRenderer = $WorldLayer/LaunchpadRenderer
@onready var cloud_renderer: CloudLayerRenderer = $WorldLayer/CloudLayerRenderer
@onready var trajectory_renderer: TrajectoryRenderer = $WorldLayer/TrajectoryRenderer
@onready var test_probe: TestProbe = $WorldLayer/TestProbe
@onready var penguin_rocket: PenguinRocket = $WorldLayer/PenguinRocket

@onready var flight_hud: FlightHud = $UiLayer/FlightHud
@onready var debug_hud: DebugHud = $UiLayer/DebugHud

var planet: CelestialBodyData = null
var use_test_probe_mode: bool = false
var show_trajectory: bool = true

var _touch_rot_left: bool = false
var _touch_rot_right: bool = false
var _fuel_alert_timer: float = 0.0


func _toggle_ui() -> void:
	var ui := $UiLayer as CanvasLayer
	ui.visible = not ui.visible
	_eye.modulate.a = 0.45 if ui.visible else 0.12
	_quality_button.visible = ui.visible
	trajectory_renderer.visible = ui.visible
	_touch_rot_left = false
	_touch_rot_right = false


func _add_eye_button() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_eye = Button.new()
	_eye.text = "◉"
	_eye.focus_mode = Control.FOCUS_NONE
	_eye.custom_minimum_size = Vector2(72, 72)
	_eye.modulate.a = 0.45
	layer.add_child(_eye)
	_eye.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_eye.pressed.connect(_toggle_ui)
	var q := Button.new()
	_quality_button = q
	q.text = ["LOW", "MEDIUM", "HIGH"][SimConfig.quality]
	q.focus_mode = Control.FOCUS_NONE
	q.modulate.a = 0.7
	layer.add_child(q)
	q.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	q.position.y += 80
	q.pressed.connect(func() -> void:
		SimConfig.quality = (SimConfig.quality + 2) % 3
		q.text = ["LOW", "MEDIUM", "HIGH"][SimConfig.quality]
		($PostLayer/PostRect.material as ShaderMaterial).set_shader_parameter("u_bloom", [0.0, 0.2, 0.35][SimConfig.quality])
		$PostLayer.visible = SimConfig.quality > 0)
	_eye.tooltip_text = "Mode cinematogràfic (F10)"
	q.tooltip_text = "Qualitat gràfica"


var _eye: Button
var _quality_button: Button


func _ready() -> void:
	_add_eye_button()
	planet = CelestialBodyData.new(
		SimConfig.PLANET_ID,
		SimConfig.PLANET_NAME,
		Vec2D.zero(),
		SimConfig.PLANET_RADIUS_M,
		SimConfig.SURFACE_GRAVITY_MPS2,
		SimConfig.ATMOSPHERE_HEIGHT_M
	)
	physics_world.add_celestial_body(planet)

	penguin_rocket.setup(physics_world, planet, orbital_camera.origin)
	test_probe.setup(physics_world, planet, orbital_camera.origin)
	_set_vehicle_mode(false)

	orbital_camera.setup(planet, penguin_rocket.sim_body)
	orbital_camera.focus_rocket_launch(true)
	touch_controller.setup(orbital_camera)

	atmosphere_renderer.setup(starfield_rect, atmosphere_rect, planet, orbital_camera.origin)
	planet_renderer.setup(planet, orbital_camera.origin)
	launchpad_renderer.setup(planet, orbital_camera.origin)
	cloud_renderer.setup(planet, orbital_camera.origin)
	trajectory_renderer.setup(planet, orbital_camera.origin)
	trajectory_renderer.set_trajectory_visible(show_trajectory)

	debug_hud.visible = false
	_connect_all_signals()

	var warp_bar := TimeWarpBar.new()
	$UiLayer.add_child(warp_bar)
	warp_bar.setup(physics_world.time_warp)
	warp_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	warp_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	warp_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	warp_bar.offset_bottom = -110.0
	warp_bar.offset_top = -184.0
	physics_world.time_warp.level_changed.connect(func(_level: float) -> void:
		flight_hud.set_paused_state(physics_world.paused)
		debug_hud.set_paused_state(physics_world.paused))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F10:
		_toggle_ui()
		return
	if event is InputEventKey and event.pressed and not event.echo and _handle_time_key(event as InputEventKey):
		return
	if event is InputEventKey:
		var ev: InputEventKey = event as InputEventKey
		if ev.pressed and not ev.echo and ev.keycode == KEY_V:
			show_trajectory = not show_trajectory
			trajectory_renderer.set_trajectory_visible(show_trajectory)
			flight_hud.set_trajectory_toggle_state(show_trajectory)


func _handle_time_key(ev: InputEventKey) -> bool:
	var warp: TimeWarp = physics_world.time_warp
	# unicode covers layouts where "+" and "-" sit on other physical keys.
	if ev.keycode in [KEY_PLUS, KEY_EQUAL, KEY_KP_ADD] or ev.unicode == 43:
		warp.faster()
	elif ev.keycode in [KEY_MINUS, KEY_KP_SUBTRACT] or ev.unicode == 45:
		warp.slower()
	elif ev.keycode in [KEY_1, KEY_KP_1]:
		warp.set_real_time()
	else:
		return false
	return true


func _connect_all_signals() -> void:
	penguin_rocket.state_changed.connect(_on_rocket_state_changed)
	penguin_rocket.countdown_tick.connect(_on_countdown_tick)
	penguin_rocket.liftoff_triggered.connect(_on_liftoff_triggered)
	penguin_rocket.flight_ended.connect(_on_flight_ended)
	penguin_rocket.throttle_changed.connect(flight_hud.set_throttle_display)
	penguin_rocket.sas_changed.connect(flight_hud.set_sas_state)
	penguin_rocket.fuel_exhausted_triggered.connect(_on_fuel_exhausted)

	flight_hud.pause_toggled.connect(_on_pause_toggled)
	flight_hud.reset_pressed.connect(_on_reset_requested)
	flight_hud.recenter_pressed.connect(_on_recenter_pressed)
	flight_hud.planet_view_pressed.connect(_on_planet_view_pressed)
	flight_hud.launchpad_view_pressed.connect(_on_launchpad_view_pressed)
	flight_hud.launch_button_pressed.connect(_on_launch_action_requested)
	flight_hud.throttle_changed_by_user.connect(_on_throttle_changed_by_user)
	flight_hud.cutoff_pressed.connect(_on_engine_cutoff_requested)
	flight_hud.rotate_left_changed.connect(func(held: bool) -> void: _touch_rot_left = held)
	flight_hud.rotate_right_changed.connect(func(held: bool) -> void: _touch_rot_right = held)
	flight_hud.sas_toggled.connect(_on_sas_toggle_requested)
	flight_hud.debug_panel_toggled.connect(func(show_dbg: bool) -> void: debug_hud.visible = show_dbg)
	flight_hud.camera_shake_toggled.connect(func(enabled: bool) -> void: orbital_camera.set_shake_enabled(enabled))
	flight_hud.vehicle_mode_toggled.connect(_set_vehicle_mode)
	flight_hud.trajectory_toggled.connect(_on_trajectory_toggled)
	flight_hud.aero_toggled.connect(func(enabled: bool) -> void: penguin_rocket.set_aero_enabled(enabled))
	flight_hud.fins_toggled.connect(func(enabled: bool) -> void: penguin_rocket.set_fins_enabled(enabled))
	flight_hud.debug_vectors_toggled.connect(func(show_vecs: bool) -> void: penguin_rocket.set_debug_vectors_visible(show_vecs))

	debug_hud.spawn_altitude_selected.connect(_on_probe_spawn_altitude_selected)
	debug_hud.reset_pressed.connect(_on_reset_requested)
	debug_hud.pause_toggled.connect(_on_pause_toggled)
	debug_hud.recenter_pressed.connect(_on_recenter_pressed)
	debug_hud.planet_view_pressed.connect(_on_planet_view_pressed)
	debug_hud.launchpad_view_pressed.connect(_on_launchpad_view_pressed)

	touch_controller.reset_requested.connect(_on_reset_requested)
	touch_controller.pause_toggle_requested.connect(_on_pause_toggled)
	touch_controller.engine_cutoff_requested.connect(_on_engine_cutoff_requested)
	touch_controller.full_throttle_requested.connect(_on_full_throttle_requested)
	touch_controller.sas_toggle_requested.connect(_on_sas_toggle_requested)
	touch_controller.launch_action_requested.connect(_on_launch_action_requested)

	orbital_camera.follow_state_changed.connect(_on_camera_follow_changed)


func _set_vehicle_mode(probe_mode: bool) -> void:
	use_test_probe_mode = probe_mode
	physics_world.time_warp.set_real_time()
	penguin_rocket.visible = not probe_mode
	penguin_rocket.sim_body.active = not probe_mode
	test_probe.visible = probe_mode
	test_probe.sim_body.active = probe_mode
	flight_hud.set_rocket_controls_visible(not probe_mode)
	trajectory_renderer.clear_data()

	if probe_mode:
		orbital_camera.clear_shake()
		flight_hud.set_warning_banner("", &"none")
		test_probe.spawn_at_altitude(test_probe.current_spawn_altitude_m, physics_world)
		orbital_camera.set_follow_target(test_probe.sim_body, true)
		_apply_probe_zoom(test_probe.current_spawn_altitude_m, false)
	else:
		_fuel_alert_timer = 0.0
		penguin_rocket.reset_to_launchpad()
		orbital_camera.set_follow_target(penguin_rocket.sim_body, false)
		orbital_camera.focus_rocket_launch(false)


func _process(delta: float) -> void:
	if _fuel_alert_timer > 0.0:
		_fuel_alert_timer = maxf(_fuel_alert_timer - delta, 0.0)

	if not use_test_probe_mode:
		_process_rocket_continuous_inputs(delta)
		if physics_world.paused:
			orbital_camera.set_continuous_shake(0.0)
		else:
			orbital_camera.set_continuous_shake(penguin_rocket.get_ignition_shake_intensity_px())
	else:
		orbital_camera.set_continuous_shake(0.0)

	orbital_camera.update_camera(delta)

	atmosphere_renderer.update_visuals(delta)
	planet_renderer.update_visuals(delta)
	launchpad_renderer.update_visuals(delta)
	cloud_renderer.update_visuals(delta)

	if use_test_probe_mode:
		test_probe.update_visuals(delta)
		trajectory_renderer.clear_data()
	else:
		penguin_rocket.update_visuals(delta, physics_world.paused)
		trajectory_renderer.update_data(
			penguin_rocket.last_trajectory,
			penguin_rocket.flight_trail_m,
			penguin_rocket.sim_body,
			true
		)

	_update_huds()


func _process_rocket_continuous_inputs(delta: float) -> void:
	if physics_world.paused:
		penguin_rocket.set_torque_input(0.0)
		return

	var th_delta: float = 0.0
	if Input.is_physical_key_pressed(KEY_W):
		th_delta += SimConfig.KEYBOARD_THROTTLE_RATE_PER_S * delta
	if Input.is_physical_key_pressed(KEY_S):
		th_delta -= SimConfig.KEYBOARD_THROTTLE_RATE_PER_S * delta
	if absf(th_delta) > 0.0:
		penguin_rocket.adjust_throttle(th_delta)

	var rot_cmd: float = 0.0
	if _touch_rot_left or Input.is_physical_key_pressed(KEY_A):
		rot_cmd -= 1.0
	if _touch_rot_right or Input.is_physical_key_pressed(KEY_D):
		rot_cmd += 1.0
	penguin_rocket.set_torque_input(rot_cmd)


func _update_huds() -> void:
	var fps: float = Engine.get_frames_per_second()
	if not use_test_probe_mode:
		flight_hud.update_telemetry(
			penguin_rocket.get_altitude_m(),
			penguin_rocket.get_vertical_speed_mps(),
			penguin_rocket.get_horizontal_speed_mps(),
			penguin_rocket.flight_time_s,
			penguin_rocket.get_local_tilt_rad(),
			penguin_rocket.sim_body.angular_velocity_rad_s,
			penguin_rocket.is_sas_enabled(),
			penguin_rocket.get_current_thrust_n(),
			penguin_rocket.get_instant_twr(),
			penguin_rocket.throttle
		)
		var v03: Dictionary = penguin_rocket.get_v03_telemetry()
		flight_hud.update_v03_telemetry(v03)
		_refresh_warning_banner(v03)

		if debug_hud.visible:
			debug_hud.update_telemetry(
				penguin_rocket.get_altitude_m(),
				penguin_rocket.get_speed_mps(),
				penguin_rocket.get_gravity_mps2(),
				penguin_rocket.get_distance_to_center_m(),
				fps,
				orbital_camera.get_pixels_per_meter(),
				orbital_camera.get_visible_height_m(),
				penguin_rocket.sim_body.is_grounded,
				penguin_rocket.impact_speed_mps
			)
	else:
		var alt: float = test_probe.get_altitude_m()
		flight_hud.update_telemetry(
			alt,
			-test_probe.get_speed_mps(),
			0.0,
			test_probe.sim_body.fall_time_s,
			0.0,
			0.0,
			true,
			0.0,
			0.0,
			0.0
		)
		flight_hud.set_warning_banner("", &"none")
		if debug_hud.visible:
			debug_hud.update_telemetry(
				alt,
				test_probe.get_speed_mps(),
				test_probe.get_gravity_mps2(),
				test_probe.get_distance_to_center_m(),
				fps,
				orbital_camera.get_pixels_per_meter(),
				orbital_camera.get_visible_height_m(),
				test_probe.sim_body.is_grounded,
				test_probe.sim_body.last_impact_speed_mps
			)


func _refresh_warning_banner(v03: Dictionary) -> void:
	var heat: float = float(v03.get("heating_ratio", 0.0))
	var fuel_ratio: float = float(v03.get("fuel_ratio", 1.0))
	var depleted: bool = bool(v03.get("fuel_depleted", false))
	var sm: float = float(v03.get("static_margin_m", 1.0))
	var fstate: int = penguin_rocket.flight_state

	if fstate == PenguinRocket.FlightState.DESTROYED:
		flight_hud.set_warning_banner("", &"none")
		return

	if _fuel_alert_timer > 0.0 or (depleted and fstate == PenguinRocket.FlightState.FLIGHT):
		flight_hud.set_warning_banner("COMBUSTIBLE ESGOTAT", &"alert")
	elif heat >= 0.45:
		flight_hud.set_warning_banner("CALOR AERODINÀMICA ELEVADA (%.0f%%)" % (minf(heat, 1.5) * 100.0), &"alert")
	elif sm < 0.0 and fstate == PenguinRocket.FlightState.FLIGHT:
		flight_hud.set_warning_banner("INESTABLE: SENSE ALETES (SM %.2f m)" % sm, &"warn")
	elif fuel_ratio <= 0.15 and fuel_ratio > 0.0 and fstate == PenguinRocket.FlightState.FLIGHT:
		flight_hud.set_warning_banner("RESERVA DE COMBUSTIBLE (%.0f%%)" % (fuel_ratio * 100.0), &"warn")
	else:
		flight_hud.set_warning_banner("", &"none")


func _on_rocket_state_changed(new_state: int) -> void:
	flight_hud.set_flight_state(new_state)


func _on_countdown_tick(label_text: String, _remaining_s: float) -> void:
	flight_hud.set_countdown_text(label_text)


func _on_liftoff_triggered() -> void:
	orbital_camera.recenter_on_target(22.0)
	orbital_camera.trigger_shake_burst(SimConfig.IGNITION_SHAKE_INTENSITY_PX * 1.4, 0.85)


func _on_fuel_exhausted() -> void:
	_fuel_alert_timer = 3.0
	orbital_camera.trigger_shake_burst(4.0, 0.25)


func _on_trajectory_toggled(enabled: bool) -> void:
	show_trajectory = enabled
	trajectory_renderer.set_trajectory_visible(enabled)


func _on_flight_ended(report: Dictionary) -> void:
	var outcome: int = int(report.get("outcome", PenguinRocket.ImpactOutcome.NONE))
	if outcome == PenguinRocket.ImpactOutcome.DESTROYED:
		orbital_camera.trigger_shake_burst(SimConfig.EXPLOSION_SHAKE_INTENSITY_PX, SimConfig.EXPLOSION_SHAKE_DURATION_S)
	elif outcome == PenguinRocket.ImpactOutcome.DAMAGED_LANDING:
		orbital_camera.trigger_shake_burst(7.0, 0.35)
	flight_hud.show_flight_report(report)


func _on_launch_action_requested() -> void:
	if use_test_probe_mode or physics_world.paused:
		return
	penguin_rocket.toggle_launch_countdown()


func _on_throttle_changed_by_user(value: float) -> void:
	if use_test_probe_mode:
		return
	penguin_rocket.set_throttle(value)


func _on_engine_cutoff_requested() -> void:
	if use_test_probe_mode:
		return
	penguin_rocket.cut_engine()


func _on_full_throttle_requested() -> void:
	if use_test_probe_mode:
		return
	penguin_rocket.set_full_throttle()


func _on_sas_toggle_requested() -> void:
	if use_test_probe_mode:
		return
	penguin_rocket.toggle_sas()


func _on_probe_spawn_altitude_selected(altitude_m: float) -> void:
	if not use_test_probe_mode:
		_set_vehicle_mode(true)
	physics_world.time_warp.set_real_time()
	test_probe.spawn_at_altitude(altitude_m, physics_world)
	orbital_camera.recenter_on_target()
	_apply_probe_zoom(altitude_m, false)


func _on_reset_requested() -> void:
	physics_world.time_warp.set_real_time()
	_fuel_alert_timer = 0.0
	flight_hud.hide_flight_report()
	flight_hud.set_countdown_text("")
	flight_hud.set_warning_banner("", &"none")
	flight_hud.release_hold_buttons()
	_touch_rot_left = false
	_touch_rot_right = false
	orbital_camera.clear_shake()
	trajectory_renderer.clear_data()

	if use_test_probe_mode:
		test_probe.spawn_at_altitude(test_probe.current_spawn_altitude_m, physics_world)
		orbital_camera.recenter_on_target()
		_apply_probe_zoom(test_probe.current_spawn_altitude_m, false)
	else:
		penguin_rocket.reset_to_launchpad()
		orbital_camera.set_follow_target(penguin_rocket.sim_body, false)
		orbital_camera.focus_rocket_launch(false)


func _on_pause_toggled() -> void:
	physics_world.time_warp.toggle_pause()


func _on_recenter_pressed() -> void:
	orbital_camera.recenter_on_target()


func _on_planet_view_pressed() -> void:
	orbital_camera.focus_full_planet()


func _on_launchpad_view_pressed() -> void:
	orbital_camera.focus_launchpad()


func _on_camera_follow_changed(centered: bool) -> void:
	flight_hud.set_camera_centered_state(centered)
	debug_hud.set_camera_centered_state(centered)


func _apply_probe_zoom(altitude_m: float, immediate: bool) -> void:
	var target_ppm: float = SimConfig.DEFAULT_PIXELS_PER_METER
	if altitude_m <= 150.0:
		target_ppm = 10.0
	elif altitude_m <= 1500.0:
		target_ppm = 1.6
	elif altitude_m <= 15000.0:
		target_ppm = 0.18
	else:
		target_ppm = 0.0042

	if immediate:
		orbital_camera.set_zoom_immediate(target_ppm)
	else:
		orbital_camera.set_target_zoom(target_ppm)
