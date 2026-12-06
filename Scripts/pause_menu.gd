extends Control

const DEFAULT_BG := Color(0.05, 0.05, 0.05, 0.45)
const HOVER_BG := Color(0.15, 0.0, 0.0, 0.55)
const PANEL_BG := Color(0.05, 0.05, 0.05, 0.85)
const FONT_COLOR := Color(0.85, 0.85, 0.85, 1)
const SELECTED_COLOR := Color(0.9, 0.85, 0.5)

const MENU_FONT = preload("res://Fonts/IMFellEnglish-Regular.ttf")

var _busy: bool = false
var _open: bool = false

var _sensitivity_slider: HSlider
var _smoothing_slider: HSlider
var _windowed_button: Button
var _fullscreen_button: Button


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func _unhandled_input(event: InputEvent):
	if not event.is_action_pressed("ui_cancel"):
		return
	var mary_ui_open := get_tree().get_first_node_in_group("mary_ui_open") != null
	var player := get_tree().get_first_node_in_group("player")
	var player_mary_open: bool = player != null and player.get("_mary_ui_open") == true
	if mary_ui_open or player_mary_open:
		get_viewport().set_input_as_handled()
		return
	if _busy:
		return
	if _open:
		get_viewport().set_input_as_handled()
		_resume()
		return
	if get_tree().paused:
		return
	if not _can_open():
		return
	get_viewport().set_input_as_handled()
	_open_menu()


func _can_open() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	if player:
		if player.get("_control_locked") == true or player.get("_death_active") == true:
			return false
		var world := player.get_parent()
		if world and world.get("_death_in_progress") == true:
			return false
	return true


func _build():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var backdrop := ColorRect.new()
	backdrop.name = "PauseBackdrop"
	backdrop.color = Color(0, 0, 0, 0.75)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.name = "PauseCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.name = "PauseVBox"
	vbox.add_theme_constant_override("separation", 16)
	center.add_child(vbox)

	var title := _make_title_label("PAUSED", 36)
	vbox.add_child(title)

	var resume := _make_menu_button("RESUME", _resume)
	vbox.add_child(resume)

	var settings := _make_menu_button("SETTINGS", _show_settings)
	vbox.add_child(settings)

	var main_menu := _make_menu_button("MAIN MENU", _back_to_main_menu)
	vbox.add_child(main_menu)

	var exit := _make_menu_button("EXIT", get_tree().quit)
	vbox.add_child(exit)


func _make_title_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", MENU_FONT)
	label.add_theme_color_override("font_color", SELECTED_COLOR)
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _make_menu_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(200, 0)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.add_theme_font_override("font", MENU_FONT)
	button.add_theme_color_override("font_color", FONT_COLOR)
	button.add_theme_font_size_override("font_size", 28)

	var style := StyleBoxFlat.new()
	style.bg_color = DEFAULT_BG
	style.set_corner_radius_all(4)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", style)
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	button.mouse_entered.connect(_on_button_mouse_entered.bind(button))
	button.mouse_exited.connect(_on_button_mouse_exited.bind(button))
	button.pressed.connect(callback)
	return button


func _on_button_mouse_entered(button: Button):
	button.get_theme_stylebox("normal").bg_color = HOVER_BG


func _on_button_mouse_exited(button: Button):
	button.get_theme_stylebox("normal").bg_color = DEFAULT_BG


func _open_menu():
	_open = true
	visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var player := get_tree().get_first_node_in_group("player")
	if player and player.has_method("clear_message"):
		player.call("clear_message")
	get_tree().paused = true


func _resume():
	_open = false
	visible = false
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _show_settings():
	_busy = true
	var layer := CanvasLayer.new()
	layer.name = "PauseSettingsLayer"
	layer.layer = 30
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	var overlay := Control.new()
	overlay.name = "SettingsOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(overlay)

	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0, 0, 0, 0.35)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(backdrop)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "SettingsPanel"
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.set_corner_radius_all(4)
	style.content_margin_left = 32.0
	style.content_margin_top = 24.0
	style.content_margin_right = 32.0
	style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.name = "Content"
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	vbox.add_child(_make_title_label("SETTINGS", 28))

	vbox.add_child(_make_title_label("DISPLAY MODE", 20))
	vbox.add_child(_make_display_mode_row())
	GameState.display_mode_changed.connect(_on_display_mode_changed)

	var slider_label := _make_title_label("MOUSE SENSITIVITY", 20)
	vbox.add_child(slider_label)

	_sensitivity_slider = HSlider.new()
	_sensitivity_slider.name = "SensitivitySlider"
	_sensitivity_slider.min_value = 0.1
	_sensitivity_slider.max_value = 3.0
	_sensitivity_slider.step = 0.05
	_sensitivity_slider.value = GameState.mouse_sensitivity
	_sensitivity_slider.custom_minimum_size = Vector2(300, 0)
	_sensitivity_slider.value_changed.connect(_on_sensitivity_changed)
	vbox.add_child(_sensitivity_slider)

	var smoothing_label := _make_title_label("CAMERA SMOOTHING", 20)
	vbox.add_child(smoothing_label)

	_smoothing_slider = HSlider.new()
	_smoothing_slider.name = "CameraSmoothingSlider"
	_smoothing_slider.min_value = 0.0
	_smoothing_slider.max_value = 1.0
	_smoothing_slider.step = 0.05
	_smoothing_slider.value = GameState.camera_smoothing
	_smoothing_slider.custom_minimum_size = Vector2(300, 0)
	_smoothing_slider.value_changed.connect(_on_camera_smoothing_changed)
	vbox.add_child(_smoothing_slider)

	var music_label := _make_title_label("MUSIC VOLUME", 20)
	vbox.add_child(music_label)

	var music_slider := HSlider.new()
	music_slider.min_value = -40.0
	music_slider.max_value = 0.0
	music_slider.step = 1.0
	music_slider.value = GameState.music_volume
	music_slider.custom_minimum_size = Vector2(300, 0)
	music_slider.value_changed.connect(_on_music_volume_changed)
	vbox.add_child(music_slider)

	vbox.add_child(_make_menu_button("BACK", func():
		if GameState.display_mode_changed.is_connected(_on_display_mode_changed):
			GameState.display_mode_changed.disconnect(_on_display_mode_changed)
		_busy = false
		if is_instance_valid(layer):
			layer.queue_free()
	))


func _on_sensitivity_changed(value: float):
	GameState.set_mouse_sensitivity(value)


func _on_camera_smoothing_changed(value: float):
	GameState.set_camera_smoothing(value)


func _on_music_volume_changed(value: float) -> void:
	GameState.set_music_volume(value)
	for node in get_tree().get_nodes_in_group("bg_music"):
		if node is AudioStreamPlayer:
			node.volume_db = value


# Two focusable buttons matching the settings sliders' look. The selected mode
# is highlighted and F11 keeps this row in sync through GameState.
func _make_display_mode_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "DisplayModeRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	_windowed_button = _make_display_button("WINDOWED", GameState.DisplayMode.WINDOWED)
	_fullscreen_button = _make_display_button("FULLSCREEN", GameState.DisplayMode.FULLSCREEN)
	row.add_child(_windowed_button)
	row.add_child(_fullscreen_button)
	_refresh_display_buttons()
	return row


func _make_display_button(text: String, mode: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150, 0)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_override("font", MENU_FONT)
	button.add_theme_font_size_override("font_size", 20)

	var normal := StyleBoxFlat.new()
	normal.bg_color = DEFAULT_BG
	normal.set_corner_radius_all(4)
	var hover := StyleBoxFlat.new()
	hover.bg_color = HOVER_BG
	hover.set_corner_radius_all(4)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", hover)
	button.pressed.connect(func(): GameState.set_display_mode(mode))
	return button


func _refresh_display_buttons() -> void:
	if not is_instance_valid(_windowed_button) or not is_instance_valid(_fullscreen_button):
		return
	_windowed_button.add_theme_color_override("font_color",
		SELECTED_COLOR if GameState.display_mode == GameState.DisplayMode.WINDOWED else FONT_COLOR)
	_fullscreen_button.add_theme_color_override("font_color",
		SELECTED_COLOR if GameState.display_mode == GameState.DisplayMode.FULLSCREEN else FONT_COLOR)


func _on_display_mode_changed(_mode: int) -> void:
	_refresh_display_buttons()


func _back_to_main_menu():
	_open = false
	visible = false
	Fade.to_black(self, func():
		get_tree().paused = false
		get_tree().change_scene_to_file(GameState.MAIN_MENU_SCENE)
	)
