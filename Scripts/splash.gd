extends Control

## Launch splash: the Dimlit Games logo card, then a "Made with Godot" card,
## then the main menu. Only runs at startup because it is the project's main
## scene; returning to the menu from the game goes straight to MAIN_MENU_SCENE.

const LOGO_TEXTURE := preload("res://dimlitgameslogs/logo.webp")
const GODOT_LOGO_TEXTURE := preload("res://dimlitgameslogs/Godot Engine.png")
const UI_FONT := preload("res://Fonts/IMFellEnglish-Regular.ttf")
const SceneCoverScript := preload("res://Scripts/scene_cover.gd")

const PRESENTS_TEXT := "DIMLIT GAMES PRESENTS"
const GODOT_TEXT := "MADE WITH GODOT ENGINE"

# Studio logo card keeps its original timing.
const CARD1_FADE := 0.8
const CARD1_HOLD := 1.6
# Second card: "Made with Godot".
const CARD2_FADE := 0.5
const CARD2_HOLD := 1.2

const SKIP_LOCK_TIME := 1.0
const LOGO_SIZE := Vector2(320.0, 320.0)
# The Godot logo takes ~27% of the viewport width, keeping its aspect ratio.
const GODOT_LOGO_WIDTH_RATIO := 0.27

var _logo: TextureRect
var _godot_logo: TextureRect
var _label: Label
var _tween: Tween
var _elapsed := 0.0
var _card := 0
var _done := false
var _menu_path := ""


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	_menu_path = GameState.MAIN_MENU_SCENE
	# Load the menu in the background while the cards play; the black cover
	# waits for it if it is not ready when the cards end.
	ResourceLoader.load_threaded_request(_menu_path, "PackedScene")
	_build()
	_play_card(0)


func _build() -> void:
	var background := ColorRect.new()
	background.name = "Background"
	background.color = Color.BLACK
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var center := CenterContainer.new()
	center.name = "Center"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)

	_logo = TextureRect.new()
	_logo.name = "Logo"
	_logo.texture = LOGO_TEXTURE
	# Pixel look: nearest filtering instead of the default linear filter.
	_logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.custom_minimum_size = LOGO_SIZE
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.modulate.a = 0.0
	column.add_child(_logo)

	_godot_logo = TextureRect.new()
	_godot_logo.name = "GodotLogo"
	_godot_logo.texture = GODOT_LOGO_TEXTURE
	# Smooth artwork: linear filtering, unlike the pixel-art studio logo.
	_godot_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_godot_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_godot_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var godot_side := maxf(160.0, get_viewport_rect().size.x * GODOT_LOGO_WIDTH_RATIO)
	_godot_logo.custom_minimum_size = Vector2(godot_side, godot_side)
	_godot_logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_godot_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_godot_logo.visible = false
	_godot_logo.modulate.a = 0.0
	column.add_child(_godot_logo)

	_label = Label.new()
	_label.name = "Presents"
	_label.text = PRESENTS_TEXT
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_override("font", UI_FONT)
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.modulate.a = 0.0
	column.add_child(_label)


func _play_card(index: int) -> void:
	if _done:
		return
	_card = index
	var is_logo_card := index == 0
	_logo.visible = is_logo_card
	_godot_logo.visible = not is_logo_card
	_label.text = PRESENTS_TEXT if is_logo_card else GODOT_TEXT
	_label.modulate.a = 0.0
	if is_logo_card:
		_logo.modulate.a = 0.0
	else:
		_godot_logo.modulate.a = 0.0

	var fade := CARD1_FADE if is_logo_card else CARD2_FADE
	var hold := CARD1_HOLD if is_logo_card else CARD2_HOLD

	_tween = create_tween()
	if is_logo_card:
		_tween.tween_property(_logo, "modulate:a", 1.0, fade)
		_tween.parallel().tween_property(_label, "modulate:a", 1.0, fade)
	else:
		_tween.tween_property(_godot_logo, "modulate:a", 1.0, fade)
		_tween.parallel().tween_property(_label, "modulate:a", 1.0, fade)
	_tween.tween_interval(hold)
	_tween.tween_property(_label, "modulate:a", 0.0, fade)
	if is_logo_card:
		_tween.parallel().tween_property(_logo, "modulate:a", 0.0, fade)
	else:
		_tween.parallel().tween_property(_godot_logo, "modulate:a", 0.0, fade)
	_tween.tween_callback(_on_card_finished)


func _on_card_finished() -> void:
	if _done:
		return
	if _card == 0:
		_play_card(1)
	else:
		_begin_transition()


func _process(delta: float) -> void:
	_elapsed += delta


func _unhandled_input(event: InputEvent) -> void:
	if _done or _elapsed < SKIP_LOCK_TIME:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_skip_card()
	elif event is InputEventMouseButton and event.pressed:
		_skip_card()
	elif event is InputEventJoypadButton and event.pressed:
		_skip_card()


# Skips the current card; skipping the last card goes to the menu.
func _skip_card() -> void:
	if _done:
		return
	if _tween and _tween.is_valid():
		_tween.kill()
	_on_card_finished()


func _begin_transition() -> void:
	if _done:
		return
	_done = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Black cover on the tree root: it survives the scene change and hides the
	# menu until it has rendered.
	var cover := SceneCoverScript.new()
	get_tree().root.add_child(cover)
	cover.run_transition(_menu_path)
