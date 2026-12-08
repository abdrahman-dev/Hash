extends CanvasLayer

## End credits shown after the ending text and the TIME/BEST block.
## LINES is the single editable place for the credit content.

signal finished
signal near_end

const LINES: Array[String] = [
	"REMNANT",
	"A game by Dimlit Games",
	"Design, programming and level design: Abdrahman Walied Mussa",
	"Dialogue typing sound: Ticktone",
	"Music and ambient sound: procedural, generated with AI-written code",
	"Made with Godot Engine",
	"© 2026 Dimlit Games. All rights reserved.",
	"Thank you for playing.",
]

const UI_FONT := preload("res://Fonts/IMFellEnglish-Regular.ttf")
const LOGO_TEXTURE := preload("res://dimlitgameslogs/logo.webp")

const FADE_IN := 0.55
const HOLD := 1.35
const FADE_OUT := 0.45
const LOGO_SIZE := Vector2(260.0, 260.0)
const LOGO_FADE_IN := 0.6
const LOGO_HOLD := 2.2
const LOGO_FADE_OUT := 0.6
const SKIP_LOCK_TIME := 2.0

var _label: Label
var _logo: TextureRect
var _elapsed := 0.0
var _done := false


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_run()


func _build() -> void:
	var background := ColorRect.new()
	background.name = "CreditsBackground"
	background.color = Color.BLACK
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var center := CenterContainer.new()
	center.name = "CreditsCenter"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var column := VBoxContainer.new()
	column.name = "CreditsColumn"
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)

	_label = Label.new()
	_label.name = "CreditsLabel"
	_label.custom_minimum_size = Vector2(900.0, 0.0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_label.add_theme_font_override("font", UI_FONT)
	_label.add_theme_font_size_override("font_size", 28)
	_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.modulate.a = 0.0
	column.add_child(_label)

	_logo = TextureRect.new()
	_logo.name = "StudioLogo"
	_logo.texture = LOGO_TEXTURE
	_logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.custom_minimum_size = LOGO_SIZE
	_logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.modulate.a = 0.0
	column.add_child(_logo)


func _process(delta: float) -> void:
	_elapsed += delta


func _run() -> void:
	for line in LINES:
		if _done:
			return
		_label.text = line
		await _fade(_label, 1.0, FADE_IN)
		if _done:
			return
		await _wait(HOLD)
		if _done:
			return
		await _fade(_label, 0.0, FADE_OUT)

	if _done:
		return
	_label.text = ""
	# Last stretch: the ending music may start fading here.
	near_end.emit()
	await _fade(_logo, 1.0, LOGO_FADE_IN)
	if _done:
		return
	await _wait(LOGO_HOLD)
	if _done:
		return
	await _fade(_logo, 0.0, LOGO_FADE_OUT)
	_finish()


func _unhandled_input(event: InputEvent) -> void:
	if _done or _elapsed < SKIP_LOCK_TIME:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			_finish()
	elif event is InputEventMouseButton and event.pressed:
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()


func _fade(node: CanvasItem, target: float, duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(node, "modulate:a", target, duration)
	await tw.finished


func _wait(duration: float) -> void:
	await get_tree().create_timer(duration).timeout
