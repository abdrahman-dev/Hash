extends Node


const MAIN_MENU_SCENE := "res://Scenes/MainManu(original).tscn"
const GAME_SCENE := "res://Scenes/world.tscn"

var lives: int = 3
var max_lives: int = 3

var mouse_sensitivity: float = 1.0

# 0 = instant camera, 1 = full smoothing. Shared by the main menu and pause menu.
var camera_smoothing: float = 0.0

var music_volume: float = -14.0

# Set only by New Game so the next player scene starts with a worn flashlight.
# Scene reloads for the Mary puzzle, the ending and returning to the menu do
# not set it, so starting wear is never reapplied to an existing run.
var fresh_run_pending: bool = false


func mark_fresh_run() -> void:
	fresh_run_pending = true


func consume_fresh_run() -> bool:
	if not fresh_run_pending:
		return false
	fresh_run_pending = false
	return true
