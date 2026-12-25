class_name TouchCameraController
extends Node
## Unified mobile touch (pinch zoom + pan) and desktop mouse/keyboard controller.
## Strictly tracks only touch indices that began in _unhandled_input so simultaneous
## multitouch interactions on HUD controls (throttle + rotate) never pan the camera.

signal reset_requested()
signal pause_toggle_requested()
signal engine_cutoff_requested()
signal full_throttle_requested()
signal sas_toggle_requested()
signal launch_action_requested()

var camera: OrbitalCamera = null
var _touches: Dictionary = {}
var _mouse_dragging: bool = false


func setup(p_camera: OrbitalCamera) -> void:
	camera = p_camera


func _unhandled_input(event: InputEvent) -> void:
	if camera == null:
		return

	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
	elif event is InputEventMagnifyGesture:
		var mag: InputEventMagnifyGesture = event as InputEventMagnifyGesture
		if mag.factor > 0.0:
			camera.zoom_by_factor(mag.factor, mag.position, true)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventKey:
		_handle_key(event as InputEventKey)


func _handle_screen_touch(ev: InputEventScreenTouch) -> void:
	if ev.pressed:
		_touches[ev.index] = ev.position
	else:
		_touches.erase(ev.index)


func _handle_screen_drag(ev: InputEventScreenDrag) -> void:
	if not _touches.has(ev.index):
		return

	if _touches.size() == 1:
		var prev_pos: Vector2 = _touches[ev.index]
		var delta_px: Vector2 = ev.position - prev_pos
		_touches[ev.index] = ev.position
		camera.pan_by_screen_delta(delta_px)
	elif _touches.size() >= 2:
		var keys: Array = _touches.keys()
		var idx_a: int = int(keys[0])
		var idx_b: int = int(keys[1])

		var prev_a: Vector2 = _touches[idx_a]
		var prev_b: Vector2 = _touches[idx_b]
		var prev_mid: Vector2 = (prev_a + prev_b) * 0.5
		var prev_dist: float = prev_a.distance_to(prev_b)

		_touches[ev.index] = ev.position

		var new_a: Vector2 = _touches[idx_a]
		var new_b: Vector2 = _touches[idx_b]
		var new_mid: Vector2 = (new_a + new_b) * 0.5
		var new_dist: float = new_a.distance_to(new_b)

		var mid_delta: Vector2 = new_mid - prev_mid
		if mid_delta.length_squared() > 0.0:
			camera.pan_by_screen_delta(mid_delta)

		if prev_dist > 12.0 and new_dist > 12.0:
			var pinch_factor: float = clampf(new_dist / prev_dist, 0.5, 2.0)
			camera.zoom_by_factor(pinch_factor, new_mid, true)


func _handle_mouse_button(ev: InputEventMouseButton) -> void:
	match ev.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if ev.pressed:
				camera.zoom_by_factor(SimConfig.WHEEL_ZOOM_STEP_FACTOR, ev.position, false)
		MOUSE_BUTTON_WHEEL_DOWN:
			if ev.pressed:
				camera.zoom_by_factor(1.0 / SimConfig.WHEEL_ZOOM_STEP_FACTOR, ev.position, false)
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
			_mouse_dragging = ev.pressed


func _handle_mouse_motion(ev: InputEventMouseMotion) -> void:
	if _mouse_dragging:
		camera.pan_by_screen_delta(ev.relative)


func _handle_key(ev: InputEventKey) -> void:
	if not ev.pressed or ev.echo:
		return
	match ev.keycode:
		KEY_C, KEY_HOME:
			camera.recenter_on_target()
		KEY_M:
			camera.focus_full_planet()
		KEY_L:
			camera.focus_launchpad()
		KEY_R:
			reset_requested.emit()
		KEY_SPACE, KEY_P:
			pause_toggle_requested.emit()
		KEY_X:
			engine_cutoff_requested.emit()
		KEY_Z:
			full_throttle_requested.emit()
		KEY_T:
			sas_toggle_requested.emit()
		KEY_ENTER, KEY_KP_ENTER:
			launch_action_requested.emit()
