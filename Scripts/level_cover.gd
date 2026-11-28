extends CanvasLayer

# Black cover shown over world.tscn while the maze is generated and the
# monster navigation is wired. It lives above everything else and keeps
# processing even if the tree is paused, so the first visible frame is never
# a half-built maze.
signal cover_finished

var finished := false

var _rect: ColorRect


func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	add_to_group("level_cover")

	_rect = ColorRect.new()
	_rect.name = "Cover"
	_rect.color = Color(0, 0, 0, 1)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func fade_out(duration: float) -> void:
	if _rect == null:
		_finish_cover()
		return

	var tw := create_tween()
	tw.tween_property(_rect, "color:a", 0.0, duration) \
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	await tw.finished

	_finish_cover()


func _finish_cover() -> void:
	finished = true
	# Game systems (intro_controller) wait for this group flag instead of
	# depending on node lifetime ordering.
	add_to_group("level_cover_done")
	cover_finished.emit()
	queue_free()
