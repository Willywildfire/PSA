class_name DebugHud
extends Control
## Temporary v0.01 diagnostic & test HUD for Penguin Space Agency.

signal spawn_altitude_selected(altitude_m: float)
signal reset_pressed()
signal pause_toggled()
signal recenter_pressed()
signal planet_view_pressed()
signal launchpad_view_pressed()

@onready var telemetry_panel: PanelContainer = %TelemetryPanel
@onready var controls_panel: PanelContainer = %ControlsPanel
@onready var camera_panel: PanelContainer = %CameraPanel

@onready var lbl_altitude: Label = %ValAltitude
@onready var lbl_speed: Label = %ValSpeed
@onready var lbl_gravity: Label = %ValGravity
@onready var lbl_distance: Label = %ValDistance
@onready var lbl_fps: Label = %ValFps
@onready var lbl_zoom: Label = %ValZoom
@onready var lbl_status: Label = %ValStatus

@onready var btn_100m: Button = %Btn100m
@onready var btn_1km: Button = %Btn1km
@onready var btn_10km: Button = %Btn10km
@onready var btn_100km: Button = %Btn100km
@onready var btn_reset: Button = %BtnReset
@onready var btn_pause: Button = %BtnPause

@onready var btn_recenter: Button = %BtnRecenter
@onready var btn_planet: Button = %BtnPlanet
@onready var btn_launchpad: Button = %BtnLaunchpad
@onready var btn_toggle_hud: Button = %BtnToggleHud

var _is_paused: bool = false
var _hud_collapsed: bool = false

var _style_panel: StyleBoxFlat
var _style_btn_normal: StyleBoxFlat
var _style_btn_hover: StyleBoxFlat
var _style_btn_pressed: StyleBoxFlat
var _style_btn_accent: StyleBoxFlat
var _style_btn_accent_hover: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_styles()
	_apply_psa_theme()
	_connect_buttons()
	set_selected_altitude(SimConfig.DEFAULT_SPAWN_ALTITUDE_M)


func _build_styles() -> void:
	_style_panel = StyleBoxFlat.new()
	_style_panel.bg_color = Color(0.043, 0.098, 0.188, 0.86)
	_style_panel.border_color = Color(0.329, 0.875, 0.788, 0.48)
	_style_panel.set_border_width_all(2)
	_style_panel.set_corner_radius_all(14)
	_style_panel.set_content_margin_all(14)

	_style_btn_normal = StyleBoxFlat.new()
	_style_btn_normal.bg_color = Color(0.086, 0.169, 0.302, 0.92)
	_style_btn_normal.border_color = Color(0.329, 0.875, 0.788, 0.55)
	_style_btn_normal.set_border_width_all(2)
	_style_btn_normal.set_corner_radius_all(10)
	_style_btn_normal.content_margin_left = 14
	_style_btn_normal.content_margin_right = 14
	_style_btn_normal.content_margin_top = 10
	_style_btn_normal.content_margin_bottom = 10

	_style_btn_hover = _style_btn_normal.duplicate() as StyleBoxFlat
	_style_btn_hover.bg_color = Color(0.133, 0.255, 0.424, 0.96)
	_style_btn_hover.border_color = SimConfig.COLOR_TURQUOISE

	_style_btn_pressed = _style_btn_normal.duplicate() as StyleBoxFlat
	_style_btn_pressed.bg_color = Color(0.055, 0.118, 0.220, 1.0)
	_style_btn_pressed.border_color = SimConfig.COLOR_ICE_WHITE

	_style_btn_accent = StyleBoxFlat.new()
	_style_btn_accent.bg_color = SimConfig.COLOR_PSA_ORANGE
	_style_btn_accent.border_color = Color(1.0, 0.78, 0.56, 0.9)
	_style_btn_accent.set_border_width_all(2)
	_style_btn_accent.set_corner_radius_all(10)
	_style_btn_accent.content_margin_left = 16
	_style_btn_accent.content_margin_right = 16
	_style_btn_accent.content_margin_top = 10
	_style_btn_accent.content_margin_bottom = 10

	_style_btn_accent_hover = _style_btn_accent.duplicate() as StyleBoxFlat
	_style_btn_accent_hover.bg_color = Color(1.0, 0.65, 0.36, 1.0)


func _apply_psa_theme() -> void:
	for panel: PanelContainer in [telemetry_panel, controls_panel, camera_panel]:
		if panel != null:
			panel.add_theme_stylebox_override("panel", _style_panel)

	var all_btns: Array[Button] = [
		btn_100m, btn_1km, btn_10km, btn_100km,
		btn_reset, btn_pause, btn_recenter, btn_planet, btn_launchpad, btn_toggle_hud
	]
	for b: Button in all_btns:
		if b != null:
			_style_button(b, false)

	_style_button(btn_reset, true)


func _style_button(btn: Button, is_accent: bool) -> void:
	if btn == null:
		return
	btn.custom_minimum_size.y = 52.0
	btn.add_theme_font_size_override("font_size", 18)
	if is_accent:
		btn.add_theme_stylebox_override("normal", _style_btn_accent)
		btn.add_theme_stylebox_override("hover", _style_btn_accent_hover)
		btn.add_theme_stylebox_override("pressed", _style_btn_pressed)
		btn.add_theme_stylebox_override("focus", _style_btn_accent)
		btn.add_theme_color_override("font_color", SimConfig.COLOR_SPACE_BLUE)
		btn.add_theme_color_override("font_hover_color", SimConfig.COLOR_SPACE_BLUE)
		btn.add_theme_color_override("font_pressed_color", SimConfig.COLOR_ICE_WHITE)
	else:
		btn.add_theme_stylebox_override("normal", _style_btn_normal)
		btn.add_theme_stylebox_override("hover", _style_btn_hover)
		btn.add_theme_stylebox_override("pressed", _style_btn_pressed)
		btn.add_theme_stylebox_override("focus", _style_btn_hover)
		btn.add_theme_color_override("font_color", SimConfig.COLOR_ICE_WHITE)
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
		btn.add_theme_color_override("font_pressed_color", SimConfig.COLOR_TURQUOISE)


func _connect_buttons() -> void:
	btn_100m.pressed.connect(func() -> void: _select_preset(100.0))
	btn_1km.pressed.connect(func() -> void: _select_preset(1000.0))
	btn_10km.pressed.connect(func() -> void: _select_preset(10000.0))
	btn_100km.pressed.connect(func() -> void: _select_preset(100000.0))
	btn_reset.pressed.connect(func() -> void: reset_pressed.emit())
	btn_pause.pressed.connect(func() -> void: pause_toggled.emit())
	btn_recenter.pressed.connect(func() -> void: recenter_pressed.emit())
	btn_planet.pressed.connect(func() -> void: planet_view_pressed.emit())
	btn_launchpad.pressed.connect(func() -> void: launchpad_view_pressed.emit())
	btn_toggle_hud.pressed.connect(_on_toggle_hud_pressed)


func _select_preset(alt_m: float) -> void:
	set_selected_altitude(alt_m)
	spawn_altitude_selected.emit(alt_m)


func set_selected_altitude(alt_m: float) -> void:
	_style_button(btn_100m, is_equal_approx(alt_m, 100.0))
	_style_button(btn_1km, is_equal_approx(alt_m, 1000.0))
	_style_button(btn_10km, is_equal_approx(alt_m, 10000.0))
	_style_button(btn_100km, is_equal_approx(alt_m, 100000.0))


func set_paused_state(paused: bool) -> void:
	_is_paused = paused
	btn_pause.text = "Reprendre" if paused else "Pausa"


func set_camera_centered_state(centered: bool) -> void:
	_style_button(btn_recenter, not centered)


func _on_toggle_hud_pressed() -> void:
	_hud_collapsed = not _hud_collapsed
	telemetry_panel.visible = not _hud_collapsed
	controls_panel.visible = not _hud_collapsed
	btn_toggle_hud.text = "Mostrar HUD" if _hud_collapsed else "Amagar HUD"


func update_telemetry(
	altitude_m: float,
	speed_mps: float,
	gravity_mps2: float,
	distance_center_m: float,
	fps: float,
	pixels_per_meter: float,
	visible_height_m: float,
	is_grounded: bool,
	last_impact_speed_mps: float
) -> void:
	lbl_altitude.text = _format_distance(altitude_m)
	lbl_speed.text = "%.2f m/s" % speed_mps
	lbl_gravity.text = "%.4f m/s²" % gravity_mps2
	lbl_distance.text = "%.1f m (%.2f km)" % [distance_center_m, distance_center_m * 0.001]
	lbl_fps.text = "%d FPS" % int(round(fps))
	lbl_zoom.text = "%s (%.4f px/m)" % [_format_distance(visible_height_m), pixels_per_meter]

	if _is_paused:
		lbl_status.text = "PAUSAT"
		lbl_status.add_theme_color_override("font_color", SimConfig.COLOR_PSA_ORANGE)
	elif is_grounded:
		if last_impact_speed_mps > 0.35:
			lbl_status.text = "CONTACTE (%.1f m/s)" % last_impact_speed_mps
		else:
			lbl_status.text = "A SUPERFÍCIE"
		lbl_status.add_theme_color_override("font_color", SimConfig.COLOR_TURQUOISE)
	else:
		lbl_status.text = "CAIGUDA LLIURE"
		lbl_status.add_theme_color_override("font_color", SimConfig.COLOR_ICE_WHITE)


func _format_distance(meters: float) -> String:
	if absf(meters) >= 10000.0:
		return "%.2f km" % (meters * 0.001)
	if absf(meters) >= 1000.0:
		return "%.3f km" % (meters * 0.001)
	return "%.2f m" % meters
