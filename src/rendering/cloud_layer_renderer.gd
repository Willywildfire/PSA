class_name CloudLayerRenderer
extends Node2D
## Multi-layer animated polar cloud system in floating-origin coordinates (v0.03.1).
## Differentiated angular wind drift across low, mid, high cirrus, and orbital bands,
## with sunlit upper crests and cool underside shading.

var planet: CelestialBodyData = null
var origin: FloatingOrigin = null

var _elapsed_time: float = 0.0
var _local_clouds: Array[Dictionary] = []
var _orbital_wisps: Array[Dictionary] = []


func setup(p_planet: CelestialBodyData, p_origin: FloatingOrigin) -> void:
	planet = p_planet
	origin = p_origin
	_elapsed_time = 0.0
	_generate_deterministic_clouds()


func update_visuals(delta: float) -> void:
	_elapsed_time += maxf(delta, 0.0)
	queue_redraw()


func _generate_deterministic_clouds() -> void:
	_local_clouds.clear()
	_orbital_wisps.clear()

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261220

	# Low polar cumulus (850 - 2,400 m)
	for _i: int in range(30):
		var width_m: float = rng.randf_range(160.0, 480.0)
		_local_clouds.append({
			"arc_m": rng.randf_range(-18000.0, 18000.0),
			"span_m": 18000.0,
			"alt_m": rng.randf_range(850.0, 2400.0),
			"width_m": width_m,
			"height_m": width_m * rng.randf_range(0.18, 0.28),
			"alpha": rng.randf_range(0.34, 0.56),
			"puffs": rng.randi_range(3, 5),
			"drift_mps": rng.randf_range(6.0, 12.0),
			"layer": 0,
		})

	# Mid stratocumulus (3,800 - 7,500 m)
	for _i: int in range(34):
		var width_m: float = rng.randf_range(450.0, 1400.0)
		_local_clouds.append({
			"arc_m": rng.randf_range(-42000.0, 42000.0),
			"span_m": 42000.0,
			"alt_m": rng.randf_range(3800.0, 7500.0),
			"width_m": width_m,
			"height_m": width_m * rng.randf_range(0.14, 0.22),
			"alpha": rng.randf_range(0.24, 0.44),
			"puffs": rng.randi_range(3, 5),
			"drift_mps": rng.randf_range(14.0, 26.0),
			"layer": 1,
		})

	# High wispy cirrus (10,500 - 16,500 m)
	for _i: int in range(26):
		var width_m: float = rng.randf_range(1200.0, 3200.0)
		_local_clouds.append({
			"arc_m": rng.randf_range(-75000.0, 75000.0),
			"span_m": 75000.0,
			"alt_m": rng.randf_range(10500.0, 16500.0),
			"width_m": width_m,
			"height_m": width_m * rng.randf_range(0.07, 0.12),
			"alpha": rng.randf_range(0.15, 0.29),
			"puffs": 4,
			"drift_mps": rng.randf_range(28.0, 46.0),
			"layer": 2,
		})

	# Global orbital weather streaks (5,500 - 16,500 m)
	for _i: int in range(30):
		_orbital_wisps.append({
			"theta_start": rng.randf_range(0.0, TAU),
			"span_rad": rng.randf_range(0.12, 0.44),
			"alt_m": rng.randf_range(5500.0, 16500.0),
			"thickness_px": rng.randf_range(2.2, 5.4),
			"alpha": rng.randf_range(0.18, 0.40),
			"omega_rad_s": rng.randf_range(0.0007, 0.0021),
		})


func _draw() -> void:
	if planet == null or origin == null:
		return

	var mpp: float = origin.get_meters_per_pixel()
	var local_fade: float = clampf(1.0 - (mpp - 40.0) / 140.0, 0.0, 1.0)
	var orbital_fade: float = clampf((mpp - 60.0) / 180.0, 0.0, 1.0)

	if local_fade > 0.01:
		_draw_local_clouds(local_fade)
	if orbital_fade > 0.01:
		_draw_orbital_cloud_wisps(orbital_fade)


func _draw_local_clouds(fade: float) -> void:
	var ppm: float = origin.pixels_per_meter
	var q_step: int = [3, 2, 1][SimConfig.quality]
	var c_idx: int = 0
	for c: Dictionary in _local_clouds:
		c_idx += 1
		if q_step > 1 and (c_idx % q_step) != 0:
			continue
		var base_arc_m: float = float(c["arc_m"])
		var span_m: float = float(c["span_m"])
		var drift_mps: float = float(c["drift_mps"])
		var arc_m: float = wrapf(base_arc_m + drift_mps * _elapsed_time, -span_m, span_m)
		var alt_m: float = float(c["alt_m"])
		var w_px: float = float(c["width_m"]) * ppm
		var h_px: float = float(c["height_m"]) * ppm

		if w_px < 10.0 or w_px > origin.viewport_size.x * 4.0:
			continue

		var theta: float = arc_m / planet.radius_m
		var world_p: Vec2D = planet.position_m.add(Vec2D.from_polar_north(planet.radius_m + alt_m, theta))
		var center_px: Vector2 = origin.world_to_screen(world_p)
		if not origin.is_screen_point_near_viewport(center_px, w_px * 0.72):
			continue

		var alpha: float = float(c["alpha"]) * fade
		var puffs: int = int(c["puffs"])
		var layer_id: int = int(c["layer"])

		var shade_col: Color = Color(SimConfig.COLOR_CLOUD_SHADE.r, SimConfig.COLOR_CLOUD_SHADE.g, SimConfig.COLOR_CLOUD_SHADE.b, alpha * 0.62)
		var body_col: Color = Color(SimConfig.COLOR_CLOUD_BRIGHT.r, SimConfig.COLOR_CLOUD_BRIGHT.g, SimConfig.COLOR_CLOUD_BRIGHT.b, alpha * 0.88)
		var crest_col: Color = Color(1.0, 1.0, 1.0, alpha * 0.65)

		var right_v: Vector2 = Vector2(cos(theta), sin(theta))
		var up_v: Vector2 = Vector2(sin(theta), -cos(theta))
		var sun_shift: Vector2 = (right_v * 0.16 + up_v * 0.24)
		var denom: float = float(maxi(puffs - 1, 1))

		if layer_id == 2:
			# Feathered high-altitude cirrus streak
			var p_l: Vector2 = center_px - right_v * (w_px * 0.50)
			var p_m: Vector2 = center_px + up_v * (h_px * 0.18)
			var p_r: Vector2 = center_px + right_v * (w_px * 0.52)
			draw_polyline(PackedVector2Array([p_l, p_m, p_r]), Color(0.90, 0.97, 1.0, alpha * 0.45), maxf(h_px * 0.92, 2.5), true)
			draw_polyline(PackedVector2Array([p_l + right_v * (w_px * 0.12), p_m + up_v * (h_px * 0.10), p_r - right_v * (w_px * 0.14)]), Color(1.0, 1.0, 1.0, alpha * 0.62), maxf(h_px * 0.42, 1.4), true)
			continue

		# Sculpted cumulus / stratocumulus with underside shadow & sunlit crest
		for p_idx: int in range(puffs):
			var t: float = (float(p_idx) / denom) - 0.5
			var arch: float = 1.0 - absf(t) * 1.15
			var r_px: float = maxf(h_px * (0.46 + 0.54 * arch), 3.0)
			var offset: Vector2 = right_v * (t * w_px * 0.72) + up_v * (arch * h_px * 0.26)
			draw_circle(center_px + offset - sun_shift * r_px, r_px * 0.98, shade_col)
		for p_idx: int in range(puffs):
			var t: float = (float(p_idx) / denom) - 0.5
			var arch: float = 1.0 - absf(t) * 1.15
			var r_px: float = maxf(h_px * (0.44 + 0.52 * arch), 3.0)
			var offset: Vector2 = right_v * (t * w_px * 0.72) + up_v * (arch * h_px * 0.26)
			draw_circle(center_px + offset, r_px, body_col)
			draw_circle(center_px + offset + sun_shift * (r_px * 0.65), r_px * 0.56, crest_col)


func _draw_orbital_cloud_wisps(fade: float) -> void:
	for w: Dictionary in _orbital_wisps:
		var th0: float = float(w["theta_start"]) + float(w["omega_rad_s"]) * _elapsed_time
		var span: float = float(w["span_rad"])
		var r_m: float = planet.radius_m + float(w["alt_m"])
		var alpha: float = float(w["alpha"]) * fade
		var width_px: float = float(w["thickness_px"])

		var segs: int = 16
		var pts: PackedVector2Array = PackedVector2Array()
		pts.resize(segs + 1)
		for i: int in range(segs + 1):
			var th: float = th0 + span * (float(i) / float(segs))
			pts[i] = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r_m, th)))

		# Soft feathered outer pass + crisp bright core
		draw_polyline(pts, Color(0.76, 0.91, 0.99, alpha * 0.36), width_px * 2.1, true)
		draw_polyline(pts, Color(0.92, 0.98, 1.0, alpha * 0.85), width_px * 0.85, true)
