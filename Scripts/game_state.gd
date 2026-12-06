extends Node


const MAIN_MENU_SCENE := "res://Scenes/MainManu(original).tscn"
const GAME_SCENE := "res://Scenes/world.tscn"
const SETTINGS_PATH := "user://remnant_settings.cfg"
const WINDOWED_SIZE := Vector2i(1280, 720)

enum DisplayMode { WINDOWED, FULLSCREEN }

signal display_mode_changed(mode: int)

var lives: int = 3
var max_lives: int = 3

var mouse_sensitivity: float = 1.0

# 0 = instant camera, 1 = full smoothing. Shared by the main menu and pause menu.
var camera_smoothing: float = 0.0

var music_volume: float = -14.0

var display_mode: int = DisplayMode.WINDOWED

# Negative means no best time has been recorded yet.
var best_time_seconds: float = -1.0

# Total run time, kept here so it survives scene changes and the maze reload.
var run_time_seconds: float = 0.0
var _run_timer_active: bool = false

# Set only by New Game so the next player scene starts with a worn flashlight.
# Scene reloads for the Mary puzzle, the ending and returning to the menu do
# not set it, so starting wear is never reapplied to an existing run.
var fresh_run_pending: bool = false


func _ready() -> void:
	# Keeps F11 and the run timer working while the pause menu pauses the tree.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	_apply_display_mode()


func _process(delta: float) -> void:
	if not _run_timer_active:
		return
	var tree := get_tree()
	if tree == null or tree.paused:
		return
	var player := tree.get_first_node_in_group("player")
	if player == null:
		return
	# Intro cutscenes, death sequences and other locked moments do not count.
	if bool(player.get("_death_active")) or bool(player.get("_control_locked")):
		return
	run_time_seconds += delta


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		toggle_display_mode()
		get_viewport().set_input_as_handled()


func mark_fresh_run() -> void:
	fresh_run_pending = true


func consume_fresh_run() -> bool:
	if not fresh_run_pending:
		return false
	fresh_run_pending = false
	return true


# --- run timer -------------------------------------------------------------

func reset_run_timer() -> void:
	run_time_seconds = 0.0
	_run_timer_active = false


func start_run_timer() -> void:
	_run_timer_active = true


func stop_run_timer() -> void:
	_run_timer_active = false


func is_run_timer_active() -> bool:
	return _run_timer_active


# Returns true when the run set a new best (saved immediately).
func record_best_time(seconds: float) -> bool:
	var value := maxf(seconds, 0.0)
	if best_time_seconds >= 0.0 and value >= best_time_seconds:
		return false
	best_time_seconds = value
	_save_settings()
	return true


func format_time(seconds: float) -> String:
	var total := int(maxf(seconds, 0.0))
	var hours := int(total / 3600.0)
	var minutes := int((total % 3600) / 60.0)
	var secs := total % 60
	if hours > 0:
		return "%d:%02d:%02d" % [hours, minutes, secs]
	return "%02d:%02d" % [minutes, secs]


# --- display mode ----------------------------------------------------------

func set_display_mode(mode: int) -> void:
	var new_mode := DisplayMode.FULLSCREEN if int(mode) == DisplayMode.FULLSCREEN else DisplayMode.WINDOWED
	if display_mode == new_mode:
		return
	display_mode = new_mode
	_apply_display_mode()
	_save_settings()
	display_mode_changed.emit(display_mode)


func toggle_display_mode() -> void:
	set_display_mode(DisplayMode.WINDOWED if display_mode == DisplayMode.FULLSCREEN else DisplayMode.FULLSCREEN)


func is_fullscreen() -> bool:
	return display_mode == DisplayMode.FULLSCREEN


func _apply_display_mode() -> void:
	if display_mode == DisplayMode.FULLSCREEN:
		# Borderless fullscreen, never exclusive.
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(WINDOWED_SIZE)
		var screen := DisplayServer.window_get_current_screen()
		var screen_size := DisplayServer.screen_get_size(screen)
		DisplayServer.window_set_position((screen_size - WINDOWED_SIZE) / 2)


# --- settings --------------------------------------------------------------

func set_mouse_sensitivity(value: float) -> void:
	var clamped := clampf(value, 0.1, 3.0)
	if is_equal_approx(clamped, mouse_sensitivity):
		return
	mouse_sensitivity = clamped
	_save_settings()


func set_camera_smoothing(value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	if is_equal_approx(clamped, camera_smoothing):
		return
	camera_smoothing = clamped
	_save_settings()


func set_music_volume(value: float) -> void:
	var clamped := clampf(value, -40.0, 0.0)
	if is_equal_approx(clamped, music_volume):
		return
	music_volume = clamped
	_save_settings()


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	var saved_mode := int(_cfg_number(cfg, "display", "mode", float(DisplayMode.WINDOWED)))
	display_mode = DisplayMode.FULLSCREEN if saved_mode == DisplayMode.FULLSCREEN else DisplayMode.WINDOWED
	music_volume = clampf(_cfg_number(cfg, "audio", "music_volume", music_volume), -40.0, 0.0)
	mouse_sensitivity = clampf(_cfg_number(cfg, "input", "mouse_sensitivity", mouse_sensitivity), 0.1, 3.0)
	camera_smoothing = clampf(_cfg_number(cfg, "camera", "smoothing", camera_smoothing), 0.0, 1.0)
	var best := _cfg_number(cfg, "run", "best_time_seconds", -1.0)
	best_time_seconds = best if best >= 0.0 else -1.0


func _cfg_number(cfg: ConfigFile, section: String, key: String, fallback: float) -> float:
	var value: Variant = cfg.get_value(section, key, fallback)
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return float(value)
	return fallback


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "mode", display_mode)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("camera", "smoothing", camera_smoothing)
	if best_time_seconds >= 0.0:
		cfg.set_value("run", "best_time_seconds", best_time_seconds)
	var err := cfg.save(SETTINGS_PATH)
	if err != OK:
		push_warning("GameState: could not save settings (%s)" % err)
