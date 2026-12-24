class_name CloudLayerRenderer
extends Node2D
## Multi-layer animated polar cloud system in floating-origin coordinates (v0.03.1).
## Differentiated angular wind drift across low, mid, high cirrus, and orbital bands,
## with sunlit upper crests and cool underside shading.

const BANK: Texture2D = preload("res://assets/svg/cloud_bank.svg")
const CIRRUS: Texture2D = preload("res://assets/svg/cloud_cirrus.svg")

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

	# North-pole weather bank, visible on ascent rather than only distant random clouds.
	for i: int in range(7):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var width: float = 260.0 + i * 70.0
		_local_clouds.append({
			"arc_m": side * (120.0 + i * 230.0), "span_m": 18000.0,
			"alt_m": 950.0 + i * 165.0, "width_m": width, "height_m": width * 0.19,
			"alpha": 0.43, "puffs": 5, "drift_mps": 7.0 + i * 0.6, "layer": 0,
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
	for idx: int in range(_local_clouds.size()):
		# Stable subset rather than re-randomising the sky on quality changes.
		if SimConfig.quality == 0 and idx % 3 == 2:
			continue
		if SimConfig.quality == 1 and idx % 5 == 4:
			continue
		var c: Dictionary = _local_clouds[idx]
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
		var layer_id: int = int(c["layer"])
		# Continuous LOD and edge fade for the wraparound of each regional wind band.
		alpha *= smoothstep(9.0, 23.0, w_px) * (1.0 - smoothstep(origin.viewport_size.x * 2.8, origin.viewport_size.x * 4.0, w_px))
		alpha *= 1.0 - smoothstep(span_m * 0.93, span_m, absf(arc_m))
		if alpha < 0.002:
			continue
		var tex: Texture2D = CIRRUS if layer_id == 2 else BANK
		var hw: float = w_px * 0.72
		var hh: float = h_px * (1.24 if layer_id == 2 else 1.55)
		draw_set_transform(center_px, theta, Vector2.ONE)
		var tint := Color(0.94, 0.98, 1.0, alpha * 1.45)
		if layer_id == 2:
			tint.a *= 0.75
		draw_texture_rect(tex, Rect2(-hw, -hh, hw * 2.0, hh * 2.0), false, tint)
		draw_set_transform(Vector2.ZERO)


func _draw_orbital_cloud_wisps(fade: float) -> void:
	for idx: int in range(_orbital_wisps.size()):
		if SimConfig.quality == 0 and idx % 2 == 1:
			continue
		var w: Dictionary = _orbital_wisps[idx]
		var th0: float = float(w["theta_start"]) + float(w["omega_rad_s"]) * _elapsed_time
		var span: float = float(w["span_rad"])
		var r_m: float = planet.radius_m + float(w["alt_m"])
		var alpha: float = float(w["alpha"]) * fade * 0.52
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
