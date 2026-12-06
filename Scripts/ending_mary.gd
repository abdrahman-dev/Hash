extends Node3D


const LINES: Array[String] = [
	"This place...",
	"I know this corridor.",
	"She was here."
]

const FONT = preload("res://Fonts/IMFellEnglish-Regular.ttf")
const CAMERA_RISE_DURATION := 2.5
const CAMERA_START_PITCH_DEG := -75.0
const CHAR_DELAY := 0.05
const LINE_HOLD := 1.5
const FADE_DURATION := 0.4
const TEXT_COLOR := Color(0.85, 0.85, 0.85, 1.0)
const FONT_SIZE := 36
const TYPING_VOLUME_DB := -12.0
const TYPING_SKIP_CHARS := " .,!?;:'\"()[]{}<>-_—…"

# Hint shown once when the player first gets close to the table with the
# paper and the knife. The area is created in code around the table.
@export var table_hint_text: String = "Use the knife. Then write her name."
@export var table_hint_area_size: Vector3 = Vector3(6.0, 3.0, 6.0)
@export var table_hint_area_offset: Vector3 = Vector3(0.0, 1.0, 0.0)
@export var table_hint_fade_in: float = 0.4
@export var table_hint_hold: float = 4.0
@export var table_hint_fade_out: float = 0.6


enum Phase { CAMERA_RISE, TYPING, LINE_FADE, DONE }


var _player: CharacterBody3D
var _camera_pivot: Node3D
var _camera: Camera3D
var _flashlight: SpotLight3D
var _typing_sound: AudioStreamPlayer
var _ui_layer: CanvasLayer
var _dialog_label: Label
var _camera_tween: Tween
var _label_tween: Tween

var _phase := Phase.CAMERA_RISE
var _line_index := 0
var _char_index := 0
var _char_timer := 0.0
var _hold_timer := 0.0
var _normal_pivot_rotation: Vector3

var _table_hint_area: Area3D
var _table_hint_shown := false
var _player_in_table_hint := false

# Audio-synced typing (Ticktone), with the old char timer as fallback.
# Preloaded directly so it does not depend on the global class cache.
const DialogueTyperScript := preload("res://Scripts/dialogue_typer.gd")

var _typer: DialogueTyperScript
var _use_typer := false
var _typer_waiting := false


func _ready():
	_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	if _player == null:
		push_error("ending_mary: Player not found in group 'player'")
		queue_free()
		return

	# Start the corridor theme as soon as the Mary corridor loads. The name
	# puzzle later calls the same method again, which is safely ignored.
	if _player.has_method("start_mary_ending_music"):
		_player.call("start_mary_ending_music")

	_player.set("_flashlight_on", false)
	_flashlight = _player.get("flashlight") as SpotLight3D
	if _flashlight == null:
		_flashlight = _player.get_node_or_null("CameraPivot/Camera/SpotLight3D") as SpotLight3D
	if _flashlight == null:
		_flashlight = _player.get_node_or_null("CameraPivot/Camera3D/SpotLight3D") as SpotLight3D
	if _flashlight:
		_flashlight.visible = false

	var intro := _player.get_node_or_null("IntroController") as Node
	if intro:
		intro.process_mode = Node.PROCESS_MODE_DISABLED

	_camera_pivot = _player.get_node_or_null("CameraPivot") as Node3D
	if _camera_pivot == null:
		push_error("ending_mary: CameraPivot not found on player")
		queue_free()
		return

	_camera = _camera_pivot.get_node_or_null("Camera") as Camera3D
	if _camera == null:
		_camera = _camera_pivot.get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		push_error("ending_mary: Camera not found under CameraPivot")
		queue_free()
		return

	_typing_sound = _player.get_node_or_null("Typing") as AudioStreamPlayer
	if _typing_sound:
		_typing_sound.volume_db = TYPING_VOLUME_DB
		_disable_stream_loop(_typing_sound)
	var ticktone: Variant = _player.get("use_ticktone_dialogue")
	_use_typer = true if ticktone == null else bool(ticktone)

	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "UI"
	_ui_layer.layer = 10
	_ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ui_layer)

	_dialog_label = Label.new()
	_dialog_label.name = "DialogLabel"
	_dialog_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialog_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dialog_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dialog_label.add_theme_font_override("font", FONT)
	_dialog_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_dialog_label.add_theme_color_override("font_color", TEXT_COLOR)
	_dialog_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_dialog_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog_label.offset_left = 100
	_dialog_label.offset_right = -100
	_dialog_label.offset_top = -50
	_dialog_label.offset_bottom = 400
	_dialog_label.modulate.a = 0.0
	_dialog_label.visible = false
	_ui_layer.add_child(_dialog_label)

	_player.set("_control_locked", true)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	_hide_game_ui()
	if _flashlight:
		_flashlight.visible = false

	_normal_pivot_rotation = _camera_pivot.rotation
	_camera_pivot.rotation = _normal_pivot_rotation + Vector3(deg_to_rad(CAMERA_START_PITCH_DEG), 0.0, 0.0)

	_camera_tween = create_tween()
	_camera_tween.tween_property(_camera_pivot, "rotation:x", _normal_pivot_rotation.x, CAMERA_RISE_DURATION) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	_camera_tween.finished.connect(_on_camera_rise_done)

	_setup_table_hint()

	# The Mary corridor has a wooden floor: same footsteps, different stream.
	if _player.has_method("use_wood_footsteps"):
		_player.call("use_wood_footsteps")


# Restores the maze footsteps when the corridor is left or restarted.
func _exit_tree():
	if _player and is_instance_valid(_player) and _player.has_method("use_default_footsteps"):
		_player.call("use_default_footsteps")


func _on_camera_rise_done():
	if _camera_tween:
		_camera_tween.kill()
		_camera_tween = null
	_camera_pivot.rotation = _normal_pivot_rotation
	_begin_typing()


func _begin_typing():
	_phase = Phase.TYPING
	_line_index = 0
	_char_index = 0
	_char_timer = 0.0
	_hold_timer = 0.0
	_typer_waiting = false
	if _use_typer and _dialog_label:
		_typer = DialogueTyperScript.new()
		add_child(_typer)
		var bus: StringName = _typing_sound.bus if _typing_sound else &"Master"
		_typer.setup(_dialog_label, bus, TYPING_VOLUME_DB)
	_show_current_line()


func _show_current_line():
	if _dialog_label:
		_dialog_label.text = ""
		_dialog_label.modulate.a = 1.0
		_dialog_label.visible = true


func _process(delta: float):
	if _player_in_table_hint and not _table_hint_shown:
		_try_show_table_hint()
	match _phase:
		Phase.TYPING:
			_process_typing(delta)
		Phase.LINE_FADE:
			_hold_timer -= delta
			if _hold_timer <= 0.0:
				_fade_out_current_line()


func _process_typing(delta: float):
	if _use_typer:
		_process_typing_audio(delta)
		return
	if _line_index >= LINES.size():
		return

	if _char_index == 0 and _dialog_label:
		_dialog_label.text = ""
		_dialog_label.visible = true

	var line := LINES[_line_index]
	if _char_index < line.length():
		_char_timer += delta
		while _char_timer >= CHAR_DELAY and _char_index < line.length():
			_char_timer -= CHAR_DELAY
			_char_index += 1
			if not _is_skip_char(line[_char_index - 1]):
				_play_typing_sound()
		if _dialog_label:
			_dialog_label.text = line.substr(0, _char_index)
	else:
		_hold_timer += delta
		if _hold_timer >= LINE_HOLD:
			_hold_timer = 0.0
			_phase = Phase.LINE_FADE


func _process_typing_audio(delta: float):
	if _typer == null or _dialog_label == null:
		_use_typer = false
		return
	if _typer.is_running():
		return
	if _typer_waiting:
		_hold_timer += delta
		if _hold_timer >= LINE_HOLD:
			_hold_timer = 0.0
			_typer_waiting = false
			_phase = Phase.LINE_FADE
		return
	if _line_index >= LINES.size():
		_finish_sequence()
		return
	var line := LINES[_line_index]
	if not _typer.start(line, float(line.length()) * CHAR_DELAY):
		_use_typer = false
		return
	_typer_waiting = true


func _fade_out_current_line():
	if _dialog_label and _label_tween == null:
		_label_tween = create_tween()
		_label_tween.tween_property(_dialog_label, "modulate:a", 0.0, FADE_DURATION)
		_label_tween.finished.connect(_on_line_fade_done)


func _on_line_fade_done():
	if _label_tween:
		_label_tween.kill()
		_label_tween = null
	_line_index += 1
	_char_index = 0
	_char_timer = 0.0
	if _line_index >= LINES.size():
		_finish_sequence()
	else:
		_phase = Phase.TYPING
		_show_current_line()


# ---------------------------------------------------------------------------
# Table hint
# ---------------------------------------------------------------------------

# Area3D around the table with the paper and the knife, created in code so the
# size and offset stay tunable from the Inspector.
func _setup_table_hint() -> void:
	var table := get_node_or_null("EndingProps/Table") as Node3D
	if table == null:
		push_warning("ending_mary: Table not found - table hint disabled")
		return
	# A singular parent basis would hand Jolt an invalid Area3D transform.
	if absf(table.global_transform.basis.determinant()) < 0.0001:
		push_warning("ending_mary: Table transform is singular - table hint disabled")
		return
	var safe_size := Vector3(
		maxf(table_hint_area_size.x, 0.01),
		maxf(table_hint_area_size.y, 0.01),
		maxf(table_hint_area_size.z, 0.01)
	)

	_table_hint_area = Area3D.new()
	_table_hint_area.name = "TableHintArea"
	_table_hint_area.position = table_hint_area_offset
	_table_hint_area.monitoring = true
	_table_hint_area.body_entered.connect(_on_table_hint_body_entered)
	_table_hint_area.body_exited.connect(_on_table_hint_body_exited)

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = safe_size
	shape.shape = box
	_table_hint_area.add_child(shape)

	table.add_child(_table_hint_area)


func _on_table_hint_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	_player_in_table_hint = true
	_try_show_table_hint()


func _on_table_hint_body_exited(body: Node3D) -> void:
	if body.is_in_group("player"):
		_player_in_table_hint = false


# Once per attempt. If a blocker is active on entry (paper, pause, ending,
# death), the hint waits and appears when the player is free again.
func _try_show_table_hint() -> void:
	if _table_hint_shown or not _player_in_table_hint:
		return
	if _table_hint_blocked():
		return
	_table_hint_shown = true
	if _player and _player.has_method("show_message"):
		_player.call("show_message", table_hint_text,
			table_hint_fade_in, table_hint_hold, table_hint_fade_out)


func _table_hint_blocked() -> bool:
	if _player == null:
		return true
	if _phase != Phase.DONE:
		return true
	if bool(_player.get("_mary_ui_open")):
		return true
	if bool(_player.get("_death_active")):
		return true
	if bool(_player.get("_mary_puzzle_finished")):
		return true
	var tree := get_tree()
	if tree == null or tree.paused:
		return true
	var pause_menu := _player.get_node_or_null("PauseLayer/PauseMenu") as CanvasItem
	if pause_menu != null and pause_menu.visible:
		return true
	return false


func _hide_game_ui():
	var game_ui := _player.get_node_or_null("GameUI") as CanvasLayer
	if game_ui:
		for child_name in ["StaminaBar", "CrosshairDot", "BookUI", "LivesUI", "InteractPrompt"]:
			var child := game_ui.get_node_or_null(child_name) as CanvasItem
			if child:
				child.visible = false


func _finish_sequence():
	_phase = Phase.DONE
	if _typer:
		_typer.stop(true)
	if _typing_sound and _typing_sound.playing:
		_typing_sound.stop()
	if _dialog_label:
		_dialog_label.visible = false
		_dialog_label.queue_free()
	if _ui_layer:
		_ui_layer.queue_free()
	if _player:
		_player.set("_control_locked", false)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _disable_stream_loop(player: AudioStreamPlayer) -> void:
	var stream := player.stream
	if stream and stream.get_class() == "AudioStreamMP3" and stream.loop:
		stream.loop = false


func _play_typing_sound():
	if _typing_sound and _typing_sound.stream:
		_typing_sound.stop()
		_typing_sound.play()


func _is_skip_char(c: String) -> bool:
	return c in TYPING_SKIP_CHARS
