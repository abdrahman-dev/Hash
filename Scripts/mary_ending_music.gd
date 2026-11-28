class_name MaryEndingMusic
extends AudioStreamPlayer


## Ending theme for the Mary puzzle. Parented to the SceneTree root so it
## survives the world -> ending.tscn change. Deliberately not in bg_music.
## The tween only animates fade_gain_db; volume_db is computed in ONE place
## (_apply_volume) so the slider can never fight the fade and leave us at -80.

signal fade_finished

const GROUP := "mary_ending_music"
const TRACK_PATH := "res://Sounds/Theme/remnant_mary_ending.ogg"
const VOLUME_OFFSET_DB := -2.0
const SILENT_GAIN_DB := -80.0
const FADE_IN_TIME := 2.0
const FADE_OUT_TIME := 2.0

var fade_gain_db: float = SILENT_GAIN_DB

var _fade_tween: Tween = null
var _started: bool = false
var _stopping: bool = false
var _seen_ending_scene: bool = false


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	bus = "Master"

	var stream := load(TRACK_PATH) as AudioStreamOggVorbis
	if stream == null:
		push_error("MaryEndingMusic: failed to load %s" % TRACK_PATH)
		return
	# Same pattern as the working dread loop: set loop before assigning/playing.
	stream.loop = true
	self.stream = stream

	fade_gain_db = SILENT_GAIN_DB
	_apply_volume()


func start_music() -> void:
	# stream/loop are ready from _ready, and this node is already in the tree.
	if _started or _stopping or stream == null:
		return
	_started = true
	fade_gain_db = SILENT_GAIN_DB
	_apply_volume()
	play()
	# MARY_MUSIC_DEBUG
	print("MARY_MUSIC_DEBUG at play(): playing=%s volume_db=%.2f gain=%.2f" % [playing, volume_db, fade_gain_db])
	_fade_to(0.0, FADE_IN_TIME).tween_callback(_on_fade_in_done)


func fade_out_and_stop(duration: float = FADE_OUT_TIME) -> void:
	if _stopping:
		return
	_stopping = true
	if not _started:
		stop()
		fade_finished.emit()
		queue_free()
		return
	_fade_to(SILENT_GAIN_DB, duration).tween_callback(_finish_stop)


func _process(_delta: float) -> void:
	if not _started and not _stopping:
		return

	# Failsafe: if the player leaves via the pause menu instead of the ending,
	# do not strand this root-level player in the main menu.
	var scene := get_tree().current_scene
	if scene and not _stopping:
		var path := scene.scene_file_path.to_lower()
		if path.ends_with("endingmary.tscn") or path.ends_with("ending.tscn"):
			_seen_ending_scene = true
		elif _seen_ending_scene:
			fade_out_and_stop(0.3)
			return

	# Only writer of volume_db. Works while paused because process_mode is ALWAYS.
	_apply_volume()


func _apply_volume() -> void:
	volume_db = GameState.music_volume + VOLUME_OFFSET_DB + fade_gain_db


func _set_fade_gain_db(value: float) -> void:
	fade_gain_db = value
	_apply_volume()


func _fade_to(target_gain_db: float, duration: float) -> Tween:
	if _fade_tween != null:
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	# tween_method avoids relying on a custom variable being engine-addressable.
	_fade_tween.tween_method(_set_fade_gain_db, fade_gain_db, target_gain_db, maxf(duration, 0.0))
	return _fade_tween


func _on_fade_in_done() -> void:
	_apply_volume()
	# MARY_MUSIC_DEBUG
	print("MARY_MUSIC_DEBUG fade-in done: playing=%s volume_db=%.2f gain=%.2f" % [playing, volume_db, fade_gain_db])


func _finish_stop() -> void:
	stop()
	fade_finished.emit()
	queue_free()
