class_name TimeWarpBar
extends PanelContainer
## Provisional time controls (touch and mouse) and applied-multiplier indicator.

var _warp: TimeWarp
var _label: Label
var _pause: Button


func setup(warp: TimeWarp) -> void:
	_warp = warp
	mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	_button(row, "−", warp.slower)
	_label = Label.new()
	_label.custom_minimum_size = Vector2(250, 0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_label)
	_button(row, "+", warp.faster)
	_pause = _button(row, "II", warp.toggle_pause)
	_button(row, "x1", warp.set_real_time)


func _button(row: HBoxContainer, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(68, 60)
	button.pressed.connect(action)
	row.add_child(button)
	return button


func _process(_delta: float) -> void:
	if _warp == null:
		return
	var text: String = "PAUSA" if _warp.is_paused() else "TEMPS " + _format(_warp.effective_multiplier)
	if not _warp.is_paused() and not is_equal_approx(_warp.effective_multiplier, _warp.get_level()):
		text += " (de %s)" % _format(_warp.get_level())
	if _warp.limit_reason != "":
		text += " · LÍMIT " + _warp.limit_reason
	_label.text = text
	_pause.text = "▶" if _warp.is_paused() else "II"


static func _format(value: float) -> String:
	if value >= 10.0 or is_equal_approx(value, roundf(value)):
		return "x%d" % int(roundf(value))
	return "x" + String.num(value, 2)
