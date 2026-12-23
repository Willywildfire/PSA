class_name TrajectoryRenderer
extends Node2D
## Floating-origin screen-space trajectory & orbital markers renderer (v0.03).
## Draws the 50 km atmosphere limit ring, actual flight trail, predicted
## ballistic/orbital/escape path (dashed), AP/PE badges, and impact X marker.

var planet: CelestialBodyData = null
var origin: FloatingOrigin = null
var trajectory_visible: bool = true

var _traj_data: Dictionary = {}
var _trail_points_m: Array = []
var _sim_body: SimBody = null
var _show_atmo_ring: bool = true


func setup(p_planet: CelestialBodyData, p_origin: FloatingOrigin) -> void:
	planet = p_planet
	origin = p_origin
	queue_redraw()


func set_trajectory_visible(enabled: bool) -> void:
	if trajectory_visible != enabled:
		trajectory_visible = enabled
		visible = enabled
		queue_redraw()


func update_data(p_traj: Dictionary, p_trail_m: Array, p_sim_body: SimBody, p_show_atmo_ring: bool = true) -> void:
	_traj_data = p_traj
	_trail_points_m = p_trail_m
	_sim_body = p_sim_body
	_show_atmo_ring = p_show_atmo_ring
	if visible and trajectory_visible:
		queue_redraw()


func clear_data() -> void:
	_traj_data = {}
	_trail_points_m = []
	queue_redraw()


func _draw() -> void:
	if not trajectory_visible or planet == null or origin == null:
		return

	var ppm: float = origin.pixels_per_meter

	# 1. Subtle 50 km atmosphere boundary ring when zoomed out enough to appreciate it
	if _show_atmo_ring and ppm <= 0.12:
		_draw_atmosphere_ring(ppm)

	# 2. Actual flight history trail (faint ice-white line)
	if _trail_points_m.size() >= 2:
		_draw_flight_trail(ppm)

	# 3. Predicted ballistic / orbital / escape trajectory
	if _traj_data.is_empty():
		return

	var traj_type: int = int(_traj_data.get("type", TrajectoryPredictor.TrajectoryType.LANDED))
	if traj_type == TrajectoryPredictor.TrajectoryType.LANDED:
		return

	var pts_raw: Array = _traj_data.get("points_m", [])
	if pts_raw.size() >= 2:
		var line_col: Color = _color_for_type(traj_type)
		var line_w: float = clampf(2.4 if ppm >= 0.01 else 2.8, 2.0, 3.2)
		_draw_dashed_world_polyline(pts_raw, line_col, line_w, 12.0, 7.0)

	# 4. AP / PE markers and Impact X marker
	var ap_world: Vec2D = _traj_data.get("ap_world_m", null) as Vec2D
	var ap_alt_m: float = float(_traj_data.get("apoapsis_alt_m", 0.0))
	if ap_world != null and not is_inf(ap_alt_m) and ap_alt_m > 120.0:
		var ap_col: Color = _color_for_type(traj_type)
		_draw_node_marker(ap_world, "AP", _format_alt(ap_alt_m), ap_col, false)

	var pe_world: Vec2D = _traj_data.get("pe_world_m", null) as Vec2D
	var pe_alt_m: float = float(_traj_data.get("periapsis_alt_m", -1.0))
	if pe_world != null and not is_inf(pe_alt_m) and pe_alt_m > 10.0:
		var pe_col: Color = SimConfig.COLOR_TRAJ_ORBIT if pe_alt_m > SimConfig.TRAJ_MIN_SAFE_ORBIT_ALT_M else SimConfig.COLOR_PSA_ORANGE
		_draw_node_marker(pe_world, "PE", _format_alt(pe_alt_m), pe_col, true)

	var has_impact: bool = bool(_traj_data.get("has_impact", false))
	var impact_pos: Vec2D = _traj_data.get("impact_pos_m", null) as Vec2D
	if has_impact and impact_pos != null:
		var imp_time_s: float = float(_traj_data.get("impact_time_s", INF))
		_draw_impact_marker(impact_pos, imp_time_s)


func _draw_atmosphere_ring(ppm: float) -> void:
	var atmo_r_m: float = planet.radius_m + planet.atmosphere_height_m
	var atmo_r_px: float = atmo_r_m * ppm
	if atmo_r_px < 12.0:
		return

	var center_px: Vector2 = origin.world_to_screen(planet.position_m)
	var ring_alpha: float = clampf(inverse_lerp(0.12, 0.008, ppm) * 0.42, 0.08, 0.42)
	var col: Color = Color(0.329, 0.875, 0.788, ring_alpha)

	# Full circle draw is fast when visible; use segmented dashed arc near viewport at mid-zoom
	if atmo_r_px <= 2200.0:
		var segs: int = clampi(int(atmo_r_px * 0.28), 64, 180)
		var step_a: float = TAU / float(segs)
		for i: int in range(0, segs, 2):
			var a0: float = float(i) * step_a
			var a1: float = a0 + step_a * 0.92
			var p0: Vector2 = center_px + Vector2(cos(a0), sin(a0)) * atmo_r_px
			var p1: Vector2 = center_px + Vector2(cos(a1), sin(a1)) * atmo_r_px
			draw_line(p0, p1, col, 1.5, true)
	else:
		# Sample only angular window near current camera bearing
		var cam_theta: float = planet.get_angle_from_position(origin.camera_pos_m)
		var span_ang: float = clampf((origin.viewport_size.x * 0.85) / maxf(atmo_r_px, 1.0), 0.005, 0.65)
		var count: int = 44
		for i: int in range(0, count, 2):
			var a0: float = cam_theta - span_ang + (2.0 * span_ang) * (float(i) / float(count))
			var a1: float = cam_theta - span_ang + (2.0 * span_ang) * (float(i + 1) / float(count))
			var pt0: Vec2D = planet.position_m.add(Vec2D.from_polar_north(atmo_r_m, a0))
			var pt1: Vec2D = planet.position_m.add(Vec2D.from_polar_north(atmo_r_m, a1))
			var s0: Vector2 = origin.world_to_screen(pt0)
			var s1: Vector2 = origin.world_to_screen(pt1)
			if _segment_near_viewport(s0, s1, 120.0):
				draw_line(s0, s1, col, 1.5, true)

	# Small top label if planet fits comfortably on screen
	if atmo_r_px <= origin.viewport_size.y * 0.62:
		var lbl_pos: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(atmo_r_m, 0.0)))
		if origin.is_screen_point_near_viewport(lbl_pos, 40.0):
			var font: Font = ThemeDB.fallback_font
			draw_string(font, lbl_pos + Vector2(8.0, -6.0), "ATM 50 km", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.329, 0.875, 0.788, ring_alpha * 1.4))


func _draw_flight_trail(ppm: float) -> void:
	var count: int = _trail_points_m.size()
	var base_alpha: float = clampf(0.24 if ppm > 0.5 else 0.42, 0.18, 0.45)
	for i: int in range(count - 1):
		var p0: Vector2 = origin.world_to_screen(_trail_points_m[i])
		var p1: Vector2 = origin.world_to_screen(_trail_points_m[i + 1])
		if p0.distance_squared_to(p1) < 1.5:
			continue
		if not _segment_near_viewport(p0, p1, 140.0):
			continue
		var age_t: float = float(i + 1) / float(count)
		var col: Color = Color(0.851, 0.957, 1.0, base_alpha * (0.20 + 0.80 * age_t))
		draw_line(p0, p1, col, 1.6, true)


func _draw_dashed_world_polyline(pts_m: Array, color: Color, width: float, dash_px: float, gap_px: float) -> void:
	var period: float = maxf(dash_px + gap_px, 2.0)
	var dist_accum: float = 0.0
	var count: int = pts_m.size()

	for i: int in range(count - 1):
		var s0: Vector2 = origin.world_to_screen(pts_m[i])
		var s1: Vector2 = origin.world_to_screen(pts_m[i + 1])
		var seg_vec: Vector2 = s1 - s0
		var seg_len: float = seg_vec.length()
		if seg_len < 0.75:
			continue

		if not _segment_near_viewport(s0, s1, 180.0):
			dist_accum = fposmod(dist_accum + seg_len, period)
			continue

		# Skip absurdly elongated segments when zooming straight over the pad
		if seg_len > 28000.0:
			var mid: Vector2 = (s0 + s1) * 0.5
			if not origin.is_screen_point_near_viewport(mid, 14000.0):
				dist_accum = fposmod(dist_accum + seg_len, period)
				continue

		var seg_dir: Vector2 = seg_vec / seg_len
		var cursor: float = 0.0
		var safety: int = 0
		while cursor < seg_len and safety < 240:
			safety += 1
			var phase: float = fposmod(dist_accum, period)
			if phase < dash_px:
				var draw_len: float = minf(dash_px - phase, seg_len - cursor)
				var a: Vector2 = s0 + seg_dir * cursor
				var b: Vector2 = s0 + seg_dir * (cursor + draw_len)
				if _segment_near_viewport(a, b, 40.0):
					draw_line(a, b, color, width, true)
				cursor += draw_len
				dist_accum += draw_len
			else:
				var skip_len: float = minf(period - phase, seg_len - cursor)
				cursor += skip_len
				dist_accum += skip_len


func _draw_node_marker(world_pos_m: Vec2D, tag: String, alt_text: String, color: Color, below_dot: bool) -> void:
	var px: Vector2 = origin.world_to_screen(world_pos_m)
	if not origin.is_screen_point_near_viewport(px, 80.0):
		return

	# Diamond glyph
	var r: float = 6.5
	var diamond: PackedVector2Array = PackedVector2Array([
		px + Vector2(0.0, -r),
		px + Vector2(r, 0.0),
		px + Vector2(0.0, r),
		px + Vector2(-r, 0.0),
	])
	draw_colored_polygon(diamond, color)
	draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), SimConfig.COLOR_SPACE_BLUE, 1.6, true)

	var font: Font = ThemeDB.fallback_font
	var label_str: String = "%s %s" % [tag, alt_text]
	var sz: int = 12
	var tw: float = font.get_string_size(label_str, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var pad_x: float = 6.0
	var box_w: float = tw + pad_x * 2.0
	var box_h: float = 19.0
	var y_off: float = 10.0 if below_dot else (-10.0 - box_h)
	var box_pos: Vector2 = Vector2(px.x - box_w * 0.5, px.y + y_off)

	draw_rect(Rect2(box_pos, Vector2(box_w, box_h)), Color(0.043, 0.098, 0.188, 0.86), true)
	draw_rect(Rect2(box_pos, Vector2(box_w, box_h)), Color(color.r, color.g, color.b, 0.85), false, 1.2)
	draw_string(font, box_pos + Vector2(pad_x, 13.5), label_str, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, SimConfig.COLOR_ICE_WHITE)


func _draw_impact_marker(impact_pos_m: Vec2D, impact_time_s: float) -> void:
	var px: Vector2 = origin.world_to_screen(impact_pos_m)
	if not origin.is_screen_point_near_viewport(px, 80.0):
		return

	var col: Color = SimConfig.COLOR_TRAJ_IMPACT
	var arm: float = 8.0
	draw_circle(px, arm + 3.0, Color(0.043, 0.098, 0.188, 0.72))
	draw_line(px + Vector2(-arm, -arm), px + Vector2(arm, arm), col, 2.8, true)
	draw_line(px + Vector2(-arm, arm), px + Vector2(arm, -arm), col, 2.8, true)
	draw_arc(px, arm + 3.0, 0.0, TAU, 20, Color(col.r, col.g, col.b, 0.75), 1.4, true)

	var font: Font = ThemeDB.fallback_font
	var lbl: String = "IMPACTE"
	if not is_inf(impact_time_s) and impact_time_s > 0.5 and impact_time_s < 36000.0:
		lbl = "IMP %ds" % int(round(impact_time_s))
	var sz: int = 11
	var tw: float = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var box_pos: Vector2 = Vector2(px.x - (tw + 10.0) * 0.5, px.y + 13.0)
	draw_rect(Rect2(box_pos, Vector2(tw + 10.0, 17.0)), Color(0.043, 0.098, 0.188, 0.88), true)
	draw_rect(Rect2(box_pos, Vector2(tw + 10.0, 17.0)), Color(col.r, col.g, col.b, 0.85), false, 1.1)
	draw_string(font, box_pos + Vector2(5.0, 12.5), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func _segment_near_viewport(a: Vector2, b: Vector2, margin: float) -> bool:
	var vp: Vector2 = origin.viewport_size
	if (a.x < -margin and b.x < -margin) or (a.x > vp.x + margin and b.x > vp.x + margin):
		return false
	if (a.y < -margin and b.y < -margin) or (a.y > vp.y + margin and b.y > vp.y + margin):
		return false
	return true


func _color_for_type(traj_type: int) -> Color:
	match traj_type:
		TrajectoryPredictor.TrajectoryType.ORBIT:
			return SimConfig.COLOR_TRAJ_ORBIT
		TrajectoryPredictor.TrajectoryType.ESCAPE:
			return SimConfig.COLOR_TRAJ_ESCAPE
		_:
			return SimConfig.COLOR_TRAJ_SUBORBITAL


func _format_alt(meters: float) -> String:
	if absf(meters) >= 10000.0:
		return "%.1f km" % (meters * 0.001)
	if absf(meters) >= 1000.0:
		return "%.2f km" % (meters * 0.001)
	return "%.0f m" % meters
