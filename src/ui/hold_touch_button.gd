class_name HoldTouchButton
extends Control
## Multitouch-safe hold button for Android Left/Right attitude thrusters + Desktop mouse.

signal hold_state_changed(is_held: bool)

@export var button_text: String = "↺"
@export var subtitle_text: String = "ESQ"

var is_held: bool = false
var _active_touch_idx: int = -1
var _mouse_held: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(78.0, 74.0)


func force_release() -> void:
	_active_touch_idx = -1
	_mouse_held = false
	_refresh_held()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event as InputEventScreenTouch
		if ev.pressed and _active_touch_idx == -1:
			_active_touch_idx = ev.index
			_refresh_held()
			accept_event()
		elif not ev.pressed and ev.index == _active_touch_idx:
			_active_touch_idx = -1
			_refresh_held()
			accept_event()
	elif event is InputEventScreenDrag:
		var ev: InputEventScreenDrag = event as InputEventScreenDrag
		if ev.index == _active_touch_idx:
			accept_event()
	elif event is InputEventMouseButton:
		var ev: InputEventMouseButton = event as InputEventMouseButton
		if ev.button_index == MOUSE_BUTTON_LEFT:
			_mouse_held = ev.pressed
			_refresh_held()
			accept_event()


func _refresh_held() -> void:
	var now_held: bool = (_active_touch_idx != -1) or _mouse_held
	if now_held != is_held:
		is_held = now_held
		hold_state_changed.emit(is_held)
		queue_redraw()


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	var bg: Color = Color(1.0, 0.569, 0.239, 0.90) if is_held else Color(0.086, 0.169, 0.302, 0.90)
	var border: Color = SimConfig.COLOR_ICE_WHITE if is_held else Color(0.329, 0.875, 0.788, 0.65)
	draw_rect(r, bg, true)
	draw_rect(r, border, false, 2.2)

	var font: Font = ThemeDB.fallback_font
	var text_col: Color = SimConfig.COLOR_SPACE_BLUE if is_held else SimConfig.COLOR_ICE_WHITE
	var main_sz: int = 28
	var sub_sz: int = 12
	var main_w: float = font.get_string_size(button_text, HORIZONTAL_ALIGNMENT_CENTER, -1, main_sz).x
	draw_string(font, Vector2((size.x - main_w) * 0.5, size.y * 0.54), button_text, HORIZONTAL_ALIGNMENT_LEFT, -1, main_sz, text_col)
	if not subtitle_text.is_empty():
		var sub_w: float = font.get_string_size(subtitle_text, HORIZONTAL_ALIGNMENT_CENTER, -1, sub_sz).x
		var sub_col: Color = SimConfig.COLOR_SPACE_BLUE if is_held else SimConfig.COLOR_TURQUOISE
		draw_string(font, Vector2((size.x - sub_w) * 0.5, size.y - 11.0), subtitle_text, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_sz, sub_col)
