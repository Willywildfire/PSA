class_name OrbitalCamera
extends Node
## Smooth logarithmic-zoom floating-origin camera supporting continuous observation
## from launchpad meter-scale close-ups to full-planet orbital overview,
## plus optional screen-space ignition/explosion shake.

signal zoom_changed(pixels_per_meter: float)
signal follow_state_changed(is_following: bool)

var origin: FloatingOrigin = FloatingOrigin.new()
var planet: CelestialBodyData = null
var follow_target: SimBody = null

var auto_follow: bool = true
var manual_offset_m: Vec2D = Vec2D.zero()
var free_pos_m: Vec2D = Vec2D.zero()
var shake_enabled: bool = true

var _log_ppm: float = log(SimConfig.DEFAULT_PIXELS_PER_METER)
var _target_log_ppm: float = log(SimConfig.DEFAULT_PIXELS_PER_METER)
var _min_log_ppm: float = log(SimConfig.MIN_PIXELS_PER_METER)
var _max_log_ppm: float = log(SimConfig.MAX_PIXELS_PER_METER)

var _recentering: bool = false
var _gliding_free: bool = false
var _target_free_pos_m: Vec2D = Vec2D.zero()
var _anchor_active: bool = false
var _anchor_world_m: Vec2D = Vec2D.zero()
var _anchor_screen_px: Vector2 = Vector2.ZERO

var _continuous_shake_px: float = 0.0
var _burst_shake_px: float = 0.0
var _burst_shake_timer: float = 0.0
var _burst_shake_duration: float = 0.01
var _shake_phase: float = 0.0
var _current_shake_offset_px: Vector2 = Vector2.ZERO


func setup(p_planet: CelestialBodyData, p_target: SimBody) -> void:
	planet = p_planet
	follow_target = p_target
	auto_follow = true
	manual_offset_m = Vec2D.zero()
	if follow_target != null:
		free_pos_m = follow_target.position_m.duplicate_vec()
	elif planet != null:
		free_pos_m = planet.get_launchpad_position_m()
	_target_free_pos_m = free_pos_m.duplicate_vec()
	set_zoom_immediate(SimConfig.ROCKET_LAUNCH_VIEW_PPM)
	_sync_origin(get_viewport().get_visible_rect().size)


func set_follow_target(p_target: SimBody, recenter: bool = true) -> void:
	follow_target = p_target
	if recenter:
		recenter_on_target()


func set_shake_enabled(enabled: bool) -> void:
	shake_enabled = enabled
	if not enabled:
		_current_shake_offset_px = Vector2.ZERO


func set_continuous_shake(intensity_px: float) -> void:
	_continuous_shake_px = maxf(intensity_px, 0.0)


func trigger_shake_burst(intensity_px: float, duration_s: float) -> void:
	if intensity_px >= _burst_shake_px or _burst_shake_timer <= 0.0:
		_burst_shake_px = maxf(intensity_px, 0.0)
		_burst_shake_duration = maxf(duration_s, 0.05)
		_burst_shake_timer = _burst_shake_duration


func clear_shake() -> void:
	_continuous_shake_px = 0.0
	_burst_shake_px = 0.0
	_burst_shake_timer = 0.0
	_current_shake_offset_px = Vector2.ZERO


func get_pixels_per_meter() -> float:
	return exp(_log_ppm)


func get_visible_height_m() -> float:
	return float(origin.viewport_size.y) / maxf(origin.pixels_per_meter, 1e-6)


func set_zoom_immediate(ppm: float) -> void:
	var clamped: float = clampf(ppm, SimConfig.MIN_PIXELS_PER_METER, SimConfig.MAX_PIXELS_PER_METER)
	_log_ppm = log(clamped)
	_target_log_ppm = _log_ppm
	_anchor_active = false
	zoom_changed.emit(clamped)


func set_target_zoom(ppm: float) -> void:
	var clamped: float = clampf(ppm, SimConfig.MIN_PIXELS_PER_METER, SimConfig.MAX_PIXELS_PER_METER)
	_target_log_ppm = log(clamped)
	_anchor_active = false


func zoom_by_factor(factor: float, focus_screen_pos: Vector2, immediate: bool = false) -> void:
	if factor <= 0.0:
		return

	_gliding_free = false
	var should_anchor: bool = (not auto_follow) or manual_offset_m.length() > 0.05
	if should_anchor:
		_anchor_world_m = origin.screen_to_world(focus_screen_pos)
		_anchor_screen_px = focus_screen_pos
		_anchor_active = true
	else:
		_anchor_active = false

	_target_log_ppm = clampf(_target_log_ppm + log(factor), _min_log_ppm, _max_log_ppm)
	if immediate:
		_log_ppm = _target_log_ppm
		if _anchor_active:
			_apply_zoom_anchor()
		zoom_changed.emit(exp(_log_ppm))


func pan_by_screen_delta(delta_px: Vector2) -> void:
	if delta_px.length_squared() <= 0.0:
		return

	_recentering = false
	_gliding_free = false
	_anchor_active = false

	var mpp: float = 1.0 / maxf(exp(_log_ppm), 1e-6)
	var delta_world: Vec2D = Vec2D.new(-float(delta_px.x) * mpp, -float(delta_px.y) * mpp)

	if auto_follow and follow_target != null:
		manual_offset_m = manual_offset_m.add(delta_world)
	else:
		free_pos_m = free_pos_m.add(delta_world)
		_target_free_pos_m.copy_from(free_pos_m)

	follow_state_changed.emit(is_centered_on_target())


func recenter_on_target(desired_ppm: float = -1.0) -> void:
	if follow_target != null and not auto_follow:
		manual_offset_m = free_pos_m.sub(follow_target.position_m)
	auto_follow = true
	_recentering = true
	_gliding_free = false
	_anchor_active = false
	if desired_ppm > 0.0:
		set_target_zoom(desired_ppm)
	follow_state_changed.emit(true)


func focus_rocket_launch(immediate: bool = false) -> void:
	if follow_target == null:
		return
	auto_follow = true
	_gliding_free = false
	_anchor_active = false
	var launch_offset: Vec2D = Vec2D.new(0.0, -2.5)
	if immediate:
		manual_offset_m = launch_offset
		_recentering = false
		free_pos_m = follow_target.position_m.add(manual_offset_m)
		set_zoom_immediate(SimConfig.ROCKET_LAUNCH_VIEW_PPM)
	else:
		manual_offset_m = launch_offset
		_recentering = false
		set_target_zoom(SimConfig.ROCKET_LAUNCH_VIEW_PPM)
	follow_state_changed.emit(true)


func focus_full_planet() -> void:
	if planet == null:
		return
	if auto_follow and follow_target != null:
		free_pos_m = follow_target.position_m.add(manual_offset_m)
	auto_follow = false
	_recentering = false
	_anchor_active = false
	_gliding_free = true
	_target_free_pos_m = planet.position_m.duplicate_vec()
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var min_dim: float = minf(vp.x, vp.y)
	var target_ppm: float = (min_dim * 0.72) / (2.0 * (planet.radius_m + planet.atmosphere_height_m))
	set_target_zoom(maxf(target_ppm, SimConfig.MIN_PIXELS_PER_METER))
	follow_state_changed.emit(false)


func focus_launchpad() -> void:
	if planet == null:
		return
	if auto_follow and follow_target != null:
		free_pos_m = follow_target.position_m.add(manual_offset_m)
	auto_follow = false
	_recentering = false
	_anchor_active = false
	_gliding_free = true
	var pad_pos: Vec2D = planet.get_launchpad_position_m()
	_target_free_pos_m = Vec2D.new(pad_pos.x, pad_pos.y - 8.5)
	set_target_zoom(SimConfig.LAUNCHPAD_VIEW_PPM)
	follow_state_changed.emit(false)


func is_centered_on_target() -> bool:
	return auto_follow and manual_offset_m.length() < 3.5


func update_camera(delta: float) -> void:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1920.0, 1080.0)

	var zoom_alpha: float = 1.0 - exp(-SimConfig.ZOOM_SMOOTH_SPEED * delta)
	var prev_log: float = _log_ppm
	_log_ppm = lerpf(_log_ppm, _target_log_ppm, zoom_alpha)
	if absf(_log_ppm - _target_log_ppm) < 0.0002:
		_log_ppm = _target_log_ppm
		_anchor_active = false

	if _recentering and auto_follow:
		var recenter_alpha: float = 1.0 - exp(-SimConfig.FOLLOW_OFFSET_DECAY_SPEED * delta)
		manual_offset_m = manual_offset_m.mul(1.0 - recenter_alpha)
		if manual_offset_m.length() < 0.02:
			manual_offset_m = Vec2D.zero()
			_recentering = false

	if auto_follow and follow_target != null:
		free_pos_m = follow_target.position_m.add(manual_offset_m)
	elif _gliding_free:
		var glide_alpha: float = 1.0 - exp(-SimConfig.FREE_GLIDE_SPEED * delta)
		free_pos_m = free_pos_m.lerp_to(_target_free_pos_m, glide_alpha)
		if free_pos_m.distance_to(_target_free_pos_m) < 0.05:
			free_pos_m.copy_from(_target_free_pos_m)
			_gliding_free = false

	if _anchor_active and absf(_log_ppm - prev_log) > 1e-7:
		_apply_zoom_anchor()

	_update_shake(delta)
	_sync_origin(vp_size)
	if absf(_log_ppm - prev_log) > 1e-6:
		zoom_changed.emit(origin.pixels_per_meter)


func _update_shake(delta: float) -> void:
	if _burst_shake_timer > 0.0:
		_burst_shake_timer = maxf(_burst_shake_timer - delta, 0.0)
		if _burst_shake_timer <= 0.0:
			_burst_shake_px = 0.0

	if not shake_enabled:
		_current_shake_offset_px = Vector2.ZERO
		return

	var burst_decay: float = (_burst_shake_timer / _burst_shake_duration) if _burst_shake_timer > 0.0 else 0.0
	var total_amp: float = _continuous_shake_px + _burst_shake_px * burst_decay * burst_decay
	if total_amp <= 0.05:
		_current_shake_offset_px = Vector2.ZERO
		return

	_shake_phase += delta * 47.0
	var sx: float = (sin(_shake_phase * 1.13) * 0.6 + cos(_shake_phase * 2.41) * 0.4) * total_amp
	var sy: float = (cos(_shake_phase * 1.37) * 0.6 + sin(_shake_phase * 2.79) * 0.4) * total_amp
	_current_shake_offset_px = Vector2(sx, sy)


func _apply_zoom_anchor() -> void:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var mpp: float = 1.0 / maxf(exp(_log_ppm), 1e-6)
	var offset_px: Vector2 = _anchor_screen_px - vp_size * 0.5
	var new_cam_pos: Vec2D = Vec2D.new(
		_anchor_world_m.x - float(offset_px.x) * mpp,
		_anchor_world_m.y - float(offset_px.y) * mpp
	)
	if auto_follow and follow_target != null:
		manual_offset_m = new_cam_pos.sub(follow_target.position_m)
		free_pos_m = new_cam_pos
	else:
		free_pos_m = new_cam_pos
		_target_free_pos_m.copy_from(new_cam_pos)


func _sync_origin(vp_size: Vector2) -> void:
	var target_pos: Vec2D = free_pos_m
	if auto_follow and follow_target != null:
		target_pos = follow_target.position_m.add(manual_offset_m)
	origin.update_state(target_pos, exp(_log_ppm), vp_size, _current_shake_offset_px)
