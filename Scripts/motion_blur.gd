extends Node


## Cheap rotation-driven screen blur for the GL Compatibility renderer.
## The layer sits at -1, before the PSX WorldFX layer (0), so the HUD on
## layer 2 stays perfectly sharp. Nothing is drawn while blur is inactive.

@export var enabled: bool = false
@export var blur_strength: float = 1.0       # 0 turns the effect off
@export var max_blur: float = 0.005          # max UV offset at a fast flick
@export var deadzone: float = 0.15           # fraction of max_blur / turn speed

const FULL_BLUR_TURN_SPEED: float = 10.0     # rad/s that reaches max_blur
const SMOOTH_RESPONSE: float = 18.0
const FADE_IN_TIME: float = 0.3
const UNIFORM_EPSILON: float = 0.000000000001

var _player: CharacterBody3D
var _camera: Camera3D
var _pivot: Node3D

var _layer: CanvasLayer
var _material: ShaderMaterial
var _layer_visible: bool = false

var _last_yaw: float = 0.0
var _last_pitch: float = 0.0
var _has_last_angle: bool = false
var _smooth_dir: Vector2 = Vector2.ZERO
var _applied_dir: Vector2 = Vector2.ZERO
var _fade: float = 0.0


func _ready() -> void:
	# Must be able to hide itself while the rest of the tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_parent() as CharacterBody3D
	_resolve_camera()
	_build_overlay()


func _build_overlay() -> void:
	var shader := load("res://shaders/motion_blur.gdshader") as Shader
	_material = ShaderMaterial.new()
	if shader:
		_material.shader = shader
	_material.set_shader_parameter("blur_dir", Vector2.ZERO)

	_layer = CanvasLayer.new()
	_layer.name = "MotionBlurLayer"
	_layer.layer = -1
	add_child(_layer)

	var rect := ColorRect.new()
	rect.name = "MotionBlurRect"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(1.0, 1.0, 1.0, 1.0)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.material = _material
	_layer.add_child(rect)

	_layer.visible = false
	_layer_visible = false


func _resolve_camera() -> void:
	if _player == null:
		return
	var cam := _player.get("camera") as Camera3D
	if cam:
		_camera = cam
	var pivot := _player.get_node_or_null("CameraPivot") as Node3D
	if pivot:
		_pivot = pivot


func _process(delta: float) -> void:
	if _player == null:
		return
	if _camera == null or not is_instance_valid(_camera):
		_resolve_camera()

	var yaw: float = _player.rotation.y
	var pitch: float = 0.0
	if _pivot and is_instance_valid(_pivot):
		pitch = _pivot.rotation.x

	if not _has_last_angle:
		_last_yaw = yaw
		_last_pitch = pitch
		_has_last_angle = true
		return

	var yaw_delta: float = wrapf(yaw - _last_yaw, -PI, PI)
	var pitch_delta: float = pitch - _last_pitch
	_last_yaw = yaw
	_last_pitch = pitch

	_update_blur(yaw_delta, pitch_delta, delta)


func _update_blur(yaw_delta: float, pitch_delta: float, delta: float) -> void:
	if _is_blocked():
		_fade = 0.0
		_smooth_dir = Vector2.ZERO
		_set_layer_visible(false)
		_set_uniform(Vector2.ZERO)
		return

	_fade = minf(1.0, _fade + delta / FADE_IN_TIME)

	var target := Vector2.ZERO
	if delta > 0.0:
		var angular := Vector2(yaw_delta / delta, pitch_delta / delta)
		var speed: float = angular.length()
		if speed > 0.0:
			var normalized: float = clampf(speed / FULL_BLUR_TURN_SPEED, 0.0, 1.0)
			var active: float = clampf(
				(normalized - deadzone) / maxf(1.0 - deadzone, 0.001),
				0.0, 1.0
			)
			if active > 0.0:
				target = angular / speed * (active * max_blur * blur_strength * _fade)

	var weight: float = 1.0 - exp(-SMOOTH_RESPONSE * maxf(delta, 0.0))
	_smooth_dir = _smooth_dir.lerp(target, weight)
	if _smooth_dir.length_squared() < UNIFORM_EPSILON:
		_smooth_dir = Vector2.ZERO

	var max_len: float = maxf(max_blur * blur_strength, 0.0000001)
	var show_at: float = maxf(max_len * deadzone, 0.0000001)
	var hide_at: float = show_at * 0.6
	var smoothed_len: float = _smooth_dir.length()

	if _layer_visible:
		if smoothed_len <= hide_at:
			_smooth_dir = Vector2.ZERO
			_set_layer_visible(false)
			_set_uniform(Vector2.ZERO)
			return
	else:
		if smoothed_len < show_at:
			_set_uniform(Vector2.ZERO)
			return
		_set_layer_visible(true)

	_set_uniform(_smooth_dir)


func _is_blocked() -> bool:
	if not enabled or blur_strength <= 0.0 or max_blur <= 0.0:
		return true
	if _player == null:
		return true

	var tree := get_tree()
	if tree == null or tree.paused:
		return true

	if bool(_player.get("_control_locked")):
		return true
	if bool(_player.get("_ritual_locked")):
		return true
	if bool(_player.get("_death_active")):
		return true
	if bool(_player.get("_mary_ui_open")):
		return true

	var scene := tree.current_scene
	if scene:
		var scene_id := (scene.scene_file_path + " " + scene.name).to_lower()
		if "ending" in scene_id:
			return true

	if _camera == null or not is_instance_valid(_camera):
		return true
	if _pivot == null or not is_instance_valid(_pivot):
		return true
	if _camera.get_parent() != _pivot:
		return true

	return false


func _set_layer_visible(value: bool) -> void:
	if _layer_visible == value:
		return
	_layer_visible = value
	if _layer:
		_layer.visible = value


func _set_uniform(value: Vector2) -> void:
	if _material == null:
		return
	if value.distance_squared_to(_applied_dir) <= UNIFORM_EPSILON:
		return
	_material.set_shader_parameter("blur_dir", value)
	_applied_dir = value
