class_name FlightHud
extends Control
## Main flight HUD for Penguin Space Agency (v0.03).
## Displays propulsion, fuel, atmospheric, aerodynamic, trajectory & orbital telemetry
## along with multitouch flight controls, v0.03 toggles, warnings, and post-flight report.

signal pause_toggled()
signal reset_pressed()
signal recenter_pressed()
signal planet_view_pressed()
signal launchpad_view_pressed()
signal launch_button_pressed()
signal throttle_changed_by_user(value: float)
signal cutoff_pressed()
signal rotate_left_changed(held: bool)
signal rotate_right_changed(held: bool)
signal sas_toggled()
signal debug_panel_toggled(show_dbg: bool)
signal camera_shake_toggled(enabled: bool)
signal vehicle_mode_toggled(probe_mode: bool)
signal trajectory_toggled(enabled: bool)
signal aero_toggled(enabled: bool)
signal fins_toggled(enabled: bool)
signal debug_vectors_toggled(show_vecs: bool)

@onready var val_altitude: Label = %ValAltitude
@onready var val_vspeed: Label = %ValVSpeed
@onready var val_hspeed: Label = %ValHSpeed
@onready var val_time: Label = %ValTime
@onready var val_state: Label = %ValState

@onready var val_fuel: Label = %ValFuel
@onready var fuel_bar: ProgressBar = %FuelBar
@onready var val_deltav: Label = %ValDeltaV
@onready var val_burn_time: Label = %ValBurnTime
@onready var val_mass: Label = %ValMass
@onready var val_isp: Label = %ValIsp

@onready var val_mach: Label = %ValMach
@onready var val_dyn_q: Label = %ValDynQ
@onready var val_atmo: Label = %ValAtmo
@onready var val_heat: Label = %ValHeat
@onready var val_drag: Label = %ValDrag
@onready var val_sm: Label = %ValSM

@onready var val_traj_type: Label = %ValTrajType
@onready var val_ap: Label = %ValAp
@onready var val_pe: Label = %ValPe
@onready var val_time_ap: Label = %ValTimeAp

@onready var warning_panel: PanelContainer = %WarningPanel
@onready var warning_label: Label = %WarningLabel
@onready var countdown_label: Label = %CountdownLabel

@onready var attitude_gauge: AttitudeGauge = %AttitudeGauge
@onready var val_thrust: Label = %ValThrust
@onready var val_twr: Label = %ValTwr
@onready var val_throttle: Label = %ValThrottle
@onready var throttle_slider: ThrottleSlider = %ThrottleSlider
@onready var btn_rotate_left: HoldTouchButton = %BtnRotateLeft
@onready var btn_rotate_right: HoldTouchButton = %BtnRotateRight

@onready var btn_launch: Button = %BtnLaunch
@onready var btn_cutoff: Button = %BtnCutoff
@onready var btn_sas: Button = %BtnSas

@onready var btn_pause: Button = %BtnPause
@onready var btn_reset: Button = %BtnReset
@onready var btn_recenter: Button = %BtnRecenter
@onready var btn_planet_view: Button = %BtnPlanetView
@onready var btn_pad_view: Button = %BtnPadView

@onready var btn_trajectory: Button = %BtnTrajectory
@onready var btn_aero: Button = %BtnAero
@onready var btn_fins: Button = %BtnFins
@onready var btn_vectors: Button = %BtnVectors
@onready var btn_shake: Button = %BtnShake
@onready var btn_debug_hud: Button = %BtnDebugHud
@onready var btn_vehicle_mode: Button = %BtnVehicleMode

@onready var rocket_controls_left: Control = %RocketControlsLeft
@onready var rocket_controls_right: Control = %RocketControlsRight
@onready var rocket_center_bar: Control = %RocketCenterBar
@onready var v03_telemetry_panel: Control = %V03TelemetryPanel

@onready var report_overlay: Control = %ReportOverlay
@onready var report_title: Label = %ReportTitle
@onready var report_summary: Label = %ReportSummary
@onready var btn_report_close: Button = %BtnReportClose
@onready var btn_report_retry: Button = %BtnReportRetry

var _paused: bool = false
var _sas_on: bool = true
var _traj_on: bool = true
var _aero_on: bool = true
var _fins_on: bool = true
var _vectors_on: bool = false
var _shake_on: bool = true
var _debug_on: bool = false
var _probe_mode: bool = false
var _cam_centered: bool = true
var _flight_state: int = PenguinRocket.FlightState.PRELAUNCH


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_styles()
	_connect_controls()

	warning_panel.visible = false
	countdown_label.visible = false
	report_overlay.visible = false

	set_flight_state(_flight_state)
	set_sas_state(_sas_on)
	set_trajectory_toggle_state(_traj_on)
	_refresh_toggle_labels()
	set_paused_state(false)
	set_camera_centered_state(true)


func _connect_controls() -> void:
	btn_pause.pressed.connect(func() -> void: pause_toggled.emit())
	btn_reset.pressed.connect(func() -> void: reset_pressed.emit())
	btn_recenter.pressed.connect(func() -> void: recenter_pressed.emit())
	btn_planet_view.pressed.connect(func() -> void: planet_view_pressed.emit())
	btn_pad_view.pressed.connect(func() -> void: launchpad_view_pressed.emit())

	btn_launch.pressed.connect(func() -> void: launch_button_pressed.emit())
	btn_cutoff.pressed.connect(func() -> void: cutoff_pressed.emit())
	btn_sas.pressed.connect(func() -> void: sas_toggled.emit())

	throttle_slider.throttle_user_changed.connect(func(v: float) -> void: throttle_changed_by_user.emit(v))
	btn_rotate_left.hold_state_changed.connect(func(h: bool) -> void: rotate_left_changed.emit(h))
	btn_rotate_right.hold_state_changed.connect(func(h: bool) -> void: rotate_right_changed.emit(h))

	btn_trajectory.pressed.connect(_on_btn_trajectory_pressed)
	btn_aero.pressed.connect(_on_btn_aero_pressed)
	btn_fins.pressed.connect(_on_btn_fins_pressed)
	btn_vectors.pressed.connect(_on_btn_vectors_pressed)
	btn_shake.pressed.connect(_on_btn_shake_pressed)
	btn_debug_hud.pressed.connect(_on_btn_debug_hud_pressed)
	btn_vehicle_mode.pressed.connect(_on_btn_vehicle_mode_pressed)

	btn_report_close.pressed.connect(func() -> void: hide_flight_report())
	btn_report_retry.pressed.connect(func() -> void:
		hide_flight_report()
		reset_pressed.emit()
	)


func _apply_styles() -> void:
	var panel_nodes: Array[Node] = [
		%TelemetryPanel,
		v03_telemetry_panel,
		%TopActionsPanel,
		%OptionsPanel,
		rocket_controls_left,
		rocket_controls_right,
		%ReportCard,
	]
	for n: Node in panel_nodes:
		if n is PanelContainer:
			var sb: StyleBoxFlat = StyleBoxFlat.new()
			sb.bg_color = Color(0.043, 0.098, 0.188, 0.86)
			sb.border_color = Color(0.329, 0.875, 0.788, 0.42)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(8)
			sb.content_margin_left = 10
			sb.content_margin_right = 10
			sb.content_margin_top = 8
			sb.content_margin_bottom = 8
			(n as PanelContainer).add_theme_stylebox_override("panel", sb)

	var fuel_bg: StyleBoxFlat = StyleBoxFlat.new()
	fuel_bg.bg_color = Color(0.025, 0.055, 0.11, 0.95)
	fuel_bg.set_corner_radius_all(4)
	fuel_bar.add_theme_stylebox_override("background", fuel_bg)
	_set_fuel_bar_color(SimConfig.COLOR_TURQUOISE)


func _set_fuel_bar_color(col: Color) -> void:
	var fuel_fill: StyleBoxFlat = StyleBoxFlat.new()
	fuel_fill.bg_color = col
	fuel_fill.set_corner_radius_all(4)
	fuel_bar.add_theme_stylebox_override("fill", fuel_fill)


func _refresh_toggle_labels() -> void:
	btn_trajectory.text = "Trajectòria [V]: %s" % ("SÍ" if _traj_on else "NO")
	btn_aero.text = "Aero: %s" % ("SÍ" if _aero_on else "NO")
	btn_fins.text = "Aletes: %s" % ("SÍ" if _fins_on else "NO")
	btn_vectors.text = "Vectors: %s" % ("SÍ" if _vectors_on else "NO")
	btn_shake.text = "Vibració: %s" % ("SÍ" if _shake_on else "NO")
	btn_debug_hud.text = "Debug: %s" % ("SÍ" if _debug_on else "NO")
	btn_vehicle_mode.text = "Mode: %s" % ("Sonda" if _probe_mode else "PENGUIN-1")


func _on_btn_trajectory_pressed() -> void:
	_traj_on = not _traj_on
	_refresh_toggle_labels()
	trajectory_toggled.emit(_traj_on)


func _on_btn_aero_pressed() -> void:
	_aero_on = not _aero_on
	_refresh_toggle_labels()
	aero_toggled.emit(_aero_on)


func _on_btn_fins_pressed() -> void:
	_fins_on = not _fins_on
	_refresh_toggle_labels()
	fins_toggled.emit(_fins_on)


func _on_btn_vectors_pressed() -> void:
	_vectors_on = not _vectors_on
	_refresh_toggle_labels()
	debug_vectors_toggled.emit(_vectors_on)


func _on_btn_shake_pressed() -> void:
	_shake_on = not _shake_on
	_refresh_toggle_labels()
	camera_shake_toggled.emit(_shake_on)


func _on_btn_debug_hud_pressed() -> void:
	_debug_on = not _debug_on
	_refresh_toggle_labels()
	debug_panel_toggled.emit(_debug_on)


func _on_btn_vehicle_mode_pressed() -> void:
	_probe_mode = not _probe_mode
	_refresh_toggle_labels()
	vehicle_mode_toggled.emit(_probe_mode)


func set_rocket_controls_visible(visible_controls: bool) -> void:
	_probe_mode = not visible_controls
	rocket_controls_left.visible = visible_controls
	rocket_controls_right.visible = visible_controls
	rocket_center_bar.visible = visible_controls
	v03_telemetry_panel.visible = visible_controls
	_refresh_toggle_labels()


func set_trajectory_toggle_state(enabled: bool) -> void:
	_traj_on = enabled
	_refresh_toggle_labels()


func set_throttle_display(value: float) -> void:
	var pct: float = clampf(value, 0.0, 1.0) * 100.0
	val_throttle.text = "%.0f%%" % pct
	throttle_slider.set_throttle_visual(value)


func set_sas_state(enabled: bool) -> void:
	_sas_on = enabled
	btn_sas.text = "SAS: %s" % ("ACTIU" if enabled else "OFF")
	btn_sas.modulate = SimConfig.COLOR_TURQUOISE if enabled else Color(1.0, 0.65, 0.40, 1.0)


func set_paused_state(paused: bool) -> void:
	_paused = paused
	btn_pause.text = "Reprendre" if paused else "Pausa"


func set_camera_centered_state(centered: bool) -> void:
	_cam_centered = centered
	btn_recenter.modulate = Color.WHITE if centered else SimConfig.COLOR_PSA_ORANGE


func set_flight_state(new_state: int) -> void:
	_flight_state = new_state
	match new_state:
		PenguinRocket.FlightState.PRELAUNCH:
			val_state.text = "PRE-LLANÇAMENT"
			val_state.modulate = SimConfig.COLOR_ICE_WHITE
			btn_launch.text = "LLANÇAR"
			btn_launch.disabled = false
		PenguinRocket.FlightState.COUNTDOWN:
			val_state.text = "COMPTE ENRERE"
			val_state.modulate = SimConfig.COLOR_PSA_ORANGE
			btn_launch.text = "CANCEL·LAR"
			btn_launch.disabled = false
		PenguinRocket.FlightState.FLIGHT:
			val_state.text = "EN VOL"
			val_state.modulate = SimConfig.COLOR_TURQUOISE
			btn_launch.text = "EN VOL"
			btn_launch.disabled = true
		PenguinRocket.FlightState.LANDED_SAFE:
			val_state.text = "ATERRATGE SEGUR"
			val_state.modulate = SimConfig.COLOR_SAFE_GREEN
			btn_launch.text = "ATERRAT"
			btn_launch.disabled = true
		PenguinRocket.FlightState.LANDED_DAMAGED:
			val_state.text = "AMB DANYS"
			val_state.modulate = SimConfig.COLOR_PSA_ORANGE
			btn_launch.text = "DANYAT"
			btn_launch.disabled = true
		PenguinRocket.FlightState.DESTROYED:
			val_state.text = "DESTRUÏT"
			val_state.modulate = SimConfig.COLOR_ALERT_RED
			btn_launch.text = "DESTRUÏT"
			btn_launch.disabled = true
		_:
			val_state.text = "DESCONEGUT"


func set_countdown_text(label_text: String) -> void:
	countdown_label.text = label_text
	countdown_label.visible = not label_text.is_empty()
	if label_text == "IGNICIÓ!":
		countdown_label.modulate = SimConfig.COLOR_PSA_ORANGE
	else:
		countdown_label.modulate = SimConfig.COLOR_ICE_WHITE


func set_warning_banner(text: String, level: StringName) -> void:
	if text.is_empty() or level == &"none":
		warning_panel.visible = false
		return

	warning_label.text = text
	warning_panel.visible = true

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6

	if level == &"alert":
		sb.bg_color = Color(0.28, 0.06, 0.08, 0.92)
		sb.border_color = SimConfig.COLOR_ALERT_RED
		warning_label.modulate = SimConfig.COLOR_ALERT_RED
	else:
		sb.bg_color = Color(0.28, 0.16, 0.04, 0.92)
		sb.border_color = SimConfig.COLOR_PSA_ORANGE
		warning_label.modulate = SimConfig.COLOR_PSA_ORANGE

	warning_panel.add_theme_stylebox_override("panel", sb)


func release_hold_buttons() -> void:
	btn_rotate_left.force_release()
	btn_rotate_right.force_release()


func update_telemetry(
	altitude_m: float,
	v_speed_mps: float,
	h_speed_mps: float,
	flight_time_s: float,
	tilt_rad: float,
	angular_vel_rad_s: float,
	sas_enabled: bool,
	thrust_n: float,
	twr: float,
	throttle_val: float
) -> void:
	val_altitude.text = _fmt_alt(altitude_m)
	val_vspeed.text = "%+.1f m/s" % v_speed_mps
	val_hspeed.text = "%+.1f m/s" % h_speed_mps
	val_time.text = _fmt_time(flight_time_s)
	val_thrust.text = "%.1f kN" % (thrust_n * 0.001)
	val_twr.text = "%.2f" % twr
	val_throttle.text = "%.0f%%" % (clampf(throttle_val, 0.0, 1.0) * 100.0)
	throttle_slider.set_throttle_visual(throttle_val)
	attitude_gauge.update_attitude(tilt_rad, angular_vel_rad_s, sas_enabled)


func update_v03_telemetry(v03: Dictionary) -> void:
	if v03.is_empty():
		return

	var fuel_kg: float = float(v03.get("fuel_kg", 0.0))
	var max_fuel_kg: float = float(v03.get("max_fuel_kg", SimConfig.ROCKET_FUEL_MASS_KG))
	var fuel_ratio: float = clampf(float(v03.get("fuel_ratio", 0.0)), 0.0, 1.0)
	var depleted: bool = bool(v03.get("fuel_depleted", false))

	fuel_bar.value = fuel_ratio * 100.0
	val_fuel.text = "%.0f / %.0f kg (%.0f%%)" % [fuel_kg, max_fuel_kg, fuel_ratio * 100.0]
	throttle_slider.set_fuel_depleted(depleted)
	if depleted or fuel_ratio <= 0.15:
		_set_fuel_bar_color(SimConfig.COLOR_ALERT_RED)
	elif fuel_ratio <= 0.35:
		_set_fuel_bar_color(SimConfig.COLOR_PSA_ORANGE)
	else:
		_set_fuel_bar_color(SimConfig.COLOR_TURQUOISE)

	var dv_rem: float = float(v03.get("delta_v_remaining_mps", 0.0))
	var burn_rem: float = float(v03.get("burn_time_remaining_s", 0.0))
	var mass_kg: float = float(v03.get("mass_kg", SimConfig.ROCKET_MASS_KG))
	var isp_s: float = float(v03.get("isp_s", SimConfig.ROCKET_ISP_SL_S))

	val_deltav.text = "%.0f m/s" % dv_rem
	val_burn_time.text = ("%.1f s" % burn_rem) if burn_rem > 0.05 else "--"
	val_mass.text = "%.0f kg" % mass_kg
	val_isp.text = "%.1f s" % isp_s

	var mach: float = float(v03.get("mach", 0.0))
	var q_pa: float = float(v03.get("dynamic_pressure_pa", 0.0))
	var atmo_ratio: float = float(v03.get("atmo_ratio", 0.0))
	var heat_ratio: float = float(v03.get("heating_ratio", 0.0))
	var drag_n: float = float(v03.get("drag_force_n", 0.0))
	var sm_m: float = float(v03.get("static_margin_m", 0.0))
	var aoa_deg: float = float(v03.get("aoa_deg", 0.0))

	val_mach.text = "%.2f" % mach
	val_dyn_q.text = _fmt_pressure(q_pa)
	val_atmo.text = "BUIT (0%)" if atmo_ratio <= 1e-6 else "%.1f%%" % (atmo_ratio * 100.0)
	val_heat.text = "%.0f%%" % (heat_ratio * 100.0)
	val_heat.modulate = SimConfig.COLOR_ALERT_RED if heat_ratio >= 0.45 else (SimConfig.COLOR_PSA_ORANGE if heat_ratio >= 0.15 else SimConfig.COLOR_ICE_WHITE)
	val_drag.text = "%.1f kN" % (drag_n * 0.001)
	val_sm.text = "%+.2f m" % sm_m
	val_sm.modulate = SimConfig.COLOR_SAFE_GREEN if sm_m >= 0.0 else SimConfig.COLOR_ALERT_RED
	attitude_gauge.set_aoa_rad(deg_to_rad(aoa_deg))

	var traj_type: int = int(v03.get("traj_type", TrajectoryPredictor.TrajectoryType.LANDED))
	var traj_label: String = String(v03.get("traj_label", "EN SUPERFÍCIE"))
	val_traj_type.text = traj_label
	match traj_type:
		TrajectoryPredictor.TrajectoryType.ORBIT:
			val_traj_type.modulate = SimConfig.COLOR_TRAJ_ORBIT
		TrajectoryPredictor.TrajectoryType.ESCAPE:
			val_traj_type.modulate = SimConfig.COLOR_TRAJ_ESCAPE
		TrajectoryPredictor.TrajectoryType.SUBORBITAL:
			val_traj_type.modulate = SimConfig.COLOR_TRAJ_SUBORBITAL
		_:
			val_traj_type.modulate = SimConfig.COLOR_ICE_WHITE

	var ap_alt: float = float(v03.get("apoapsis_alt_m", 0.0))
	var pe_alt: float = float(v03.get("periapsis_alt_m", 0.0))
	var time_ap: float = float(v03.get("time_to_ap_s", INF))
	val_ap.text = "∞" if (is_inf(ap_alt) or is_nan(ap_alt)) else _fmt_alt(ap_alt)
	val_pe.text = _fmt_alt(pe_alt)
	val_time_ap.text = "--" if (is_inf(time_ap) or is_nan(time_ap) or time_ap < 0.0) else _fmt_time(time_ap)

	var sync_aero: bool = bool(v03.get("aero_enabled", _aero_on))
	var sync_fins: bool = bool(v03.get("has_fins", _fins_on))
	if sync_aero != _aero_on or sync_fins != _fins_on:
		_aero_on = sync_aero
		_fins_on = sync_fins
		_refresh_toggle_labels()


func show_flight_report(report: Dictionary) -> void:
	var outcome: int = int(report.get("outcome", PenguinRocket.ImpactOutcome.NONE))
	var label_txt: String = String(report.get("outcome_label", "FINALITZAT"))
	report_title.text = label_txt
	match outcome:
		PenguinRocket.ImpactOutcome.SAFE_LANDING:
			report_title.modulate = SimConfig.COLOR_SAFE_GREEN
		PenguinRocket.ImpactOutcome.DAMAGED_LANDING:
			report_title.modulate = SimConfig.COLOR_PSA_ORANGE
		PenguinRocket.ImpactOutcome.DESTROYED:
			report_title.modulate = SimConfig.COLOR_ALERT_RED
		_:
			report_title.modulate = SimConfig.COLOR_ICE_WHITE

	var lines: PackedStringArray = PackedStringArray([
		"Altitud màxima: %s" % _fmt_alt(float(report.get("max_altitude_m", 0.0))),
		"Velocitat màxima: %.1f m/s (Mach %.2f)" % [float(report.get("max_speed_mps", 0.0)), float(report.get("max_mach", 0.0))],
		"Temps de vol: %s" % _fmt_time(float(report.get("flight_time_s", 0.0))),
		"Distància recorreguda: %s" % _fmt_alt(float(report.get("distance_traveled_m", 0.0))),
		"Impacte: %.2f m/s | Inclinació: %.1f°" % [float(report.get("impact_speed_mps", 0.0)), float(report.get("impact_tilt_deg", 0.0))],
		"Max Q: %s a %s" % [_fmt_pressure(float(report.get("max_q_pa", 0.0))), _fmt_alt(float(report.get("max_q_altitude_m", 0.0)))],
		"Escalfament màxim: %.0f%%" % (float(report.get("max_heating_ratio", 0.0)) * 100.0),
		"Δv lliurat: %.0f m/s (grav: %.0f | drag: %.0f)" % [
			float(report.get("dv_delivered_mps", 0.0)),
			float(report.get("dv_gravity_loss_mps", 0.0)),
			float(report.get("dv_drag_loss_mps", 0.0)),
		],
		"Combustible restant: %.0f kg (%.0f%%)" % [
			float(report.get("fuel_remaining_kg", 0.0)),
			float(report.get("fuel_ratio", 0.0)) * 100.0,
		],
	])
	report_summary.text = "\n".join(lines)
	report_overlay.visible = true


func hide_flight_report() -> void:
	report_overlay.visible = false


func _fmt_alt(alt_m: float) -> String:
	if is_nan(alt_m):
		return "--"
	if absf(alt_m) >= 10000.0:
		return "%.2f km" % (alt_m * 0.001)
	return "%.1f m" % alt_m


func _fmt_pressure(p_pa: float) -> String:
	if p_pa >= 1000.0:
		return "%.2f kPa" % (p_pa * 0.001)
	return "%.0f Pa" % p_pa


func _fmt_time(sec_s: float) -> String:
	if sec_s < 0.0 or is_nan(sec_s) or is_inf(sec_s):
		return "--"
	var total: int = int(floor(sec_s))
	var mins: int = total / 60
	var secs: int = total % 60
	if mins >= 60:
		var hrs: int = mins / 60
		mins = mins % 60
		return "%d:%02d:%02d" % [hrs, mins, secs]
	return "%02d:%02d" % [mins, secs]
