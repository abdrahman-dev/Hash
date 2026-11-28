extends Node


const MAIN_MENU_SCENE := "res://Scenes/MainManu(original).tscn"
const GAME_SCENE := "res://Scenes/world.tscn"

var lives: int = 3
var max_lives: int = 3

var mouse_sensitivity: float = 1.0

# 0 = instant camera, 1 = full smoothing. Shared by the main menu and pause menu.
var camera_smoothing: float = 0.0

var music_volume: float = -14.0
