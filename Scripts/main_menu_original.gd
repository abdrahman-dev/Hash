extends Node3D

const DEFAULT_BG := Color(0.05, 0.05, 0.05, 0.45)
const HOVER_BG := Color(0.15, 0.0, 0.0, 0.55)
const PANEL_BG := Color(0.05, 0.05, 0.05, 0.85)
const FONT_COLOR := Color(0.85, 0.85, 0.85, 1)

const MENU_FONT = preload("res://Fonts/IMFellEnglish-Regular.ttf")
const SceneCoverScript := preload("res://Scripts/scene_cover.gd")

const CREDITS_LINES := [
	"REMNANT",
	"",
	"Developed by",
	"DimlitGames",
	"",
	"Made with Godot 4.7",
	"",
	"https://dimlitgames.vercel.app/",
	"",
	"Press Esc to return",
]

const LEVEL_COVER_SCRIPT := preload("res://Scripts/level_cover.gd")

@onready var monster_intro = $MonsterIntro

@onready var _buttons: Array[Button] = [
	$CanvasLayer/VBoxContainer/BtnNewGame,
	$CanvasLayer/VBoxContainer/BtnSettings,
	$CanvasLayer/VBoxContainer/BtnCredits,
	$CanvasLayer/VBoxContainer/BtnExit,
]

var _settings_overlay: Control
var _credits_overlay: Control
var _sensitivity_slider: HSlider
var _smoothing_slider: HSlider
var _windowed_button: Button
var _fullscreen_button: Button
var _music: AudioStreamPlayer

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _scene_load_path := ""


func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = false
	_music = AudioStreamPlayer.new()
	var stream: AudioStreamOggVorbis = preload("res://Sounds/Theme/remnant_dread_loop.ogg")
	stream.loop = true
	_music.stream = stream
	_music.volume_db = GameState.music_volume
	_music.bus = "Master"
	_music.add_to_group("bg_music")
	add_child(_music)
	_start_menu_music()
	await get_tree().process_frame
	$CanvasLayer.add_child(_build_settings_overlay())
	$CanvasLayer.add_child(_build_credits_overlay())
	_add_copyright_label()
	GameState.display_mode_changed.connect(_on_display_mode_changed)
	for button in _buttons:
		button.mouse_entered.connect(_on_button_mouse_entered.bind(button))
		button.mouse_exited.connect(_on_button_mouse_exited.bind(button))
		button.pressed.connect(_on_menu_button_pressed.bind(button))


func _unhandled_input(event: InputEvent):
	if event.is_action_pressed("ui_cancel"):
		if _settings_overlay and _settings_overlay.visible:
			_hide_settings()
		elif _credits_overlay and _credits_overlay.visible:
			_hide_credits()


func _on_menu_button_pressed(button: Button):
	if button == $CanvasLayer/VBoxContainer/BtnNewGame:
		_start_new_game()
	elif button == $CanvasLayer/VBoxContainer/BtnSettings:
		_show_overlay(_settings_overlay)
	elif button == $CanvasLayer/VBoxContainer/BtnCredits:
		_show_overlay(_credits_overlay)
	elif button == $CanvasLayer/VBoxContainer/BtnExit:
		get_tree().quit()


func _start_new_game():
	GameState.lives = GameState.max_lives
	GameState.reset_run_timer()
	GameState.mark_fresh_run()
	for button in _buttons:
		button.disabled = true
	if _music:
		_music.stop()
	monster_intro.play_scream()
	$Intro.play("intro")

	# Start loading the world while the scream plays, then fade to black over
	# the last 0.35 s of the existing 3 s delay. The cover installed afterward
	# lives on the root, so it survives the scene change with no grey frame.
	_build_fade_overlay()
	_begin_threaded_load(GameState.GAME_SCENE)
	await get_tree().create_timer(2.85).timeout
	await _fade_to_black(0.3)
	_install_persistent_cover()

	var packed := await _await_loaded_scene()
	if packed:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(GameState.GAME_SCENE)


# Full-screen black fade owned by the menu, above every other canvas layer.
func _build_fade_overlay() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "MenuFade"
	_fade_layer.layer = 120
	_fade_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_fade_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.name = "Fade"
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _fade_to_black(duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, duration) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	await tw.finished


# Hands the black screen from the menu-owned fade to a cover parented to the
# root. The world manager reuses this same node instead of creating its own.
func _install_persistent_cover() -> void:
	if get_tree().get_first_node_in_group("level_cover") == null:
		var cover := LEVEL_COVER_SCRIPT.new()
		cover.name = "LevelCover"
		get_tree().root.add_child(cover)

	if is_instance_valid(_fade_layer):
		if _fade_layer.get_parent():
			_fade_layer.get_parent().remove_child(_fade_layer)
		_fade_layer.queue_free()
		_fade_layer = null
		_fade_rect = null


func _begin_threaded_load(path: String) -> void:
	_scene_load_path = path
	if ResourceLoader.load_threaded_request(path, "PackedScene") != OK:
		_scene_load_path = ""


# Polls the background load. Returns null if it failed, so the caller can fall
# back to a normal scene change (still behind the black fade).
func _await_loaded_scene() -> PackedScene:
	if _scene_load_path.is_empty():
		return null
	while true:
		var status := ResourceLoader.load_threaded_get_status(_scene_load_path)
		match status:
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
			ResourceLoader.THREAD_LOAD_LOADED:
				return ResourceLoader.load_threaded_get(_scene_load_path) as PackedScene
			_:
				return null
	return null


# Small, low-contrast line in the bottom corner; version comes from the
# project setting so there is one source of truth.
func _add_copyright_label() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	var label := Label.new()
	label.name = "CopyrightLabel"
	label.text = "© 2026 Dimlit Games. All rights reserved.  v%s" % version
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_font_override("font", MENU_FONT)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6, 0.55))
	label.anchor_left = 1.0
	label.anchor_top = 1.0
	label.anchor_right = 1.0
	label.anchor_bottom = 1.0
	label.offset_left = -560.0
	label.offset_top = -30.0
	label.offset_right = -14.0
	label.offset_bottom = -10.0
	$CanvasLayer.add_child(label)


func _on_button_mouse_entered(button: Button):
	button.get_theme_stylebox("normal").bg_color = HOVER_BG


func _on_button_mouse_exited(button: Button):
	button.get_theme_stylebox("normal").bg_color = DEFAULT_BG


func _on_sensitivity_changed(value: float):
	GameState.set_mouse_sensitivity(value)


func _on_camera_smoothing_changed(value: float):
	GameState.set_camera_smoothing(value)


func _on_music_volume_changed(value: float) -> void:
	GameState.set_music_volume(value)
	if _music:
		_music.volume_db = value


func _show_overlay(overlay: Control):
	_hide_overlays()
	overlay.visible = true


func _hide_overlays():
	if _settings_overlay:
		_settings_overlay.visible = false
	if _credits_overlay:
		_credits_overlay.visible = false


func _hide_settings():
	_settings_overlay.visible = false


func _hide_credits():
	_credits_overlay.visible = false


# Music starts only once the launch splash's black cover begins fading out,
# so it is never heard from behind a black screen.
func _start_menu_music() -> void:
	var cover_fade := SceneCoverScript.wait_for_fade()
	if cover_fade.get_object() != null:
		await cover_fade
	if _music:
		_music.play()


func _build_settings_overlay() -> Control:
	var overlay := _build_overlay_root("SettingsOverlay")
	_settings_overlay = overlay

	var panel := _make_panel("SettingsPanel")
	overlay.get_node("Center").add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.name = "Content"
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	vbox.add_child(_make_title_label("SETTINGS"))

	var display_label := _make_title_label("DISPLAY MODE")
	display_label.add_theme_font_size_override("font_size", 20)
	vbox.add_child(display_label)
	vbox.add_child(_make_display_mode_row())

	var slider_label := _make_title_label("MOUSE SENSITIVITY")
	slider_label.add_theme_font_size_override("font_size", 20)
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

	var smoothing_label := _make_title_label("CAMERA SMOOTHING")
	smoothing_label.add_theme_font_size_override("font_size", 20)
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

	var music_label := _make_title_label("MUSIC VOLUME")
	music_label.add_theme_font_size_override("font_size", 20)
	vbox.add_child(music_label)

	var music_slider := HSlider.new()
	music_slider.min_value = -40.0
	music_slider.max_value = 0.0
	music_slider.step = 1.0
	music_slider.value = GameState.music_volume
	music_slider.custom_minimum_size = Vector2(300, 0)
	music_slider.value_changed.connect(_on_music_volume_changed)
	vbox.add_child(music_slider)

	vbox.add_child(_make_back_button("SettingsBack", _hide_settings))
	return overlay


# Two focusable buttons matching the settings sliders' look. The selected mode
# is highlighted; F11 keeps both menus in sync through GameState.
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
	var selected := Color(0.9, 0.85, 0.5)
	_windowed_button.add_theme_color_override("font_color",
		selected if GameState.display_mode == GameState.DisplayMode.WINDOWED else FONT_COLOR)
	_fullscreen_button.add_theme_color_override("font_color",
		selected if GameState.display_mode == GameState.DisplayMode.FULLSCREEN else FONT_COLOR)


func _on_display_mode_changed(_mode: int) -> void:
	_refresh_display_buttons()


func _build_credits_overlay() -> Control:
	var overlay := _build_overlay_root("CreditsOverlay")
	_credits_overlay = overlay

	var panel := _make_panel("CreditsPanel")
	overlay.get_node("Center").add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.name = "Content"
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	vbox.add_child(_make_title_label("CREDITS"))

	for line in CREDITS_LINES:
		var label := _make_title_label(line)
		if line == "REMNANT":
			label.add_theme_font_size_override("font_size", 40)
		vbox.add_child(label)

	vbox.add_child(_make_back_button("CreditsBack", _hide_credits))
	return overlay


func _build_overlay_root(overlay_name: String) -> Control:
	var overlay := Control.new()
	overlay.name = overlay_name
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false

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

	return overlay


func _make_panel(panel_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.set_corner_radius_all(4)
	style.content_margin_left = 32.0
	style.content_margin_top = 24.0
	style.content_margin_right = 32.0
	style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _make_title_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", MENU_FONT)
	label.add_theme_color_override("font_color", FONT_COLOR)
	label.add_theme_font_size_override("font_size", 28)
	return label


func _make_back_button(button_name: String, callback: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = "BACK"
	button.custom_minimum_size = Vector2(200, 0)
	button.add_theme_font_override("font", MENU_FONT)
	button.add_theme_color_override("font_color", FONT_COLOR)
	button.add_theme_font_size_override("font_size", 22)

	var style := StyleBoxFlat.new()
	style.bg_color = DEFAULT_BG
	style.set_corner_radius_all(4)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", style)
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	button.pressed.connect(callback)
	button.mouse_entered.connect(_on_button_mouse_entered.bind(button))
	button.mouse_exited.connect(_on_button_mouse_exited.bind(button))
	return button
