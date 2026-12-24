class_name LaunchpadRenderer
extends Node2D
## Renders the Polar Spaceport launch complex at the planet's North Pole (theta = 0).
## v0.03.1: Adds cryogenic storage spheres, polar hangar silhouette, telemetry dome,
## metallic flame deflector trench, volumetric floodlights, umbilical cryo purge plume,
## and ambient blowing snow particles.

const TOWER_TEX: Texture2D = preload("res://assets/svg/launchpad_tower.svg")
const PSA_LOGO: Texture2D = preload("res://assets/svg/psa_logo.svg")
const VAPOR: Texture2D = preload("res://assets/svg/vapor_puff.svg")

var planet: CelestialBodyData = null
var origin: FloatingOrigin = null
var _pulse_time: float = 0.0
var _retract: float = 0.0
var _purge: float = 0.0
var _preparing: bool = false


func setup(p_planet: CelestialBodyData, p_origin: FloatingOrigin) -> void:
	planet = p_planet
	origin = p_origin


func update_visuals(delta: float) -> void:
	_pulse_time += delta
	var rocket: PenguinRocket = get_node("../PenguinRocket")
	_preparing = rocket.visible and rocket.flight_state == PenguinRocket.FlightState.COUNTDOWN
	var away: bool = rocket.visible and rocket.flight_state != PenguinRocket.FlightState.PRELAUNCH and (not _preparing or rocket.countdown_remaining_s < 2.5)
	_retract = move_toward(_retract, 1.0 if away else 0.0, delta * 0.75)
	_purge = move_toward(_purge, 1.0 if _preparing else 0.14 if not away else 0.0, delta * 2.0)
	queue_redraw()


func _draw() -> void:
	if planet == null or origin == null:
		return

	var pad_world: Vec2D = planet.get_launchpad_position_m()
	var pad_px: Vector2 = origin.world_to_screen(pad_world)
	var ppm: float = origin.pixels_per_meter

	if ppm < 0.08:
		if origin.is_screen_point_near_viewport(pad_px, 80.0):
			var pulse: float = 0.6 + 0.4 * sin(_pulse_time * 3.0)
			draw_circle(pad_px, 4.5, SimConfig.COLOR_PSA_ORANGE)
			draw_arc(pad_px, 9.0 + pulse * 3.0, 0.0, TAU, 24, Color(0.329, 0.875, 0.788, 0.65), 1.8, true)
		return

	var pad_half_px: float = SimConfig.LAUNCHPAD_HALF_WIDTH_M * ppm
	if pad_px.x + pad_half_px * 3.2 < -240.0 or pad_px.x - pad_half_px * 3.2 > origin.viewport_size.x + 240.0:
		return
	if pad_px.y - 34.0 * ppm > origin.viewport_size.y + 220.0 or pad_px.y + 16.0 * ppm < -220.0:
		return

	var hw: float = SimConfig.LAUNCHPAD_HALF_WIDTH_M * ppm
	var skirt: float = 6.5 * ppm
	var deck_h: float = 2.6 * ppm

	# 1. Background polar spaceport facilities (hangar, cryo spheres, telemetry dome)
	if ppm >= 0.45:
		_draw_background_facilities(pad_px, ppm)

	# 2. Concrete apron, slab & flame deflector trench
	var apron_poly: PackedVector2Array = PackedVector2Array([
		pad_px + Vector2(-hw - skirt, deck_h),
		pad_px + Vector2(-hw, 0.0),
		pad_px + Vector2(hw, 0.0),
		pad_px + Vector2(hw + skirt, deck_h),
	])
	draw_colored_polygon(apron_poly, SimConfig.COLOR_CONCRETE_DARK)

	var slab_rect: Rect2 = Rect2(pad_px.x - hw, pad_px.y, hw * 2.0, maxf(0.85 * ppm, 2.0))
	draw_rect(slab_rect, SimConfig.COLOR_CONCRETE_MID, true)
	if ppm > 1.0:
		_draw_concrete_detail(pad_px, ppm)

	var core_hw: float = SimConfig.LAUNCHPAD_CORE_HALF_WIDTH_M * ppm
	var trench_h: float = maxf(1.8 * ppm, 2.8)
	var trench_rect: Rect2 = Rect2(pad_px.x - core_hw, pad_px.y + 0.35 * ppm, core_hw * 2.0, trench_h)
	draw_rect(trench_rect, SimConfig.COLOR_SPACE_BLUE, true)

	# Flame deflector wedge & ribbed shadow bars inside trench
	if ppm >= 1.0:
		var defl_poly: PackedVector2Array = PackedVector2Array([
			pad_px + Vector2(-core_hw * 0.42, 0.35 * ppm + trench_h),
			pad_px + Vector2(0.0, 0.45 * ppm),
			pad_px + Vector2(core_hw * 0.42, 0.35 * ppm + trench_h),
		])
		draw_colored_polygon(defl_poly, Color(0.14, 0.24, 0.36, 0.95))
		draw_line(
			pad_px + Vector2(-core_hw * 0.42, 0.35 * ppm + trench_h),
			pad_px + Vector2(0.0, 0.45 * ppm),
			Color(0.38, 0.56, 0.72, 0.7),
			1.4,
			true
		)
		for rx_i: int in [-3, -2, -1, 1, 2, 3]:
			var rx: float = pad_px.x + float(rx_i) * (core_hw * 0.28)
			draw_line(Vector2(rx, pad_px.y + 0.45 * ppm), Vector2(rx, pad_px.y + trench_h), Color(0.07, 0.14, 0.24, 0.8), 1.2, true)

	draw_line(pad_px + Vector2(-hw, 0.0), pad_px + Vector2(hw, 0.0), SimConfig.COLOR_ICE_WHITE, clampf(ppm * 0.14, 1.5, 3.0), true)

	# Hazard markings
	if ppm >= 0.8:
		var stripe_w: float = 2.2 * ppm
		var stripe_h: float = maxf(0.45 * ppm, 2.0)
		for side: int in [-1, 1]:
			var sx: float = pad_px.x + float(side) * (core_hw + 3.2 * ppm) - stripe_w * 0.5
			draw_rect(Rect2(sx, pad_px.y + 0.2 * ppm, stripe_w, stripe_h), SimConfig.COLOR_PSA_ORANGE, true)
			var sx2: float = pad_px.x + float(side) * (core_hw + 7.4 * ppm) - stripe_w * 0.5
			draw_rect(Rect2(sx2, pad_px.y + 0.2 * ppm, stripe_w, stripe_h), SimConfig.COLOR_PSA_ORANGE, true)

	# 3. Umbilical cryogenic purge vapor plume & Launch Tower
	if TOWER_TEX != null:
		var tower_h_px: float = SimConfig.TOWER_HEIGHT_M * ppm
		var tex_size: Vector2 = TOWER_TEX.get_size()
		var tower_w_px: float = tower_h_px * (tex_size.x / maxf(tex_size.y, 1.0))
		var tower_x: float = pad_px.x + SimConfig.TOWER_OFFSET_X_M * ppm - tower_w_px * 0.37
		var tower_y: float = pad_px.y - tower_h_px * 0.9833
		if ppm >= 1.5 and _purge > 0.01:
			_draw_cryo_purge_plume(
				Vector2(tower_x + tower_w_px * 0.84, tower_y + tower_h_px * 0.30),
				ppm
			)

		draw_texture_rect(TOWER_TEX, Rect2(tower_x, tower_y, tower_w_px, tower_h_px), false)
		if ppm > 0.7:
			_draw_tower_details(Vector2(tower_x, tower_y), tower_w_px / 256.0)
		var tip_px: Vector2 = Vector2(tower_x + tower_w_px * (94.0 / 256.0), tower_y + tower_h_px * (14.0 / 360.0))
		var blink: float = 0.22 + 0.78 * pow(0.5 + 0.5 * sin(_pulse_time * (9.5 if _preparing else 2.6)), 2.0)
		draw_circle(tip_px, clampf(0.85 * ppm, 3.0, 14.0) * (0.8 + 0.4 * blink), Color(1.0, 0.569, 0.239, 0.32 * blink))
		draw_circle(tip_px, clampf(0.32 * ppm, 1.8, 5.0), Color(1.0, 0.78, 0.52, 0.85 + 0.15 * blink))

	# 4. Perimeter LED poles & volumetric floodlights toward the rocket pad center
	if ppm >= 1.2:
		var led_glow: float = 0.65 + 0.35 * sin(_pulse_time * 2.2)
		for side: int in [-1, 1]:
			var s: float = float(side)
			var bx: float = pad_px.x + s * (hw - 2.0 * ppm)
			var bh: float = 2.6 * ppm
			var lamp_pt: Vector2 = Vector2(bx, pad_px.y - bh)

			# Soft volumetric light cone sweeping toward PENGUIN-1
			var beam_poly: PackedVector2Array = PackedVector2Array([
				lamp_pt,
				pad_px + Vector2(-s * 1.5 * ppm, -11.5 * ppm),
				pad_px + Vector2(s * 3.5 * ppm, -0.5 * ppm),
			])
			draw_colored_polygon(beam_poly, Color(0.75, 0.96, 1.0, 0.055 * (0.8 + 0.2 * led_glow)))

			draw_line(Vector2(bx, pad_px.y), lamp_pt, SimConfig.COLOR_CONCRETE_MID, clampf(0.28 * ppm, 2.0, 5.0), true)
			draw_circle(lamp_pt, clampf(0.58 * ppm, 2.8, 9.0), Color(0.329, 0.875, 0.788, 0.24 * led_glow))
			draw_circle(lamp_pt, clampf(0.32 * ppm, 2.0, 5.5), Color(0.329, 0.875, 0.788, led_glow))

	# 5. Snow drifts banking against apron sides
	if ppm >= 0.4:
		for side: int in [-1, 1]:
			var s: float = float(side)
			var drift: PackedVector2Array = PackedVector2Array([
				pad_px + Vector2(s * (hw + skirt + 9.0 * ppm), deck_h),
				pad_px + Vector2(s * (hw + 2.5 * ppm), -0.65 * ppm),
				pad_px + Vector2(s * (hw - 1.0 * ppm), 0.15 * ppm),
				pad_px + Vector2(s * (hw + skirt), deck_h),
			])
			draw_colored_polygon(drift, SimConfig.COLOR_ICE_WHITE)

	# 6. Ambient wind-drifting polar snow wisps across the pad
	if ppm >= 2.2:
		_draw_blowing_snow(pad_px, ppm, hw)


func _draw_background_facilities(pad_px: Vector2, ppm: float) -> void:
	var fade: float = clampf((ppm - 0.45) / 1.2, 0.0, 1.0)
	var hull_dark: Color = Color(0.11, 0.19, 0.30, 0.90 * fade)
	var hull_mid: Color = Color(0.19, 0.30, 0.44, 0.92 * fade)
	var snow_cap: Color = Color(0.89, 0.96, 1.0, 0.94 * fade)

	# West: Polar assembly hangar silhouette (-46 m to -31 m)
	var hx: float = pad_px.x - 46.0 * ppm
	var h_w: float = 15.0 * ppm
	var h_h: float = 7.4 * ppm
	draw_rect(Rect2(hx, pad_px.y - h_h, h_w, h_h), hull_dark, true)
	draw_colored_polygon(PackedVector2Array([
		Vector2(hx - 0.6 * ppm, pad_px.y - h_h),
		Vector2(hx + h_w * 0.5, pad_px.y - h_h - 1.8 * ppm),
		Vector2(hx + h_w + 0.6 * ppm, pad_px.y - h_h),
	]), snow_cap)
	# Warm interior hangar bay windows
	for w_i: int in range(3):
		var wx: float = hx + (2.0 + float(w_i) * 4.2) * ppm
		draw_rect(Rect2(wx, pad_px.y - 3.6 * ppm, 2.6 * ppm, 1.1 * ppm), Color(1.0, 0.70, 0.35, 0.72 * fade), true)

	# Cryogenic propellant feed pipe to tower base
	var pipe_y: float = pad_px.y - 1.1 * ppm
	draw_line(Vector2(pad_px.x - 24.5 * ppm, pipe_y), Vector2(pad_px.x - 9.0 * ppm, pipe_y), hull_mid, clampf(0.45 * ppm, 1.4, 4.0), true)

	# West-inner: Pair of spherical cryogenic LOX / LH2 storage tanks
	for tank_x_m: float in [-23.5, -17.8]:
		var tx: float = pad_px.x + tank_x_m * ppm
		var tr: float = 2.25 * ppm
		var cy: float = pad_px.y - 3.1 * ppm
		# Support stilts
		draw_line(Vector2(tx - tr * 0.65, cy + tr * 0.4), Vector2(tx - tr * 0.85, pad_px.y), hull_dark, clampf(0.28 * ppm, 1.2, 3.0), true)
		draw_line(Vector2(tx + tr * 0.65, cy + tr * 0.4), Vector2(tx + tr * 0.85, pad_px.y), hull_dark, clampf(0.28 * ppm, 1.2, 3.0), true)
		draw_circle(Vector2(tx, cy), tr, Color(0.79, 0.90, 0.97, 0.95 * fade))
		draw_arc(Vector2(tx, cy), tr * 0.98, 0.15, PI - 0.15, 16, Color(0.44, 0.63, 0.78, 0.65 * fade), maxf(tr * 0.25, 1.2), true)
		draw_circle(Vector2(tx - tr * 0.28, cy - tr * 0.28), tr * 0.35, Color(1.0, 1.0, 1.0, 0.65 * fade))
		draw_arc(Vector2(tx, cy), tr, 0.0, TAU, 24, Color(0.043, 0.098, 0.188, 0.75 * fade), 1.3, true)

	# East: Telemetry radome & communications mast (+33 m to +41 m)
	var dx: float = pad_px.x + 36.5 * ppm
	var dr: float = 3.1 * ppm
	draw_rect(Rect2(dx - dr * 0.85, pad_px.y - 2.6 * ppm, dr * 1.7, 2.6 * ppm), hull_dark, true)
	draw_circle(Vector2(dx, pad_px.y - 3.3 * ppm), dr, Color(0.86, 0.95, 1.0, 0.92 * fade))
	draw_arc(Vector2(dx, pad_px.y - 3.3 * ppm), dr, -0.1, PI + 0.1, 18, Color(0.36, 0.56, 0.74, 0.55 * fade), maxf(dr * 0.2, 1.0), true)
	draw_line(Vector2(dx + 5.2 * ppm, pad_px.y), Vector2(dx + 5.2 * ppm, pad_px.y - 10.5 * ppm), hull_mid, clampf(0.24 * ppm, 1.2, 2.8), true)
	var rad_blink: float = 0.4 + 0.6 * (0.5 + 0.5 * sin(_pulse_time * 2.8 + 1.2))
	draw_circle(Vector2(dx + 5.2 * ppm, pad_px.y - 10.5 * ppm), clampf(0.30 * ppm, 1.8, 4.5), Color(0.329, 0.875, 0.788, rad_blink * fade))


func _draw_cryo_purge_plume(nozzle_pt: Vector2, ppm: float) -> void:
	for i: int in range(7):
		var phase: float = fposmod(_pulse_time * 0.55 + float(i) / 7.0, 1.0)
		var drift_x: float = (0.3 + phase * 5.8) * ppm
		var drift_y: float = (phase * 1.4 - sin(phase * PI) * 0.65) * ppm
		var radius_px: float = (0.45 + phase * 1.55) * ppm
		var alpha: float = sin(phase * PI) * 0.68 * _purge
		var sz: Vector2 = Vector2(radius_px * 3.0, radius_px * 1.8)
		draw_texture_rect(VAPOR, Rect2(nozzle_pt + Vector2(drift_x, drift_y) - sz * 0.5, sz), false, Color(0.90, 0.97, 1.0, alpha))


func _draw_blowing_snow(pad_px: Vector2, ppm: float, hw: float) -> void:
	var span_x: float = hw * 2.4
	for i: int in range([6, 14, 24][SimConfig.quality]):
		var seed_f: float = float(i) * 19.37
		var speed: float = 0.14 + fposmod(seed_f * 0.037, 0.18)
		var t_x: float = fposmod(seed_f * 0.17 + _pulse_time * speed, 1.0) - 0.5
		var t_y: float = fposmod(seed_f * 0.29 + _pulse_time * 0.04, 1.0)
		var px: float = pad_px.x + t_x * span_x
		var py: float = pad_px.y - (0.3 + t_y * 12.5) * ppm
		var r_px: float = clampf((0.06 + fposmod(seed_f, 0.08)) * ppm, 1.1, 2.6)
		var alpha: float = (0.28 + 0.25 * sin(_pulse_time * 2.5 + seed_f)) * (1.0 - t_y * 0.45)
		draw_circle(Vector2(px, py), r_px, Color(0.94, 0.99, 1.0, alpha))


## Service arms, ladder and railings, in tower SVG coordinates.
func _draw_tower_details(top_left: Vector2, u: float) -> void:
	var at := func(x: float, y: float) -> Vector2:
		return top_left + Vector2(x, y) * u
	var steel := Color(0.24, 0.36, 0.52)
	for y: int in range(70, 320, 10):
		draw_line(at.call(52, y), at.call(62, y), steel, maxf(1.5 * u, 1.0))
	for x: int in [52, 62]:
		draw_line(at.call(x, 64), at.call(x, 322), steel, maxf(2.0 * u, 1.0))
	for y: int in [112, 212, 312]:
		draw_line(at.call(46, y), at.call(140, y), Color(0.16, 0.25, 0.40), 5.0 * u)
		draw_line(at.call(46, y - 14), at.call(140, y - 14), Color(1.0, 0.57, 0.24), maxf(1.6 * u, 1.0))
		for x: int in range(46, 141, 16):
			draw_line(at.call(x, y - 14), at.call(x, y), steel, maxf(1.4 * u, 1.0))
	var ang: float = -smoothstep(0.0, 1.0, _retract) * 1.46
	for arm: Vector2 in [Vector2(150, 136), Vector2(235, 136)]:
		var pivot: Vector2 = at.call(118, arm.x)
		draw_set_transform(pivot, ang, Vector2.ONE * u)
		draw_rect(Rect2(0, -7, arm.y * (1.0 - 0.38 * _retract), 14), Color(0.17, 0.27, 0.42))
		# Fold the outer telescopic section as the arm swings clear.
		var arm_len: float = arm.y * (1.0 - 0.38 * _retract)
		draw_line(Vector2(0, -7), Vector2(arm_len, -7), Color(0.70, 0.84, 0.91), 1.7)
		draw_line(Vector2(0, 7), Vector2(arm_len, 7), Color(0.08, 0.14, 0.22), 2.3)
		for x: int in range(0, int(arm_len) - 13, 14):
			draw_line(Vector2(x, -6), Vector2(x + 14, 6), steel, 2.5)
		draw_rect(Rect2(arm_len - 20, -10, 20, 20), Color(1.0, 0.57, 0.24))
		# Umbilical cable, detaches with the arm.
		draw_polyline(PackedVector2Array([Vector2(0, 6), Vector2(arm_len * 0.5, 26), Vector2(arm_len, 8)]), Color(0.05, 0.08, 0.16), 3.0, true)
		draw_set_transform(Vector2.ZERO)

func _draw_concrete_detail(pad_px: Vector2, ppm: float) -> void:
	var hw: float = SimConfig.LAUNCHPAD_HALF_WIDTH_M * ppm
	var q: int = SimConfig.quality
	# Cast contact shadow, precast seams and aggregate in a narrow concrete apron.
	draw_rect(Rect2(pad_px.x - hw, pad_px.y + ppm * 0.68, hw * 2.0, ppm * 0.16), Color(0.07, 0.14, 0.24, 0.60))
	for i: int in range(-13, 14):
		var x: float = pad_px.x + i * 2.0 * ppm
		if absf(x - pad_px.x) < SimConfig.LAUNCHPAD_CORE_HALF_WIDTH_M * ppm:
			continue
		draw_line(Vector2(x, pad_px.y + 0.04 * ppm), Vector2(x, pad_px.y + 0.78 * ppm), Color(0.10, 0.20, 0.31, 0.52), maxf(0.8, ppm * 0.035), true)
	for i: int in range([28, 54, 100][q]):
		var dx: float = sin(i * 19.39) * hw
		if absf(dx) < SimConfig.LAUNCHPAD_CORE_HALF_WIDTH_M * ppm:
			continue
		var y: float = pad_px.y + (0.07 + 0.60 * absf(sin(i * 8.19))) * ppm
		draw_line(Vector2(pad_px.x + dx, y), Vector2(pad_px.x + dx + 0.16 * ppm, y), Color(0.68, 0.78, 0.83, 0.25), maxf(0.6, ppm * 0.015), true)
	# Paint the bright PSA badge on the service deck, away from the core.
	var side_pos: Vector2 = pad_px + Vector2(12.5, 0.25) * ppm
	if origin.is_screen_point_near_viewport(side_pos, 40.0):
		draw_texture_rect(PSA_LOGO, Rect2(side_pos - Vector2.ONE * ppm * 0.5, Vector2.ONE * ppm), false)
	# Directional warning chevrons face the exhaust trench.
	for side: int in [-1, 1]:
		for i: int in range(5):
			var x: float = pad_px.x + side * (11.0 + i * 1.1) * ppm
			var y: float = pad_px.y + ppm * 0.27
			draw_line(Vector2(x, y), Vector2(x + side * 0.35 * ppm, y + 0.36 * ppm), Color(1.0, 0.64, 0.26, 0.9), maxf(0.9, ppm * 0.14), true)
