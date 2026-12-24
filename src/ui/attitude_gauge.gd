class_name AttitudeGauge
extends Control
## Circular inclination indicator relative to local planetary vertical (v0.03).

var tilt_rad: float = 0.0
var angular_vel_rad_s: float = 0.0
var sas_enabled: bool = true
var aoa_rad: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(114.0, 114.0)


func update_attitude(p_tilt_rad: float, p_angular_vel_rad_s: float, p_sas_enabled: bool) -> void:
	tilt_rad = p_tilt_rad
	angular_vel_rad_s = p_angular_vel_rad_s
	sas_enabled = p_sas_enabled
	queue_redraw()


func set_aoa_rad(p_aoa_rad: float) -> void:
	aoa_rad = p_aoa_rad
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.5 - 6.0
	if radius < 14.0:
		return

	draw_circle(center, radius, Color(0.035, 0.078, 0.155, 0.94))
	draw_arc(center, radius * 0.78, 0.0, PI, 24, Color(0.18, 0.36, 0.54, 0.45), radius * 0.38, true)

	draw_line(center + Vector2(-radius + 6.0, 0.0), center + Vector2(radius - 6.0, 0.0), Color(0.329, 0.875, 0.788, 0.35), 1.4, true)
	draw_line(center + Vector2(0.0, -radius + 5.0), center + Vector2(0.0, radius - 5.0), Color(0.851, 0.957, 1.0, 0.22), 1.2, true)

	for deg: int in range(0, 360, 30):
		var a: float = deg_to_rad(float(deg)) - PI * 0.5
		var is_cardinal: bool = (deg % 90 == 0)
		var inner_r: float = radius - (9.0 if is_cardinal else 5.5)
		var p0: Vector2 = center + Vector2(cos(a), sin(a)) * inner_r
		var p1: Vector2 = center + Vector2(cos(a), sin(a)) * (radius - 1.5)
		var col: Color = SimConfig.COLOR_TURQUOISE if deg == 0 else Color(0.65, 0.82, 0.94, 0.55)
		draw_line(p0, p1, col, 2.0 if is_cardinal else 1.2, true)

	var rim_col: Color = SimConfig.COLOR_TURQUOISE if sas_enabled else Color(1.0, 0.569, 0.239, 0.8)
	draw_arc(center, radius, 0.0, TAU, 48, rim_col, 2.2, true)

	if absf(angular_vel_rad_s) > 0.03:
		var span: float = clampf(angular_vel_rad_s * 0.55, -1.35, 1.35)
		var start_a: float = -PI * 0.5
		draw_arc(center, radius - 3.5, start_a, start_a + span, 16, SimConfig.COLOR_PSA_ORANGE, 3.2, true)

	# Subtle AoA prograde tick relative to rocket nose when AoA > 1 deg
	if absf(aoa_rad) > 0.017:
		var vel_angle: float = tilt_rad + aoa_rad - PI * 0.5
		var aoa_pt: Vector2 = center + Vector2(cos(vel_angle), sin(vel_angle)) * (radius - 12.0)
		draw_circle(aoa_pt, 3.5, SimConfig.COLOR_SAFE_GREEN)
		draw_arc(aoa_pt, 5.5, 0.0, TAU, 16, SimConfig.COLOR_SAFE_GREEN, 1.3, true)

	draw_set_transform(center, tilt_rad, Vector2.ONE)
	var needle: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, -(radius - 10.0)),
		Vector2(6.5, 4.0),
		Vector2(0.0, -1.0),
		Vector2(-6.5, 4.0),
	])
	var abs_deg: float = absf(rad_to_deg(tilt_rad))
	var needle_col: Color = SimConfig.COLOR_ICE_WHITE
	if abs_deg > SimConfig.IMPACT_SEVERE_TILT_DEG:
		needle_col = SimConfig.COLOR_ALERT_RED
	elif abs_deg > SimConfig.IMPACT_SAFE_MAX_TILT_DEG:
		needle_col = SimConfig.COLOR_PSA_ORANGE
	draw_colored_polygon(needle, needle_col)
	draw_line(Vector2(0.0, 4.0), Vector2(0.0, radius * 0.38), Color(0.329, 0.875, 0.788, 0.8), 2.0, true)
	draw_circle(Vector2.ZERO, 3.0, SimConfig.COLOR_PSA_ORANGE)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var font: Font = ThemeDB.fallback_font
	var deg_str: String = "%+.0f°" % rad_to_deg(tilt_rad)
	var sz: int = 13
	var tw: float = font.get_string_size(deg_str, HORIZONTAL_ALIGNMENT_CENTER, -1, sz).x
	draw_string(font, Vector2(center.x - tw * 0.5, center.y + radius * 0.62), deg_str, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, SimConfig.COLOR_ICE_WHITE)
