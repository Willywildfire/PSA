class_name FloatingOrigin
extends RefCounted
## Camera-relative floating-origin bridge between 64-bit SI physics coordinates
## (meters) and Godot 2D screen-space pixels, preventing float32 jitter.
## Screen-space camera shake is applied purely in pixels so world coordinates remain exact.

var camera_pos_m: Vec2D = Vec2D.zero()
var pixels_per_meter: float = SimConfig.DEFAULT_PIXELS_PER_METER
var viewport_size: Vector2 = Vector2(1920.0, 1080.0)
var screen_shake_offset_px: Vector2 = Vector2.ZERO


func update_state(
	p_camera_pos_m: Vec2D,
	p_pixels_per_meter: float,
	p_viewport_size: Vector2,
	p_shake_offset_px: Vector2 = Vector2.ZERO
) -> void:
	camera_pos_m.copy_from(p_camera_pos_m)
	pixels_per_meter = maxf(p_pixels_per_meter, 1e-6)
	viewport_size = Vector2(maxf(p_viewport_size.x, 1.0), maxf(p_viewport_size.y, 1.0))
	screen_shake_offset_px = p_shake_offset_px


func get_meters_per_pixel() -> float:
	return 1.0 / pixels_per_meter


func get_screen_center() -> Vector2:
	return viewport_size * 0.5 + screen_shake_offset_px


func world_to_screen(world_pos_m: Vec2D) -> Vector2:
	var dx_m: float = world_pos_m.x - camera_pos_m.x
	var dy_m: float = world_pos_m.y - camera_pos_m.y
	return Vector2(
		viewport_size.x * 0.5 + dx_m * pixels_per_meter + screen_shake_offset_px.x,
		viewport_size.y * 0.5 + dy_m * pixels_per_meter + screen_shake_offset_px.y
	)


func screen_to_world(screen_pos: Vector2) -> Vec2D:
	var mpp: float = 1.0 / pixels_per_meter
	var dx_px: float = float(screen_pos.x) - float(viewport_size.x) * 0.5 - float(screen_shake_offset_px.x)
	var dy_px: float = float(screen_pos.y) - float(viewport_size.y) * 0.5 - float(screen_shake_offset_px.y)
	return Vec2D.new(
		camera_pos_m.x + dx_px * mpp,
		camera_pos_m.y + dy_px * mpp
	)


func meters_to_pixels(meters: float) -> float:
	return meters * pixels_per_meter


func pixels_to_meters(pixels: float) -> float:
	return pixels / pixels_per_meter


func is_screen_point_near_viewport(pt: Vector2, margin_px: float = 200.0) -> bool:
	return (
		pt.x >= -margin_px
		and pt.x <= viewport_size.x + margin_px
		and pt.y >= -margin_px
		and pt.y <= viewport_size.y + margin_px
	)
