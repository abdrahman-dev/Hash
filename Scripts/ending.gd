extends CanvasLayer

const LINES := [
	"The curse is broken.",
	"The way is open.",
	"She is waiting.",
]

const FONT = preload("res://Fonts/IMFellEnglish-Regular.ttf")
const WIFY_AUDIO = preload("res://Sounds/wify/wify.mp3")
const CreditsScript := preload("res://Scripts/credits.gd")
const TEXT_COLOR := Color(0.85, 0.85, 0.85, 1.0)
const FADE_DURATION := 0.4
const LINE_HOLD := 2.5
const SCREAM_VOLUME_DB := -5.0
const WIFY_VOLUME_DB := 2.0

const TIME_FONT_SIZE := 22
const TIME_ACCENT := Color(0.9, 0.85, 0.5)
const TIME_MARGIN_TOP := 24.0
const TIME_FADE_DELAY := 0.4
const TIME_FADE_DURATION := 1.0

@onready var _fade: ColorRect = $Fade
@onready var _label: Label = $Label
@onready var _screams: Array[AudioStreamPlayer] = [$Scream1, $Scream2, $Scream3]

# Ending music fade started near the end of the credits (never twice).
var _music_fade: Signal = Signal()
var _music_fade_started := false

func _ready():
	_fade.color = Color(0, 0, 0, 1.0)
	_label.visible = false
	_label.add_theme_font_override("font", FONT)
	_label.add_theme_font_size_override("font_size", 48)
	_label.add_theme_color_override("font_color", TEXT_COLOR)
	for scream in _screams:
		scream.volume_db = SCREAM_VOLUME_DB
	_show_run_summary()
	_run_sequence()


# Small top-of-screen run time, independent of the existing ending sequence.
func _show_run_summary() -> void:
	var run_seconds := GameState.run_time_seconds
	var is_new_best := GameState.record_best_time(run_seconds)
	var best := GameState.best_time_seconds
	if best < 0.0:
		best = run_seconds

	var box := VBoxContainer.new()
	box.name = "RunTimeBox"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.add_theme_constant_override("separation", 2)
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.offset_left = -300.0
	box.offset_right = 300.0
	box.offset_top = TIME_MARGIN_TOP
	box.offset_bottom = TIME_MARGIN_TOP + 120.0
	add_child(box)

	box.add_child(_make_time_label("TIME %s" % GameState.format_time(run_seconds), TEXT_COLOR))
	box.add_child(_make_time_label("BEST %s" % GameState.format_time(best), TEXT_COLOR))
	if is_new_best:
		box.add_child(_make_time_label("NEW BEST", TIME_ACCENT))

	box.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_interval(TIME_FADE_DELAY)
	tw.tween_property(box, "modulate:a", 1.0, TIME_FADE_DURATION)


func _make_time_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", TIME_FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	return label

func _run_sequence() -> void:
	for node in get_tree().get_nodes_in_group("bg_music"):
		node.queue_free()
	await _fade_to_black(0.5)
	await get_tree().create_timer(1.0).timeout

	for line in LINES:
		await _show_line(line)

	var scream := _screams[randi() % _screams.size()]
	scream.play()
	await scream.finished

	await get_tree().create_timer(0.5).timeout

	var wify := AudioStreamPlayer.new()
	wify.stream = WIFY_AUDIO
	wify.volume_db = WIFY_VOLUME_DB
	add_child(wify)
	wify.play()
	await wify.finished

	await get_tree().create_timer(1.5).timeout
	# Credits keep the ending music playing; its fade starts near their end.
	await _run_credits()
	await _fade_to_black(1.0)
	if _music_fade.get_object() != null:
		await _music_fade
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file("res://Scenes/MainManu(original).tscn")


func _run_credits() -> void:
	var credits := CreditsScript.new()
	add_child(credits)
	credits.near_end.connect(_on_credits_near_end)
	await credits.finished
	if not _music_fade_started:
		_start_ending_music_fade()


func _on_credits_near_end() -> void:
	_start_ending_music_fade()


func _start_ending_music_fade() -> void:
	if _music_fade_started:
		return
	_music_fade_started = true
	_music_fade = _fade_out_mary_ending_music(2.0)

func _show_line(line: String) -> Signal:
	_label.text = line
	_label.modulate.a = 0.0
	_label.visible = true
	var tw := create_tween()
	tw.tween_property(_label, "modulate:a", 1.0, FADE_DURATION)
	tw.tween_interval(LINE_HOLD)
	tw.tween_property(_label, "modulate:a", 0.0, FADE_DURATION)
	return tw.finished

func _fade_to_black(duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, duration)
	await tw.finished


func _fade_out_mary_ending_music(duration: float) -> Signal:
	var music := get_tree().get_first_node_in_group("mary_ending_music") as MaryEndingMusic
	if music == null:
		return get_tree().create_timer(0.0).timeout
	music.fade_out_and_stop(duration)
	return music.fade_finished
