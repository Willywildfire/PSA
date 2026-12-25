class_name RocketPartVisual
extends Node2D
## Reusable modular visual component for a rocket part (Capsule, Tank, Fins, Engine).
## Positioned in local rocket meters and rendered at exact floating-origin pixel scale.
## v0.03: Supports optional aerodynamic heating glow tinting.

@export var part_id: StringName = &"part"
@export var part_texture: Texture2D = null
@export var local_offset_m: Vector2 = Vector2.ZERO
@export var size_m: Vector2 = Vector2(2.5, 3.0)

var _pixels_per_meter: float = SimConfig.ROCKET_LAUNCH_VIEW_PPM
var _tint: Color = Color.WHITE
var _heat_ratio: float = 0.0
var _should_draw: bool = true


func configure(p_id: StringName, p_tex: Texture2D, p_offset_m: Vector2, p_size_m: Vector2) -> void:
	part_id = p_id
	part_texture = p_tex
	local_offset_m = p_offset_m
	size_m = p_size_m
	queue_redraw()


func update_scale(ppm: float, is_visible_detail: bool, tint: Color = Color.WHITE, heat_ratio: float = 0.0) -> void:
	_pixels_per_meter = ppm
	_should_draw = is_visible_detail
	_tint = tint
	_heat_ratio = clampf(heat_ratio, 0.0, 1.5)
	queue_redraw()


func _draw() -> void:
	if not _should_draw or part_texture == null:
		return
	var w_px: float = size_m.x * _pixels_per_meter
	var h_px: float = size_m.y * _pixels_per_meter
	if w_px < 1.0 and h_px < 1.0:
		return
	var center_px: Vector2 = local_offset_m * _pixels_per_meter
	var rect: Rect2 = Rect2(center_px - Vector2(w_px * 0.5, h_px * 0.5), Vector2(w_px, h_px))
	var final_tint: Color = _tint
	if _heat_ratio > 0.05:
		var glow_t: float = clampf((_heat_ratio - 0.05) * 0.55, 0.0, 0.45)
		final_tint = _tint.lerp(Color(1.0, 0.68, 0.42, _tint.a), glow_t)
	draw_texture_rect(part_texture, rect, false, final_tint)
