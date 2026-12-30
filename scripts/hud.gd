class_name Hud
extends CanvasLayer
## In-game readouts, crosshair, menu, pause and result screens.

signal level_chosen(index: int)
signal resume_pressed
signal menu_pressed

const INK := Color(0.93, 0.94, 1.0)

var player: Player
var info := Label.new()
var hint := Label.new()

var _panel := PanelContainer.new()
var _box := VBoxContainer.new()
var _overlay := Control.new()
var _wipe := ColorRect.new()
var _wipe_label := Label.new()
var _hint_fade: Tween


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	for label: Label in [info, hint]:
		label.add_theme_font_size_override("font_size", 22)
		label.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.08))
		label.add_theme_constant_override("outline_size", 8)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
	info.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 20)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 24)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.07, 0.14, 0.92)
	style.border_color = Player.COLOR
	style.set_border_width_all(4)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(34)
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)
	_box.add_theme_constant_override("separation", 12)
	_panel.add_child(_box)
	_wipe.color = Color(0.04, 0.04, 0.08)
	_wipe.size = Vector2(1280, 720)
	_wipe.position.x = -1400
	_wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wipe)
	_wipe_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wipe_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wipe_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_wipe_label.add_theme_font_size_override("font_size", 64)
	_wipe_label.add_theme_color_override("font_color", Player.COLOR)
	_wipe.add_child(_wipe_label)


func _process(_delta: float) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _panel.visible else Input.MOUSE_MODE_HIDDEN
	_overlay.queue_redraw()


func _draw_overlay() -> void:
	if not is_instance_valid(player) or _panel.visible:
		return
	for i in Player.MAX_HP:
		var full := i < player.hp
		var size := 30.0
		if player.hp == 1 and full:
			size += sin(Time.get_ticks_msec() * 0.012) * 4.0
		var rect := Rect2(Vector2(38 + i * 42, 38) - Vector2.ONE * size / 2, Vector2.ONE * size)
		_overlay.draw_rect(rect, Player.COLOR if full else Color(0.2, 0.2, 0.3, 0.7))
		_overlay.draw_rect(rect, Player.COLOR.lightened(0.4) if full else Color(0.4, 0.4, 0.5), false, 3.0)
	for i in Player.MAX_SHELLS:
		var loaded := i < player.shells
		_overlay.draw_rect(Rect2(26 + i * 26, 68, 18, 24), Color(0.95, 0.25, 0.22) if loaded else Color(0.2, 0.2, 0.3, 0.7))
		_overlay.draw_rect(Rect2(26 + i * 26, 92, 18, 9), Color(1.0, 0.8, 0.35) if loaded else Color(0.3, 0.3, 0.4, 0.7))
		if i == player.shells and player.air_reload > 0.0:
			var filled := 33.0 * player.air_reload
			_overlay.draw_rect(Rect2(26 + i * 26, 101 - filled, 18, filled), Color(0.95, 0.25, 0.22, 0.5))
	var mouse := _overlay.get_local_mouse_position()
	var tint := INK if player.shells > 0 else Color(1.0, 0.35, 0.35)
	_overlay.draw_arc(mouse, 15.0, 0, TAU, 32, tint, 3.0, true)
	if player.air_reload > 0.0:
		_overlay.draw_arc(mouse, 21.0, -PI / 2, -PI / 2 + TAU * player.air_reload, 32, Player.COLOR, 3.0, true)
	for i in player.shells:
		_overlay.draw_circle(mouse + Vector2(i * 10 - 5 * (player.shells - 1), 0), 3.5, tint)


func hide_panel() -> void:
	_panel.hide()


func show_menu() -> void:
	_open("BOOMCUBE", "A cube, a shotgun and no legs")
	for i in Levels.ALL.size():
		_button("%d. %s" % [i + 1, Levels.ALL[i].name], level_chosen.emit.bind(i))
	_options()
	_button("Quit", get_tree().quit)


func show_pause() -> void:
	_open("PAUSED", "R restarts the level")
	_button("Continue", resume_pressed.emit)
	_options()
	_button("Menu", menu_pressed.emit)


func show_win(summary: String) -> void:
	_open("YOU MADE IT!", summary)
	_button("Menu", menu_pressed.emit)


func show_hint(message: String) -> void:
	hint.text = message
	hint.modulate.a = 1.0
	if _hint_fade:
		_hint_fade.kill()
	_hint_fade = create_tween()
	_hint_fade.tween_interval(7.0)
	_hint_fade.tween_property(hint, "modulate:a", 0.0, 0.6)


## Covers the screen, runs `swap` while nothing is visible, then uncovers it.
func wipe(title: String, swap: Callable) -> void:
	_wipe_label.text = title
	_wipe.position.x = -1400
	var tween := create_tween().set_ignore_time_scale().set_trans(Tween.TRANS_QUINT)
	tween.tween_property(_wipe, "position:x", 0.0, 0.3).set_ease(Tween.EASE_OUT)
	tween.tween_callback(swap)
	tween.tween_interval(0.45)
	tween.tween_property(_wipe, "position:x", 1400.0, 0.3).set_ease(Tween.EASE_IN)


func _open(title: String, subtitle: String) -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	for line: Array in [[title, 64, Player.COLOR], [subtitle, 22, INK]]:
		var label := Label.new()
		label.text = line[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", line[1])
		label.add_theme_color_override("font_color", line[2])
		_box.add_child(label)
	_panel.show()
	_panel.reset_size()


func _button(caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(420, 44)
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(func() -> void:
		Fx.sound("pop")
		action.call())
	_box.add_child(button)
	return button


func _options() -> void:
	for option: Array in [["Sound", "sound_on"], ["Screen shake", "shake_on"]]:
		var button: Button
		button = _button("", func() -> void: Fx.set(option[1], not Fx.get(option[1])))
		var refresh := func() -> void: button.text = "%s: %s" % [option[0], "on" if Fx.get(option[1]) else "off"]
		button.pressed.connect(refresh)
		refresh.call()
