class_name EngineGlow
extends Node2D
## Llum càlida del motor sobre el terreny i la plataforma (només visual).
## Mescla normal: sobre neu clara una mescla additiva satura a blanc i perd el taronja.

const FADE_HEIGHT_M: float = 90.0

var _tex: GradientTexture2D


func _init() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	g.colors = PackedColorArray([
		Color(1.0, 0.72, 0.3, 1.0), Color(1.0, 0.54, 0.2, 0.62),
		Color(1.0, 0.42, 0.12, 0.2), Color(1.0, 0.35, 0.08, 0.0)])
	_tex = GradientTexture2D.new()
	_tex.gradient = g
	_tex.width = 256
	_tex.height = 256
	_tex.fill = GradientTexture2D.FILL_RADIAL
	_tex.fill_from = Vector2(0.5, 0.5)
	_tex.fill_to = Vector2(1.0, 0.5)


var _ground_px: Vector2
var _nozzle_px: Vector2
var _up_angle: float = 0.0
var _ppm: float = 1.0
var _power: float = 0.0
var _near: float = 0.0


func update_glow(planet: CelestialBodyData, origin: FloatingOrigin, nozzle_m: Vec2D, flame: float, time_s: float) -> void:
	var theta: float = planet.get_angle_from_position(nozzle_m)
	var ground_m: Vec2D = planet.get_surface_point_m(theta)
	var height_m: float = maxf(nozzle_m.distance_to(ground_m), 0.0)
	# Parpelleig amb dues freqüències; depèn del temps de simulació (s'atura en pausa).
	var flicker: float = 1.0 + 0.07 * sin(time_s * 37.0) + 0.05 * sin(time_s * 61.0 + 1.7)
	_power = clampf(flame, 0.0, 1.0) * flicker
	_near = 1.0 - smoothstep(0.0, FADE_HEIGHT_M, height_m)
	_ppm = origin.pixels_per_meter
	_ground_px = origin.world_to_screen(ground_m)
	_nozzle_px = origin.world_to_screen(nozzle_m)
	_up_angle = theta
	queue_redraw()


func _draw() -> void:
	if _power <= 0.01 or _ppm < 0.5:
		return
	# Halo al voltant de la tovera: acompanya el coet tot el vol.
	_blob(_nozzle_px, Vector2(11.0, 11.0) * _ppm, 0.0, 0.26 * _power)
	if _near <= 0.0:
		return
	# Bassa de llum al terra: s'eixampla i es debilita a mesura que puja.
	var spread: float = 1.0 + (1.0 - _near) * 1.4
	_blob(_ground_px, Vector2(46.0, 9.0) * _ppm * spread, _up_angle, 0.85 * _power * _near)
	# Resplendor alta que tenyeix la torre i el fum.
	_blob(_ground_px, Vector2(30.0, 30.0) * _ppm * spread, _up_angle, 0.34 * _power * _near)


func _blob(center: Vector2, size: Vector2, angle: float, alpha: float) -> void:
	draw_set_transform(center, angle, Vector2.ONE)
	draw_texture_rect(_tex, Rect2(-size * 0.5, size), false, Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
