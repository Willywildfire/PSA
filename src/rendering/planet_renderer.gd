class_name PlanetRenderer
extends Node2D
## Adaptive floating-origin renderer for the polar planet Polaris (R = 300,000 m).
## v0.03.1: Orbital day/night terminator & ice shelves, shader-drawn parallax mountains,
## one seamless textured land/sea mesh with coastal shelf, bevelled sea-ice floes, and lighthouse silhouette at +2,000 m.

const SUN_DIR: Vector2 = Vector2(0.72, -0.69)

var planet: CelestialBodyData = null
var origin: FloatingOrigin = null
var _anim_time: float = 0.0
var _mountains: ColorRect = null
var _surface: Node2D = null
## Arc positions (m) of every coastline, found once from the physical geography.
var _coasts: PackedFloat64Array = PackedFloat64Array()


func setup(p_planet: CelestialBodyData, p_origin: FloatingOrigin) -> void:
	planet = p_planet
	origin = p_origin
	if _globe == null:
		_create_globe()
		_create_local_layers()
	_find_coasts()


func update_visuals(delta: float) -> void:
	_anim_time += delta
	queue_redraw()


func _draw() -> void:
	if planet == null or origin == null:
		return

	var radius_px: float = origin.meters_to_pixels(planet.radius_m)
	var vp_diag: float = origin.viewport_size.length()
	var mpp: float = origin.get_meters_per_pixel()

	# Crossfade the procedural globe underneath the exact collision profile.
	# Also show the full disc if the camera is inside the planet (map panning).
	var cam_dist: float = origin.camera_pos_m.distance_to(planet.position_m)
	var local_weight: float = smoothstep(vp_diag * 1.65, vp_diag * 2.65, radius_px)
	var inside: float = smoothstep(planet.radius_m * 0.88, planet.radius_m * 0.99, cam_dist)
	local_weight *= inside
	self_modulate.a = local_weight
	_mountains.visible = false
	RenderingServer.canvas_item_clear(_surface.get_canvas_item())
	if _globe != null:
		_globe.visible = local_weight < 0.999
	if local_weight < 0.999:
		_draw_full_planet_globe(radius_px, mpp)
	if local_weight > 0.001:
		_draw_local_polar_surface(mpp, local_weight)


var _globe: ColorRect = null


func _draw_full_planet_globe(radius_px: float, _mpp: float) -> void:
	if _globe == null:
		return
	_globe.visible = true
	_globe.size = Vector2.ONE * radius_px * 2.4
	_globe.position = origin.world_to_screen(planet.position_m) - _globe.size * 0.5
	(_globe.material as ShaderMaterial).set_shader_parameter("u_octaves", [3, 4, 5][SimConfig.quality])
	(_globe.material as ShaderMaterial).set_shader_parameter("u_cloud_strength", [0.42, 0.68, 0.85][SimConfig.quality])


func _create_globe() -> void:
	var img := Image.create(2048, 1, false, Image.FORMAT_L8)
	for i: int in range(2048):
		img.set_pixel(i, 0, Color.BLACK if planet.is_ocean_at_angle(TAU * i / 2048.0) else Color.WHITE)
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


func _create_local_layers() -> void:
	_mountains = ColorRect.new()
	_mountains.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mountains.material = ShaderMaterial.new()
	(_mountains.material as ShaderMaterial).shader = preload("res://assets/shaders/polar_mountains.gdshader")
	_mountains.show_behind_parent = true
	_mountains.visible = false
	add_child(_mountains)
	_surface = Node2D.new()
	_surface.material = ShaderMaterial.new()
	(_surface.material as ShaderMaterial).shader = preload("res://assets/shaders/polar_surface.gdshader")
	_surface.show_behind_parent = true
	add_child(_surface)


func _find_coasts() -> void:
	_coasts.clear()
	var half: float = PI * planet.radius_m
	var step_m: float = 20.0
	var x: float = -half
	var was: bool = planet.is_ocean_at_angle(x / planet.radius_m)
	while x < half:
		var nx: float = x + step_m
		var now: bool = planet.is_ocean_at_angle(nx / planet.radius_m)
		if now != was:
			var lo: float = x
			var hi: float = nx
			for _i: int in range(14):
				var m: float = (lo + hi) * 0.5
				if planet.is_ocean_at_angle(m / planet.radius_m) == was:
					lo = m
				else:
					hi = m
			_coasts.append((lo + hi) * 0.5)
		was = now
		x = nx


## Sample positions on a world-anchored grid (stable while panning) plus the exact
## coastlines and profile breaks, so cliffs are drawn where the physics has them.
func _sample_arcs(lo: float, hi: float) -> PackedFloat64Array:
	var target: float = (hi - lo) / float([110, 160, 220][SimConfig.quality])
	var step_m: float = pow(2.0, ceilf(log(target) / log(2.0)))
	var list: Array[float] = []
	var x: float = floorf(lo / step_m) * step_m
	while x < hi + step_m:
		list.append(x)
		x += step_m
	var circ: float = TAU * planet.radius_m
	var flat: float = SimConfig.LAUNCHPAD_FLAT_ZONE_HALF_M
	for c: float in _coasts:
		var cx: float = c + roundf(((lo + hi) * 0.5 - c) / circ) * circ
		for off: float in [-60.0, -24.0, -9.0, -3.0, -0.02, 0.02, 3.0, 9.0, 24.0, 60.0, 160.0, 420.0, 1100.0]:
			if cx + off > lo and cx + off < hi:
				list.append(cx + off)
	for b: float in [-18000.0, -flat, flat, 1945.0, 2000.0, 2055.0]:
		for off: float in [-0.02, 0.02]:
			if b + off > lo and b + off < hi:
				list.append(b + off)
	list.sort()
	return PackedFloat64Array(list)


## Signed distance to the nearest coast: positive over sea, negative on land.
func _coast_distance(arc_m: float, ocean: bool) -> float:
	var circ: float = TAU * planet.radius_m
	var best: float = 100000.0
	for c: float in _coasts:
		best = minf(best, absf(wrapf(arc_m - c, -circ * 0.5, circ * 0.5)))
	best = maxf(best, 0.01)
	return best if ocean else -best


func _draw_local_polar_surface(mpp: float, weight: float) -> void:
	var cam_theta: float = planet.get_angle_from_position(origin.camera_pos_m)
	var cam_alt: float = origin.camera_pos_m.distance_to(planet.position_m) - planet.radius_m
	var cam_arc: float = cam_theta * planet.radius_m
	var vp: Vector2 = origin.viewport_size
	var half_view_m: float = vp.length() * 0.72 * mpp
	var half_span: float = minf(half_view_m + 5.0, planet.radius_m * PI * 0.45)
	if cam_alt > vp.length() * mpp * 1.4 + 2500.0:
		return

	var mountain_fade: float = weight * (1.0 - smoothstep(9.0, 45.0, mpp)) * (1.0 - smoothstep(2500.0, 11000.0, cam_alt))
	if mountain_fade > 0.002:
		_mountains.visible = true
		_mountains.position = origin.screen_shake_offset_px * 0.5 - Vector2(8.0, 8.0)
		_mountains.size = vp + Vector2(16.0, 16.0)
		var mm := _mountains.material as ShaderMaterial
		mm.set_shader_parameter("u_size", _mountains.size)
		mm.set_shader_parameter("u_ppm", origin.pixels_per_meter)
		mm.set_shader_parameter("u_cam_arc", cam_arc)
		mm.set_shader_parameter("u_cam_alt", cam_alt)
		mm.set_shader_parameter("u_opacity", mountain_fade)
		mm.set_shader_parameter("u_quality", SimConfig.quality)

	var arcs: PackedFloat64Array = _sample_arcs(cam_arc - half_span, cam_arc + half_span)
	var count: int = arcs.size()
	var elev: PackedFloat64Array = PackedFloat64Array()
	var ocean: Array[bool] = []
	elev.resize(count)
	ocean.resize(count)
	for i: int in range(count):
		var th: float = arcs[i] / planet.radius_m
		ocean[i] = planet.is_ocean_at_angle(th)
		elev[i] = planet.get_surface_radius_at_angle(th) - planet.radius_m

	var inward: float = minf(maxf(vp.length() * mpp * 1.5, 400.0), planet.radius_m * 0.45)
	var near_d: float = clampf(mpp * 70.0, 40.0, inward * 0.5)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var outline := PackedVector2Array()
	for i: int in range(count):
		var th: float = arcs[i] / planet.radius_m
		var j0: int = maxi(i - 1, 0)
		var j1: int = mini(i + 1, count - 1)
		# Slope from a fixed 25 m stencil: independent of zoom, ignores cliff jumps.
		var slope: float = 0.0
		if not ocean[i] and not ocean[j0] and not ocean[j1]:
			var el: float = planet.get_terrain_elevation_m((arcs[i] - 25.0) / planet.radius_m)
			var er: float = planet.get_terrain_elevation_m((arcs[i] + 25.0) / planet.radius_m)
			slope = clampf((er - el) / 50.0, -2.5, 2.5)
		var data := Color(elev[i], _coast_distance(arcs[i], ocean[i]), slope, 1.0)
		var top: float = 1.5 if ocean[i] else elev[i]
		var rows: Array[float] = [top, top - near_d, -inward]
		for alt: float in rows:
			points.append(origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m + alt, th))))
			uvs.append(Vector2(arcs[i], alt))
			colors.append(data)
		if ocean[i]:
			if outline.size() > 1:
				draw_polyline(outline, Color(0.93, 0.97, 1.0, 0.85), 1.4, true)
			outline.clear()
		else:
			outline.append(points[points.size() - 3])
		if i > 0:
			var b: int = i * 3
			for r: int in range(2):
				indices.append_array(PackedInt32Array([b - 3 + r, b + r, b + r + 1, b - 3 + r, b + r + 1, b - 2 + r]))

	RenderingServer.canvas_item_add_triangle_array(_surface.get_canvas_item(), indices, points, colors, uvs)
	var sm := _surface.material as ShaderMaterial
	sm.set_shader_parameter("u_opacity", weight)
	sm.set_shader_parameter("u_mpp", mpp)
	sm.set_shader_parameter("u_time", _anim_time)
	sm.set_shader_parameter("u_quality", SimConfig.quality)
	if outline.size() > 1:
		draw_polyline(outline, Color(0.93, 0.97, 1.0, 0.85), 1.4, true)

	if mpp < 48.0:
		var theta_min: float = cam_theta - half_span / planet.radius_m
		var theta_max: float = cam_theta + half_span / planet.radius_m
		_draw_sea_ice(theta_min, theta_max, mpp)
		_draw_islet_lighthouse(theta_min, theta_max, mpp)


func _draw_sea_ice(theta_min: float, theta_max: float, mpp: float) -> void:
	var fade: float = clampf(1.0 - (mpp - 8.0) / 38.0, 0.0, 1.0)
	if fade <= 0.01:
		return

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
		var arc_m: float = spec.x + sin(_anim_time * 0.045 + spec.x * 0.074) * 3.5
		var half_w: float = spec.y
		var th: float = arc_m / planet.radius_m
		if th < theta_min - 0.01 or th > theta_max + 0.01:
			continue
		var bob: float = sin(_anim_time * 1.1 + arc_m * 0.03) * 0.22
		# Irregular berg silhouette, fixed per floe (deterministic).
		var rng := RandomNumberGenerator.new()
		rng.seed = int(spec.x)
		var at := func(x: float, h: float) -> Vector2:
			return origin.world_to_screen(planet.position_m.add(Vec2D.from_polar_north(planet.radius_m + h + bob, (arc_m + x * half_w) / planet.radius_m)))
		var top := PackedVector2Array([at.call(-1.0, 0.1)])
		for k: int in range(1, 8):
			var u: float = -1.0 + k * 0.25
			top.append(at.call(u + rng.randf_range(-0.07, 0.07), (0.8 + rng.randf() * half_w * 0.16) * (1.0 - u * u * 0.55)))
		top.append(at.call(1.0, 0.1))
		var keel := PackedVector2Array([at.call(1.0, 0.1)])
		for k: int in range(1, 6):
			var u: float = 1.0 - k / 3.0
			keel.append(at.call(u * 0.92, -rng.randf_range(2.0, 3.0 + half_w * 0.14) * (1.0 - u * u * 0.6)))
		keel.append(at.call(-1.0, 0.1))
		var keel_cols := PackedColorArray()
		for k: int in range(keel.size()):
			var edge: bool = k == 0 or k == keel.size() - 1
			keel_cols.append(Color(0.56, 0.84, 0.90, 0.85 * fade) if edge else Color(0.12, 0.40, 0.56, 0.45 * fade))
		if half_w / mpp < 3.0:
			continue
		draw_polygon(keel, keel_cols)
		var top_cols := PackedColorArray()
		for k: int in range(top.size()):
			var shade: float = rng.randf()
			top_cols.append(Color(0.66, 0.83, 0.94, fade).lerp(Color(0.97, 0.99, 1.0, fade), 1.0 if k % 2 == 0 else shade))
		draw_polygon(top, top_cols)
		draw_polyline(top, Color(1.0, 1.0, 1.0, 0.8 * fade), 1.2, true)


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


func _tri(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	# Skip degenerate triangles, which cannot be triangulated.
	if absf((b - a).cross(c - a)) < 0.5:
		return
	draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([ca, cb, cc]), PackedVector2Array())


func _band(a: Vector2, b: Vector2, c: Vector2, d: Vector2, top: Color, bottom: Color) -> void:
	_tri(a, b, c, top, top, bottom)
	_tri(a, c, d, top, bottom, bottom)
