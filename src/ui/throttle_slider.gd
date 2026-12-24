class_name ThrottleSlider
extends Control
## Custom multitouch-safe vertical throttle slider for Android & Desktop (v0.03).

signal throttle_user_changed(new_value: float)

var value: float = 0.0
var fuel_depleted: bool = false
var _active_touch_idx: int = -1
var _mouse_dragging: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(72.0, 210.0)


func set_throttle_visual(new_val: float) -> void:
	var clamped: float = clampf(new_val, 0.0, 1.0)
	if not is_equal_approx(value, clamped):
		value = clamped
		queue_redraw()


func set_fuel_depleted(depleted: bool) -> void:
	if fuel_depleted != depleted:
		fuel_depleted = depleted
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event as InputEventScreenTouch
		if ev.pressed and _active_touch_idx == -1:
			_active_touch_idx = ev.index
			_update_from_local_y(ev.position.y)
			accept_event()
		elif not ev.pressed and ev.index == _active_touch_idx:
			_active_touch_idx = -1
			accept_event()
	elif event is InputEventScreenDrag:
		var ev: InputEventScreenDrag = event as InputEventScreenDrag
		if ev.index == _active_touch_idx:
			_update_from_local_y(ev.position.y)
			accept_event()
	elif event is InputEventMouseButton:
		var ev: InputEventMouseButton = event as InputEventMouseButton
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_mouse_dragging = true
				_update_from_local_y(ev.position.y)
				accept_event()
			else:
				_mouse_dragging = false
				accept_event()
	elif event is InputEventMouseMotion:
		if _mouse_dragging:
			var ev: InputEventMouseMotion = event as InputEventMouseMotion
			_update_from_local_y(ev.position.y)
			accept_event()


func _update_from_local_y(local_y: float) -> void:
	var pad_y: float = 16.0
	var track_h: float = maxf(size.y - pad_y * 2.0, 1.0)
	var ratio: float = 1.0 - clampf((local_y - pad_y) / track_h, 0.0, 1.0)
	if ratio < 0.025:
		ratio = 0.0
	elif ratio > 0.975:
		ratio = 1.0
	value = 0.0 if fuel_depleted else ratio
	queue_redraw()
	throttle_user_changed.emit(value)


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	var pad_y: float = 16.0
	var track_w: float = 24.0
	var track_x: float = (w - track_w) * 0.5
	var track_h: float = maxf(h - pad_y * 2.0, 10.0)

	var track_rect: Rect2 = Rect2(track_x, pad_y, track_w, track_h)
	draw_rect(track_rect, Color(0.035, 0.075, 0.145, 0.95), true)
	var border_col: Color = Color(1.0, 0.322, 0.322, 0.72) if fuel_depleted else Color(0.329, 0.875, 0.788, 0.45)
	draw_rect(track_rect, border_col, false, 2.0)

	for i: int in range(5):
		var ty: float = pad_y + track_h * (1.0 - float(i) * 0.25)
		var is_major: bool = (i == 0 or i == 2 or i == 4)
		var tick_len: float = 10.0 if is_major else 6.0
		var t_col: Color = Color(0.851, 0.957, 1.0, 0.65) if is_major else Color(0.55, 0.75, 0.88, 0.42)
		draw_line(Vector2(track_x - tick_len - 3.0, ty), Vector2(track_x - 3.0, ty), t_col, 1.6, true)
		draw_line(Vector2(track_x + track_w + 3.0, ty), Vector2(track_x + track_w + tick_len + 3.0, ty), t_col, 1.6, true)

	if value > 0.001 and not fuel_depleted:
		var fill_h: float = track_h * value
		var fill_y: float = pad_y + track_h - fill_h
		var fill_col: Color = SimConfig.COLOR_TURQUOISE.lerp(SimConfig.COLOR_PSA_ORANGE, clampf((value - 0.35) / 0.65, 0.0, 1.0))
		draw_rect(Rect2(track_x + 3.0, fill_y + 1.0, track_w - 6.0, maxf(fill_h - 2.0, 1.0)), fill_col, true)

	var thumb_y: float = pad_y + track_h * (1.0 - value)
	var thumb_w: float = w - 10.0
	var thumb_h: float = 22.0
	var thumb_rect: Rect2 = Rect2((w - thumb_w) * 0.5, thumb_y - thumb_h * 0.5, thumb_w, thumb_h)
	var is_active: bool = (_active_touch_idx != -1 or _mouse_dragging)
	var thumb_bg: Color = Color(0.32, 0.14, 0.18, 0.95) if fuel_depleted else (SimConfig.COLOR_PSA_ORANGE if is_active else Color(0.14, 0.25, 0.40, 0.98))
	var thumb_border: Color = SimConfig.COLOR_ALERT_RED if fuel_depleted else (Color.WHITE if is_active else SimConfig.COLOR_ICE_WHITE)
	draw_rect(thumb_rect, thumb_bg, true)
	draw_rect(thumb_rect, thumb_border, false, 2.0)
	draw_line(
		Vector2(thumb_rect.position.x + 12.0, thumb_y),
		Vector2(thumb_rect.end.x - 12.0, thumb_y),
		SimConfig.COLOR_ALERT_RED if fuel_depleted else (SimConfig.COLOR_SPACE_BLUE if is_active else SimConfig.COLOR_TURQUOISE),
		2.5,
		true
	)
