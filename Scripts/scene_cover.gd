extends CanvasLayer

## Full-screen black cover parented to the tree root so it survives scene
## changes. Create one, add it to the root, then call run_transition().
## Reusable for any scene change that must never show a flash.

signal fade_started

const FADE_TIME := 0.5

static var _active
static var _fade_started := false

var _rect: ColorRect


func _ready() -> void:
	layer = 200
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade_started = false
	_rect = ColorRect.new()
	_rect.name = "Cover"
	_rect.color = Color(0, 0, 0, 1)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_active = self


func _exit_tree() -> void:
	if _active == self:
		_active = null


static func is_covering() -> bool:
	return _active != null and is_instance_valid(_active)


# Returns the cover's fade signal, or an empty Signal when there is no cover
# or the fade already started (so callers can never wait forever).
static func wait_for_fade() -> Signal:
	if is_covering() and not _fade_started:
		return _active.fade_started
	return Signal()


# Awaits the threaded load if one was requested, swaps the scene, then fades
# the cover out once the new scene has rendered.
func run_transition(scene_path: String) -> void:
	var packed: PackedScene = await _wait_for_load(scene_path)
	if packed:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(scene_path)

	# Let the engine swap scenes and run the new scene's _ready.
	await get_tree().process_frame
	var scene := get_tree().current_scene
	await get_tree().process_frame
	await get_tree().process_frame
	# One extra frame when the new scene has its own intro fade or FX layer.
	if scene and (scene.has_node("WorldFX") or scene.get_node_or_null("Intro") != null):
		await get_tree().process_frame

	await fade_out_and_free()


func _wait_for_load(scene_path: String) -> PackedScene:
	var status := ResourceLoader.load_threaded_get_status(scene_path)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		status = ResourceLoader.load_threaded_get_status(scene_path)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		return ResourceLoader.load_threaded_get(scene_path) as PackedScene
	return null


func fade_out_and_free() -> void:
	_fade_started = true
	fade_started.emit()
	if _rect:
		var tw := create_tween()
		tw.tween_property(_rect, "color:a", 0.0, FADE_TIME) \
			.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		await tw.finished
	queue_free()
