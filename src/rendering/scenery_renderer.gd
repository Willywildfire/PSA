extends Node2D
## v0.03.3: penguin colony, igloos, floodlights and flag around the launchpad.

var _t: float = 0.0
var _power: float = 0.0
const VAPOR: Texture2D = preload("res://assets/svg/vapor_puff.svg")
const LOGO: Texture2D = preload("res://assets/svg/psa_logo.svg")


func _process(delta: float) -> void:
	_t += delta
	var rocket: PenguinRocket = get_node("../PenguinRocket")
	var target: float = 0.0
	if rocket.visible and rocket.sim_body != null and rocket.planet != null and rocket.is_producing_thrust():
		var arc: float = rocket.planet.get_angle_from_position(rocket.sim_body.position_m) * rocket.planet.radius_m
		target = rocket.throttle * (1.0 - smoothstep(25.0, 60.0, absf(arc))) * (1.0 - smoothstep(12.0, 60.0, rocket.get_altitude_m()))
	_power = move_toward(_power, target, delta * (2.4 if target > _power else 0.65))
	queue_redraw()


func _draw() -> void:
	var pad := get_node("../LaunchpadRenderer")
	var origin: FloatingOrigin = pad.origin
	var planet: CelestialBodyData = pad.planet
	if origin == null or planet == null:
		return
	var ppm: float = 1.0 / origin.get_meters_per_pixel()
	var detail_fade: float = smoothstep(1.6, 3.6, ppm)
	self_modulate.a = detail_fade
	if detail_fade < 0.001:
		return
	for item: Array in [["igloo", 17.0, 1.0], ["igloo", 23.5, 0.7], ["flag", 11.0, 1.0],
			["lamp", -4.6, 1.0], ["lamp", 4.6, 1.0],
			["penguin", 6.6, 1.0], ["penguin", 8.1, 0.7], ["penguin", 13.4, 0.9],
			["penguin", -10.6, 0.85], ["penguin", 20.2, 0.8]]:
		var th: float = item[1] / planet.radius_m
		var p: Vector2 = origin.world_to_screen(planet.position_m.add(
				Vec2D.from_polar_north(planet.get_surface_radius_at_angle(th), th)))
		if not origin.is_screen_point_near_viewport(p, ppm * 5.0):
			continue
		# Local frame in metres, y pointing down, feet at (0, 0).
		draw_set_transform(p, th, Vector2.ONE * ppm * float(item[2]))
		match item[0]:
			"penguin": _penguin(item[1])
			"igloo": _igloo()
			"lamp": _lamp(signf(item[1]))
			"flag": _flag()
	_launch_fx(origin, planet, ppm)
	draw_set_transform(Vector2.ZERO)


# Fixed pool computed from time: no nodes and no per-particle state.
func _launch_fx(origin: FloatingOrigin, planet: CelestialBodyData, ppm: float) -> void:
	var base: Vector2 = origin.world_to_screen(planet.position_m.add(
			Vec2D.from_polar_north(planet.get_surface_radius_at_angle(0.0), 0.0)))
	if not origin.is_screen_point_near_viewport(base, ppm * 35.0):
		return
	draw_set_transform(base, 0.0, Vector2.ONE * ppm)
	# Blinking tower beacons and fuel pipe towards the pad.
	draw_line(Vector2(-22, -0.35), Vector2(-7.5, -0.35), Color(0.45, 0.55, 0.70), 0.22)
	for x: int in range(-21, -7, 2):
		draw_line(Vector2(x, -0.35), Vector2(x, 0), Color(0.12, 0.18, 0.30), 0.14)
	if fmod(_t, 1.2) < 0.6:
		for x: float in [-4.6, 4.6]:
			_oval(Vector2(x, -3.6), 0.55, 0.55, Color(1.0, 0.2, 0.15, 0.3))
			_oval(Vector2(x, -3.6), 0.16, 0.16, Color(1.0, 0.35, 0.25))
	# Ground smoke only while the rocket is close to the pad.
	var k: float = _power
	if k <= 0.01:
		return
	_oval(Vector2(0, -0.5), 7.0, 2.6, Color(1.0, 0.55, 0.2, 0.22 * k))
	for i: int in range([20, 42, 70][SimConfig.quality]):
		var age: float = fmod(_t * 0.55 + i * 0.618, 1.0)
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var spread: float = 1.0 - pow(1.0 - age, 2.0)
		var p := Vector2(side * spread * (8.0 + (i % 7) * 2.0), -0.4 - age * (1.0 + (i % 5) * 0.9))
		var r: float = 0.5 + age * 2.4
		var col := Color(1.0, 0.72, 0.5).lerp(Color(0.72, 0.74, 0.90), minf(age * 2.5, 1.0))
		col.a = (1.0 - age) * 0.55 * k
		var sz := Vector2(r * 3.0, r * 1.9)
		draw_texture_rect(VAPOR, Rect2(p - sz * 0.5, sz), false, col)
		if i % 3 == 0:
			_oval(Vector2(p.x * 1.25, p.y * 2.0), 0.07, 0.07, Color(0.9, 0.97, 1.0, (1.0 - age) * k))


func _oval(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i: int in range(20):
		pts.append(c + Vector2(cos(TAU * i / 20.0) * rx, sin(TAU * i / 20.0) * ry))
	draw_colored_polygon(pts, col)


func _poly(pts: Array, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array(pts), col)


func _penguin(phase: float) -> void:
	var bob: float = absf(sin(_t * 2.2 + phase)) * 0.06
	var black := Color(0.05, 0.08, 0.16)
	var orange := Color(1.0, 0.58, 0.16)
	_oval(Vector2(0, 0), 0.6, 0.09, Color(0, 0, 0, 0.3))
	_oval(Vector2(-0.22, -0.06), 0.22, 0.08, orange)
	_oval(Vector2(0.22, -0.06), 0.22, 0.08, orange)
	_oval(Vector2(0, -0.72 - bob), 0.48, 0.68, black)
	_oval(Vector2(0, -0.62 - bob), 0.33, 0.52, Color(0.96, 0.96, 0.98))
	_oval(Vector2(0, -1.42 - bob), 0.36, 0.34, black)
	var wave: float = sin(_t * 6.0 + phase) * 0.25
	_poly([Vector2(-0.4, -1.0 - bob), Vector2(-0.82, -0.75 - bob + wave), Vector2(-0.42, -0.6 - bob)], black)
	_poly([Vector2(0.4, -1.0 - bob), Vector2(0.64, -0.45 - bob), Vector2(0.4, -0.6 - bob)], black)
	for sx: float in [-0.13, 0.13]:
		_oval(Vector2(sx, -1.48 - bob), 0.09, 0.1, Color.WHITE)
		_oval(Vector2(sx, -1.47 - bob), 0.045, 0.055, black)
	_poly([Vector2(-0.13, -1.34 - bob), Vector2(0.13, -1.34 - bob), Vector2(0, -1.16 - bob)], orange)
	# Orange mission scarf
	draw_line(Vector2(-0.34, -1.12 - bob), Vector2(0.34, -1.12 - bob), Color(0.95, 0.35, 0.2), 0.12, true)


func _igloo() -> void:
	var dome := PackedVector2Array()
	for i: int in range(21):
		dome.append(Vector2(-cos(PI * i / 20.0) * 2.8, -sin(PI * i / 20.0) * 2.3))
	draw_colored_polygon(dome, Color(0.70, 0.76, 0.93))
	draw_polyline(dome, Color(1.0, 0.82, 0.80), 0.14, true)
	for row: float in [0.55, 1.15, 1.7]:
		var w: float = 2.8 * sqrt(1.0 - pow(row / 2.3, 2.0))
		draw_line(Vector2(-w, -row), Vector2(w, -row), Color(0.45, 0.52, 0.76), 0.07, true)
	_oval(Vector2(0, -0.6), 1.5, 1.2, Color(1.0, 0.65, 0.2, 0.16))
	_poly([Vector2(-0.6, 0), Vector2(-0.6, -0.7), Vector2(-0.3, -1.05), Vector2(0.3, -1.05), Vector2(0.6, -0.7), Vector2(0.6, 0)], Color(1.0, 0.72, 0.28))


func _lamp(side: float) -> void:
	var head := Vector2(0, -3.2)
	_poly([head, Vector2(-side * 5.0, 0.0), Vector2(-side * 2.0, 0.0)], Color(1.0, 0.86, 0.55, 0.13))
	draw_line(Vector2.ZERO, head, Color(0.12, 0.18, 0.30), 0.16, true)
	_oval(head, 0.7, 0.7, Color(1.0, 0.75, 0.3, 0.22))
	_oval(head, 0.24, 0.2, Color(1.0, 0.88, 0.5))


func _flag() -> void:
	draw_line(Vector2.ZERO, Vector2(0, -4.2), Color(0.8, 0.85, 0.95), 0.12, true)
	var top: Array = []
	var bottom: Array = []
	for i: int in range(7):
		var wy: float = sin(_t * 4.0 - i * 0.9) * 0.04 * i
		top.append(Vector2(i * 0.35, -4.2 + wy))
		bottom.push_front(Vector2(i * 0.35, -3.0 + wy))
	_poly(top + bottom, Color(1.0, 0.50, 0.18))
	draw_texture_rect(LOGO, Rect2(0.62, -3.98, 0.72, 0.72), false)
