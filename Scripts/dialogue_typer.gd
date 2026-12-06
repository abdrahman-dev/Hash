class_name DialogueTyper
extends Node


## Reveals a Label's text in lockstep with a Ticktone typing clip.
##
## Every character is shown when the clip's playback position reaches that
## character's start time, so the text can never drift away from the sound.
## Dynamic text (not present in dialogue_data.gd) uses a generic clip and an
## even reveal. Missing data or audio makes start() return false so callers can
## fall back to their old behavior.
signal finished

const DialogueData := preload("res://Scripts/dialogue_data.gd")
const FADE_OUT_TIME := 0.08
const DEFAULT_CHAR_DELAY := 0.05

# Only one dialogue clip may play at a time.
static var _active: DialogueTyper

var _label: Label
var _audio: AudioStreamPlayer
var _base_volume_db := -12.0
var _text := ""
var _char_times := PackedFloat32Array()
var _duration := 0.0
var _revealed := 0
var _running := false
var _paused := false
var _fade: Tween


func _ready() -> void:
	# Runs while paused so the clip and the reveal can be paused together.
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func setup(label: Label, bus: StringName = &"Master", volume_db: float = -12.0) -> void:
	_label = label
	_base_volume_db = volume_db
	_audio = AudioStreamPlayer.new()
	_audio.name = "DialogueTypingAudio"
	_audio.bus = bus
	_audio.volume_db = volume_db
	add_child(_audio)


func is_running() -> bool:
	return _running


# Starts revealing `text`. `fallback_duration` is the reveal time the old
# typewriter would have used; it only selects the generic clip for dynamic
# lines. Returns false when there is nothing usable to play.
func start(text: String, fallback_duration: float = 0.0) -> bool:
	if _label == null or _audio == null or text.is_empty():
		return false
	_stop_active()

	var line := _find_line(text)
	if line.is_empty():
		var target := fallback_duration
		if target <= 0.0:
			target = maxf(0.35, float(text.length()) * DEFAULT_CHAR_DELAY)
		line = _pick_generic(target)
		if line.is_empty():
			return false
		_duration = float(line["duration"])
		_char_times = _uniform_times(text.length(), _duration)
	else:
		_duration = float(line["duration"])
		_char_times = PackedFloat32Array(line["char_times"])

	if _fade and _fade.is_valid():
		_fade.kill()
	_fade = null
	_text = text
	_revealed = 0
	_running = true
	_paused = false
	_audio.volume_db = _base_volume_db
	_audio.stream = line["audio"]
	_audio.play()
	_label.text = ""
	_label.modulate.a = 1.0
	_active = self
	set_process(true)
	return true


# Stops the reveal and fades the clip out (0.08 s by default).
func stop(fade: bool = true) -> void:
	_running = false
	set_process(false)
	if _active == self:
		_active = null
	if _audio and _audio.playing:
		if fade and is_inside_tree():
			if _fade and _fade.is_valid():
				_fade.kill()
			_fade = create_tween()
			_fade.tween_property(_audio, "volume_db", -60.0, FADE_OUT_TIME)
			_fade.tween_callback(_audio.stop)
		else:
			_audio.stop()


func _process(_delta: float) -> void:
	if not _running:
		return

	if get_tree().paused:
		_paused = true
		_audio.stream_paused = true
		return
	if _paused:
		_paused = false
		_audio.stream_paused = false

	var position := _audio.get_playback_position()
	if not _audio.playing:
		position = _duration
	while _revealed < _text.length() and _revealed < _char_times.size() and _char_times[_revealed] <= position:
		_revealed += 1
	if _label:
		_label.text = _text.substr(0, _revealed)
	if _revealed >= _text.length() or not _audio.playing:
		_finish()


func _finish() -> void:
	_running = false
	set_process(false)
	if _label:
		_label.text = _text
	if _audio:
		_audio.stop()
	if _active == self:
		_active = null
	finished.emit()


func _exit_tree() -> void:
	if _active == self:
		_active = null


static func _stop_active() -> void:
	if _active and is_instance_valid(_active):
		_active.stop(true)
	_active = null


func _find_line(text: String) -> Dictionary:
	var lines: Dictionary = DialogueData.LINES
	if lines.has(text):
		return lines[text]
	return {}


func _pick_generic(target: float) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := INF
	for entry in DialogueData.GENERIC:
		var distance := absf(float(entry["duration"]) - target)
		if distance < best_distance:
			best_distance = distance
			best = entry
	return best


func _uniform_times(length: int, duration: float) -> PackedFloat32Array:
	var times := PackedFloat32Array()
	var step := duration / float(maxi(length, 1))
	for i in length:
		times.append(float(i) * step)
	return times
