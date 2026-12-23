class_name PlanetRenderer
extends Node2D
## Adaptive floating-origin renderer for the polar planet Polaris (R = 300,000 m).
## v0.03.1: Orbital day/night terminator & ice shelves, 3-layer aerial-perspective mountains,
## geological strata & glacier crevasses, coastal cliff at +240 m, animated ocean waves
## with specular solar glints, bevelled sea-ice floes, and lighthouse silhouette at +2,000 m.

const SUN_DIR: Vector2 = Vector2(0.72, -0.69)

var planet: CelestialBodyData = null
var origin: FloatingOrigin = null
var _anim_time: float = 0.0


func setup(p_planet: CelestialBodyData, p_origin: FloatingOrigin) -> void:
	planet = p_planet
	origin = p_origin
	if _globe == null:
		_create_globe()


func update_visuals(delta: float) -> void:
	_anim_time += delta
	queue_redraw()


func _draw() -> void:
	if planet == null or origin == null:
		return

	var radius_px: float = origin.meters_to_pixels(planet.radius_m)
	var vp_diag: float = origin.viewport_size.length()
	var mpp: float = origin.get_meters_per_pixel()

	if _globe != null:
		_globe.visible = false
	if radius_px <= vp_diag * 2.4:
		_draw_full_planet_globe(radius_px, mpp)
	else:
		_draw_local_polar_surface(mpp)


var _globe: ColorRect = null


func _draw_full_planet_globe(radius_px: float, mpp: float) -> void:
	if _globe == null:
		return
	_globe.visible = true
	_globe.size = Vector2.ONE * radius_px * 2.4
	_globe.position = origin.world_to_screen(planet.position_m) - _globe.size * 0.5
	(_globe.material as ShaderMaterial).set_shader_parameter("u_octaves", [3, 4, 5][SimConfig.quality])
	if mpp < 320.0:
		_draw_background_mountains(mpp)


func _create_globe() -> void:
	var img := Image.create(512, 1, false, Image.FORMAT_L8)
	for i: int in range(512):
		img.set_pixel(i, 0, Color.BLACK if planet.is_ocean_at_angle(TAU * i / 512.0) else Color.WHITE)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/planet_globe.gdshader")
	mat.set_shader_parameter("u_land", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("u_sun", SUN_DIR)
	_globe = ColorRect.new()
	_globe.material = mat
	_globe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_globe.show_behind_parent = true
	_globe.visible = false
	add_child(_globe)


func _draw_terminator_crescent(center_px: Vector2, radius_px: float, center_ang: float, half_span_mul: float, alpha: float) -> void:
	var segs: int = 36
	var half_span: float = PI * half_span_mul
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segs * 2)
	for i: int in range(segs):
		var t: float = float(i) / float(segs - 1)
		var a: float = center_ang - half_span + 2.0 * half_span * t
		pts[i] = center_px + Vector2(cos(a), sin(a)) * radius_px
	for i: int in range(segs):
		var t_back: float = 1.0 - float(i) / float(segs - 1)
		var a: float = center_ang - half_span + 2.0 * half_span * t_back
		var depth: float = 0.08 + 0.52 * sin(t_back * PI)
		var r_in: float = radius_px * (1.0 - depth)
		pts[segs + i] = center_px + Vector2(cos(a), sin(a)) * r_in
	draw_colored_polygon(pts, Color(0.020, 0.047, 0.098, alpha))


func _draw_orbital_continent_patch(i_start: int, i_end: int, segments: int) -> void:
	var count: int = i_end - i_start + 1
	if count < 2:
		return

	var denom: float = float(maxi(count - 1, 1))

	# Outer submerged coastal shelf tint
	var shelf_poly: PackedVector2Array = PackedVector2Array()
	for k: int in range(count):
		var idx: int = i_start + k
		var theta: float = (float(idx) / float(segments)) * TAU
		shelf_poly.append(origin.world_to_screen(planet.get_surface_point_m(theta)))
	for k: int in range(count - 1, -1, -1):
		var idx: int = i_start + k
		var theta: float = (float(idx) / float(segments)) * TAU
		var t_edge: float = sin((float(k) / denom) * PI)
		var depth_frac: float = 0.08 + 0.16 * t_edge
		var inner_r: float = planet.radius_m * (1.0 - depth_frac)
		shelf_poly.append(origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(inner_r, theta))))
	if shelf_poly.size() >= 3:
		draw_colored_polygon(shelf_poly, Color(0.32, 0.56, 0.74, 0.85))

	# Main glacial ice body
	var ice_poly: PackedVector2Array = PackedVector2Array()
	for k: int in range(count):
		var idx: int = i_start + k
		var theta: float = (float(idx) / float(segments)) * TAU
		ice_poly.append(origin.world_to_screen(planet.get_surface_point_m(theta)))
	for k: int in range(count - 1, -1, -1):
		var idx: int = i_start + k
		var theta: float = (float(idx) / float(segments)) * TAU
		var t_edge: float = sin((float(k) / denom) * PI)
		var depth_frac: float = 0.04 + 0.11 * t_edge
		var inner_r: float = planet.radius_m * (1.0 - depth_frac)
		ice_poly.append(origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(inner_r, theta))))
	if ice_poly.size() >= 3:
		draw_colored_polygon(ice_poly, Color(0.76, 0.91, 0.98, 0.95))

	# Bright snow cap strip
	var top_strip: PackedVector2Array = PackedVector2Array()
	for k: int in range(count):
		var idx: int = i_start + k
		var theta: float = (float(idx) / float(segments)) * TAU
		top_strip.append(origin.world_to_screen(planet.get_surface_point_m(theta)))
	for k: int in range(count - 1, -1, -1):
		var idx: int = i_start + k
		var theta: float = (float(idx) / float(segments)) * TAU
		var r_sub: float = planet.radius_m * 0.983
		top_strip.append(origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r_sub, theta))))
	if top_strip.size() >= 3:
		draw_colored_polygon(top_strip, SimConfig.COLOR_ICE_WHITE)


func _draw_local_polar_surface(mpp: float) -> void:
	var cam_rel: Vec2D = origin.camera_pos_m.sub(planet.position_m)
	var cam_dist: float = cam_rel.length()
	var cam_theta: float = planet.get_angle_from_position(origin.camera_pos_m)

	var half_view_m: float = origin.viewport_size.length() * 0.72 * mpp
	var half_span_rad: float = clampf(half_view_m / planet.radius_m + 0.0025, 0.0004, PI * 0.45)

	var cam_alt: float = cam_dist - planet.radius_m
	if cam_alt > origin.viewport_size.length() * mpp * 1.4 + 2500.0:
		return

	_draw_background_mountains(mpp)

	var samples: int = 128
	var theta_min: float = cam_theta - half_span_rad
	var theta_max: float = cam_theta + half_span_rad
	var step_theta: float = (theta_max - theta_min) / float(samples)

	var inward_depth_m: float = minf(maxf(origin.viewport_size.length() * mpp * 1.5, 400.0), planet.radius_m * 0.45)

	var surf_pts: PackedVector2Array = PackedVector2Array()
	var sea_pts: PackedVector2Array = PackedVector2Array()
	var deep_pts: PackedVector2Array = PackedVector2Array()
	var crust_inner_pts: PackedVector2Array = PackedVector2Array()
	var is_ocean_arr: Array[bool] = []
	var theta_arr: PackedFloat64Array = PackedFloat64Array()
	var r_surf_arr: PackedFloat64Array = PackedFloat64Array()

	surf_pts.resize(samples + 1)
	sea_pts.resize(samples + 1)
	deep_pts.resize(samples + 1)
	crust_inner_pts.resize(samples + 1)
	is_ocean_arr.resize(samples + 1)
	theta_arr.resize(samples + 1)
	r_surf_arr.resize(samples + 1)

	var crust_thickness_m: float = clampf(mpp * 9.0, 2.2, 420.0)

	for i: int in range(samples + 1):
		var th: float = theta_min + float(i) * step_theta
		theta_arr[i] = th
		is_ocean_arr[i] = planet.is_ocean_at_angle(th)

		var r_surf: float = planet.get_surface_radius_at_angle(th)
		r_surf_arr[i] = r_surf
		surf_pts[i] = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r_surf, th)))
		sea_pts[i] = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m, th)))
		deep_pts[i] = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m - inward_depth_m, th)))
		crust_inner_pts[i] = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r_surf - crust_thickness_m, th)))

	var strata_band_m: float = clampf(mpp * 26.0, 6.0, 600.0)
	var ice_sub_d: float = clampf(mpp * 44.0, 12.0, 1150.0)
	var shallow_d: float = clampf(mpp * 26.0, 5.0, 620.0)
	var mid_d: float = clampf(mpp * 68.0, 16.0, 1500.0)

	for i: int in range(samples):
		var quad: PackedVector2Array = PackedVector2Array([
			surf_pts[i],
			surf_pts[i + 1],
			deep_pts[i + 1],
			deep_pts[i]
		])
		if is_ocean_arr[i] and is_ocean_arr[i + 1]:
			var deep := Color(0.012, 0.05, 0.12)
			_band(sea_pts[i], sea_pts[i + 1], deep_pts[i + 1], deep_pts[i], SimConfig.COLOR_ARCTIC_OCEAN, deep)
			var p_mid0: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m - mid_d, theta_arr[i])))
			var p_mid1: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m - mid_d, theta_arr[i + 1])))
			draw_colored_polygon(PackedVector2Array([sea_pts[i], sea_pts[i + 1], p_mid1, p_mid0]), Color(0.075, 0.285, 0.435, 1.0))
			var p_sh0: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m - shallow_d, theta_arr[i])))
			var p_sh1: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m - shallow_d, theta_arr[i + 1])))
			draw_colored_polygon(PackedVector2Array([sea_pts[i], sea_pts[i + 1], p_sh1, p_sh0]), SimConfig.COLOR_OCEAN_SURFACE)
		else:
			_band(surf_pts[i], surf_pts[i + 1], deep_pts[i + 1], deep_pts[i], SimConfig.COLOR_BEDROCK_DARK.lightened(0.12), Color(0.015, 0.03, 0.07))
			var r0: float = r_surf_arr[i]
			var r1: float = r_surf_arr[i + 1]
			# Mid geological slate stratum
			var p_st0: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r0 - ice_sub_d - strata_band_m, theta_arr[i])))
			var p_st1: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r1 - ice_sub_d - strata_band_m, theta_arr[i + 1])))
			var p_ice0: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r0 - ice_sub_d, theta_arr[i])))
			var p_ice1: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r1 - ice_sub_d, theta_arr[i + 1])))
			_band(p_ice0, p_ice1, p_st1, p_st0, Color(0.27, 0.47, 0.65), Color(0.13, 0.24, 0.39))
			# Glacial sub-crust ice
			_band(surf_pts[i], surf_pts[i + 1], p_ice1, p_ice0, Color(0.80, 0.93, 1.0), SimConfig.COLOR_GLACIER_SHADOW.darkened(0.15))
			# Bright snow crust cap
			draw_colored_polygon(
				PackedVector2Array([surf_pts[i], surf_pts[i + 1], crust_inner_pts[i + 1], crust_inner_pts[i]]),
				SimConfig.COLOR_ICE_WHITE
			)

	if mpp < 22.0:
		_draw_glacier_crevasses(theta_min, theta_max, mpp)

	if mpp < 48.0:
		_draw_coastal_cliff(theta_min, theta_max, mpp)
		_draw_arctic_ocean_details(theta_min, theta_max, mpp)
		_draw_islet_lighthouse(theta_min, theta_max, mpp)

	draw_polyline(surf_pts, Color(0.94, 0.99, 1.0, 0.90), 2.1, true)


func _draw_background_mountains(mpp: float) -> void:
	var fade: float = clampf(1.0 - (mpp - 45.0) / 220.0, 0.0, 1.0)
	if fade <= 0.01:
		return
	# [max height m, seed, lit colour, shade colour], far to near
	var layers: Array = [
		[900.0, 11, Color(0.66, 0.46, 0.66), Color(0.44, 0.34, 0.60)],
		[520.0, 23, Color(0.42, 0.40, 0.66), Color(0.26, 0.28, 0.52)],
		[240.0, 37, Color(0.22, 0.34, 0.56), Color(0.11, 0.20, 0.40)],
	]
	for l: int in range(3):
		var rng := RandomNumberGenerator.new()
		rng.seed = layers[l][1]
		var x: float = -7000.0
		while x < 2500.0:
			var h: float = minf(layers[l][0] * rng.randf_range(0.45, 1.0), (10.0 - 2.5 * l) * rng.randf_range(0.6, 1.0) + absf(x) * 0.3)
			var hb: float = h * rng.randf_range(1.7, 2.5)
			var th: float = x / planet.radius_m
			var px: float = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m, th))).x
			if absf(px - origin.viewport_size.x * 0.5) < origin.viewport_size.x * 0.6 + hb / mpp and hb / mpp > 3.0:
				var lit: Color = layers[l][2]
				var shade: Color = layers[l][3]
				lit.a = fade
				shade.a = fade
				_draw_faceted_mountain(x, h, hb, lit, shade, true)
			x += hb * rng.randf_range(0.65, 1.0)


func _draw_faceted_mountain(arc_center_m: float, height_m: float, half_base_m: float, lit_col: Color, shade_col: Color, draw_ridge_cap: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2(arc_center_m, height_m))
	var at := func(x: float, h: float) -> Vector2:
		var th: float = (arc_center_m + x * half_base_m) / planet.radius_m
		return origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m + h * height_m, th)))
	# Ridge profile in normalized units (x: -1..1, y: 0..1)
	var ridge: Array[Vector2] = [Vector2(-1.0, 0.0)]
	for side: float in [-1.0, 1.0]:
		var xs: Array = [0.78, 0.56, 0.36, 0.17]
		if side > 0.0:
			ridge.append(Vector2(0.0, 1.0))
			xs.reverse()
		for x: float in xs:
			ridge.append(Vector2(x * side, clampf(pow(1.0 - x, 1.15) + rng.randf_range(-0.07, 0.09), 0.04, 0.93)))
	ridge.append(Vector2(1.0, 0.0))

	var haze := Color(0.80, 0.55, 0.68, lit_col.a)
	var foot: Vector2 = at.call(0.12, -0.02)
	for k: int in range(ridge.size() - 1):
		var a: Vector2 = ridge[k]
		var b: Vector2 = ridge[k + 1]
		var col: Color = lit_col if k < ridge.size() / 2 else shade_col
		if k % 2 == 1:
			col = col.darkened(0.07)
		_tri(at.call(a.x, a.y), at.call(b.x, b.y), foot, col, col, col.lerp(haze, 0.45))

	if draw_ridge_cap:
		var mid: int = ridge.size() / 2
		var peak: Vector2 = at.call(0.0, 1.0)
		var snow := Color(1.0, 0.82, 0.78, lit_col.a).lerp(lit_col, 0.15)
		var snow_shade := Color(0.62, 0.64, 0.88, lit_col.a).lerp(shade_col, 0.2)
		for side: int in [-1, 1]:
			var p1: Vector2 = ridge[mid + side]
			var p2: Vector2 = ridge[mid + side * 2]
			var col: Color = snow if side < 0 else snow_shade
			var low: Vector2 = at.call(p2.x * 0.55, p2.y * 0.9)
			var tongue: Vector2 = at.call(0.04, 0.50)
			_tri(peak, at.call(p1.x, p1.y), tongue, col, col, col)
			_tri(at.call(p1.x, p1.y), low, tongue, col, col, col)


func _tri(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	# Skip degenerate triangles, which cannot be triangulated.
	if absf((b - a).cross(c - a)) < 0.5:
		return
	draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([ca, cb, cc]), PackedVector2Array())


func _draw_glacier_crevasses(theta_min: float, theta_max: float, mpp: float) -> void:
	var fade: float = clampf(1.0 - (mpp - 4.0) / 18.0, 0.0, 1.0)
	if fade <= 0.02:
		return

	var cracks_m: Array[float] = [-215.0, -148.0, -92.0, -48.0, 42.0, 88.0, 134.0, 192.0, 218.0, -320.0, -460.0]
	var col_crack: Color = Color(0.32, 0.58, 0.78, 0.36 * fade)
	for arc_m: float in cracks_m:
		var th: float = arc_m / planet.radius_m
		if th < theta_min - 0.002 or th > theta_max + 0.002:
			continue
		if planet.is_ocean_at_angle(th):
			continue
		var r_surf: float = planet.get_surface_radius_at_angle(th)
		var depth_m: float = 2.6 + fposmod(absf(arc_m) * 0.13, 3.8)
		var slant_m: float = 1.4 if int(absf(arc_m)) % 2 == 0 else -1.4
		var p_top: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r_surf - 0.4, th)))
		var p_bot: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r_surf - depth_m, (arc_m + slant_m) / planet.radius_m)))
		if origin.is_screen_point_near_viewport(p_top, 60.0):
			draw_line(p_top, p_bot, col_crack, clampf(0.18 / maxf(mpp, 0.02), 1.0, 2.2), true)


func _draw_coastal_cliff(theta_min: float, theta_max: float, mpp: float) -> void:
	var fade: float = clampf(1.0 - (mpp - 8.0) / 38.0, 0.0, 1.0)
	if fade <= 0.02:
		return

	var th_coast: float = 240.0 / planet.radius_m
	if th_coast < theta_min - 0.004 or th_coast > theta_max + 0.004:
		return

	var r_top: float = planet.get_surface_radius_at_angle((236.0) / planet.radius_m) + 0.25
	var r_mid: float = planet.radius_m - 6.0
	var r_bot: float = planet.radius_m - 22.0

	var p0: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r_top, 232.0 / planet.radius_m)))
	var p1: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r_top - 0.3, 240.0 / planet.radius_m)))
	var p2: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r_mid, 246.0 / planet.radius_m)))
	var p3: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r_bot, 250.0 / planet.radius_m)))
	var p4: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(r_bot, 232.0 / planet.radius_m)))

	draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3, p4]), Color(0.45, 0.70, 0.86, 0.94 * fade))
	draw_line(p0, p1, Color(0.95, 0.99, 1.0, fade), 2.4, true)
	draw_line(p1, p2, Color(0.28, 0.50, 0.68, 0.85 * fade), 2.0, true)

	# Sea-foam lapping against the ice cliff
	var foam_bob: float = sin(_anim_time * 2.1) * 1.4
	var pf0: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m + 0.15, (240.0) / planet.radius_m)))
	var pf1: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m + 0.1, (254.0 + foam_bob) / planet.radius_m)))
	draw_line(pf0, pf1, Color(0.88, 0.98, 1.0, 0.78 * fade), clampf(0.45 / maxf(mpp, 0.04), 1.6, 4.0), true)


func _draw_arctic_ocean_details(theta_min: float, theta_max: float, mpp: float) -> void:
	var fade: float = clampf(1.0 - (mpp - 8.0) / 38.0, 0.0, 1.0)
	if fade <= 0.01:
		return

	# Animated surface waves & solar specular glints across the East Arctic Ocean bay
	var wave_start_m: float = maxf(255.0, theta_min * planet.radius_m)
	var wave_end_m: float = minf(15950.0, theta_max * planet.radius_m)
	if wave_end_m > wave_start_m:
		var spacing_m: float = clampf(mpp * 28.0, 6.0, 95.0)
		var start_idx: int = int(floor(wave_start_m / spacing_m))
		var end_idx: int = int(ceil(wave_end_m / spacing_m))
		var max_waves: int = [32, 60, 90][SimConfig.quality]
		var step_i: int = maxi(1, int(ceil(float(end_idx - start_idx) / float(max_waves))))
		var idx: int = start_idx
		while idx <= end_idx:
			var arc_m: float = float(idx) * spacing_m
			var th: float = arc_m / planet.radius_m
			if planet.is_ocean_at_angle(th):
				var wave_h: float = sin(_anim_time * 1.9 + arc_m * 0.055) * 0.35
				var half_w_m: float = spacing_m * 0.36
				var p_l: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m + wave_h, (arc_m - half_w_m) / planet.radius_m)))
				var p_c: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m + wave_h + 0.32, th)))
				var p_r: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m + wave_h, (arc_m + half_w_m) / planet.radius_m)))
				if origin.is_screen_point_near_viewport(p_c, 80.0):
					var glint: float = pow(maxf(0.5 + 0.5 * sin(_anim_time * 2.6 + arc_m * 0.13), 0.0), 3.0)
					draw_polyline(PackedVector2Array([p_l, p_c, p_r]), Color(0.55, 0.89, 0.96, (0.28 + 0.42 * glint) * fade), 1.8, true)
					if glint > 0.55:
						draw_circle(p_c, clampf(0.28 / maxf(mpp, 0.05), 1.4, 3.2), Color(0.95, 0.99, 1.0, (glint - 0.5) * 1.1 * fade))
			idx += step_i

	# Bevelled floating sea-ice floes
	var floe_specs: Array[Vector2] = [
		Vector2(340.0, 16.0),
		Vector2(490.0, 24.0),
		Vector2(720.0, 32.0),
		Vector2(1050.0, 28.0),
		Vector2(1420.0, 38.0),
		Vector2(2480.0, 42.0),
		Vector2(3100.0, 55.0),
		Vector2(4150.0, 48.0),
	]

	for spec: Vector2 in floe_specs:
		var arc_m: float = spec.x
		var half_w: float = spec.y
		var th: float = arc_m / planet.radius_m
		if th < theta_min - 0.01 or th > theta_max + 0.01:
			continue
		var bob: float = sin(_anim_time * 1.1 + arc_m * 0.03) * 0.22
		var th_l: float = (arc_m - half_w) / planet.radius_m
		var th_l_in: float = (arc_m - half_w * 0.78) / planet.radius_m
		var th_r_in: float = (arc_m + half_w * 0.78) / planet.radius_m
		var th_r: float = (arc_m + half_w) / planet.radius_m
		var top_r: float = planet.radius_m + 1.45 + bob
		var water_r: float = planet.radius_m - 0.1 + bob
		var bot_r: float = planet.radius_m - 2.3 + bob

		var p0: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(top_r, th_l_in)))
		var p1: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(top_r + 0.25, th_r_in)))
		var p2: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(water_r, th_r)))
		var p3: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(bot_r, th_r_in)))
		var p4: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(bot_r, th_l_in)))
		var p5: Vector2 = origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(water_r, th_l)))

		# Submerged turquoise ice skirt
		draw_colored_polygon(PackedVector2Array([p5, p2, p3, p4]), Color(0.28, 0.72, 0.80, 0.78 * fade))
		# Crisp bevelled snow top
		draw_colored_polygon(PackedVector2Array([p0, p1, p2, p5]), Color(0.89, 0.97, 1.0, 0.95 * fade))
		draw_line(p0, p1, Color(1.0, 1.0, 1.0, 0.9 * fade), 1.8, true)
		draw_line(p4, p3, Color(0.329, 0.875, 0.788, 0.62 * fade), 1.8, true)


func _draw_islet_lighthouse(theta_min: float, theta_max: float, mpp: float) -> void:
	# Mission 02 teaser landmark: "El far del sud" perched on the snowy islet at +2,000 m.
	var th: float = 2000.0 / planet.radius_m
	if th < theta_min - 0.005 or th > theta_max + 0.005:
		return
	var fade: float = clampf(1.0 - (mpp - 12.0) / 36.0, 0.0, 1.0)
	if fade <= 0.02:
		return

	var base_r: float = planet.get_surface_radius_at_angle(th) - 0.8
	var base_m: Vec2D = planet.position_m.add(Vec2D.from_polar_north(base_r, th))
	var base_px: Vector2 = origin.world_to_screen(base_m)
	if not origin.is_screen_point_near_viewport(base_px, 160.0):
		return

	var ppm: float = origin.pixels_per_meter
	var tower_h: float = maxf(18.0 * ppm, 10.0)
	var base_w: float = maxf(5.6 * ppm, 3.2)
	var top_w: float = base_w * 0.60

	draw_set_transform(base_px, th, Vector2.ONE)

	# Rotating warm polar lighthouse beam
	var sweep: float = sin(_anim_time * 1.15)
	var beam_alpha: float = (0.14 + 0.16 * absf(sweep)) * fade
	var beam_len: float = maxf(95.0 * ppm, 48.0)
	var beam_dir: float = -1.0 if sweep < 0.0 else 1.0
	var lamp_y: float = -tower_h - maxf(1.8 * ppm, 1.5)
	var beam_poly: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, lamp_y),
		Vector2(beam_dir * beam_len, lamp_y - beam_len * 0.18),
		Vector2(beam_dir * beam_len, lamp_y + beam_len * 0.14),
	])
	draw_colored_polygon(beam_poly, Color(1.0, 0.80, 0.45, beam_alpha))

	# Striped tower silhouette (ice-white & PSA orange)
	var tower_poly: PackedVector2Array = PackedVector2Array([
		Vector2(-base_w * 0.5, 0.0),
		Vector2(base_w * 0.5, 0.0),
		Vector2(top_w * 0.5, -tower_h),
		Vector2(-top_w * 0.5, -tower_h),
	])
	draw_colored_polygon(tower_poly, Color(0.89, 0.96, 1.0, fade))

	var stripe_y0: float = -tower_h * 0.36
	var stripe_y1: float = -tower_h * 0.64
	var w0: float = lerpf(base_w, top_w, 0.36) * 0.5
	var w1: float = lerpf(base_w, top_w, 0.64) * 0.5
	draw_colored_polygon(PackedVector2Array([
		Vector2(-w0, stripe_y0),
		Vector2(w0, stripe_y0),
		Vector2(w1, stripe_y1),
		Vector2(-w1, stripe_y1),
	]), Color(1.0, 0.569, 0.239, fade))

	# Lantern room & glowing beacon
	draw_rect(Rect2(-top_w * 0.68, -tower_h - maxf(3.2 * ppm, 2.5), top_w * 1.36, maxf(3.2 * ppm, 2.5)), Color(0.043, 0.098, 0.188, fade), true)
	draw_circle(Vector2(0.0, lamp_y), maxf(2.2 * ppm, 2.4), Color(1.0, 0.72, 0.36, 0.42 * fade))
	draw_circle(Vector2(0.0, lamp_y), maxf(1.1 * ppm, 1.6), Color(1.0, 0.96, 0.82, fade))

	# Conical roof cap
	var roof_y: float = -tower_h - maxf(3.2 * ppm, 2.5)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-top_w * 0.80, roof_y),
		Vector2(top_w * 0.80, roof_y),
		Vector2(0.0, roof_y - maxf(2.8 * ppm, 2.0)),
	]), Color(0.11, 0.22, 0.36, fade))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _band(a: Vector2, b: Vector2, c: Vector2, d: Vector2, top: Color, bottom: Color) -> void:
	_tri(a, b, c, top, top, bottom)
	_tri(a, c, d, top, bottom, bottom)
