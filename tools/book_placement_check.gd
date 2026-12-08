extends SceneTree

## Headless fairness check for book placement (read-only; no game file changes).
## Run: godot --headless --script tools/book_placement_check.gd
##
## NEW selection is the real maze_generator._select_book_cells(). OLD is the
## previous farthest-point sampling, reimplemented here as the baseline.

const MazeGen := preload("res://Scripts/maze_generator.gd")
const AltarScene := preload("res://Scenes/altar.tscn")

const N := 2000
const BOOKS := 6
const GRID := 15
const CELL_METERS := 4.5
const WALK_SPEED := 2.9
const MIN_DIST := 3   # world.tscn override of book_min_graph_dist
const MAX_DIST := 18 # maze_generator.gd default of book_max_graph_dist

var _old_start_last: Array[float] = []
var _new_start_last: Array[float] = []
var _old_farthest: Array[float] = []
var _new_farthest: Array[float] = []
var _old_nearest: Array[float] = []
var _new_nearest: Array[float] = []
var _old_tour: Array[float] = []
var _new_tour: Array[float] = []
var _old_dead_end := 0
var _new_dead_end := 0

var _unreachable: Array[int] = []
var _min_violations: Array[int] = []
var _overlap_violations: Array[int] = []
var _relaxed_min := 0
var _relaxed_max := 0
var _too_few: Array[int] = []
var _book_replay_matches := 0


func _initialize() -> void:
	for i in N:
		var gen = _make_gen(i)
		var new_books: Array[Vector2i] = gen._select_book_cells()
		var old_books := _old_book_cells(gen)

		if new_books.size() < BOOKS:
			_too_few.append(i)
		else:
			_check_hard(gen, i, new_books)
			_collect_metrics(gen, new_books, _new_start_last, _new_farthest,
				_new_nearest, _new_tour)
			if gen._is_dead_end_cell(new_books[BOOKS - 1]):
				_new_dead_end += 1

			# The selector calls rng.randomize(), so a replay only proves the
			# limitation; counted to report it with numbers.
			var replay: Array[Vector2i] = gen._select_book_cells()
			if replay == new_books:
				_book_replay_matches += 1

		if old_books.size() == BOOKS:
			_collect_metrics(gen, old_books, _old_start_last, _old_farthest,
				_old_nearest, _old_tour)
			if gen._is_dead_end_cell(old_books[BOOKS - 1]):
				_old_dead_end += 1

		gen.free()

	_print_report()
	quit(0)


# Drives the real generator without a scene: only the maze data is needed.
func _make_gen(seed_value: int):
	seed(seed_value)
	var gen = MazeGen.new()
	gen.grid_width = GRID
	gen.grid_height = GRID
	gen.cell_size = CELL_METERS
	gen.bone_count = BOOKS
	gen.book_min_graph_dist = MIN_DIST
	gen.book_max_graph_dist = MAX_DIST
	gen.altar_scene = AltarScene
	gen._generate_maze_data()
	gen._post_process()
	return gen


# Baseline: the pre-fix farthest-point sampling (kept from git history).
func _old_book_cells(gen) -> Array[Vector2i]:
	var dist_from_spawn = _dist_from(gen, gen._spawn_cell)
	var candidates: Array[Vector2i] = []
	for y in range(GRID):
		for x in range(GRID):
			var cell := Vector2i(x, y)
			if dist_from_spawn[y][x] < 0:
				continue
			if cell != gen._spawn_cell:
				candidates.append(cell)

	var selected: Array[Vector2i] = []
	var seeds: Array[Vector2i] = [gen._spawn_cell]
	for i in BOOKS:
		if candidates.is_empty():
			break
		var best: Vector2i = gen._farthest_cell_from_set(candidates, seeds)
		selected.append(best)
		seeds.append(best)
		candidates.erase(best)
	return selected


func _check_hard(gen, seed_value: int, books: Array[Vector2i]) -> void:
	var from_start = _dist_from(gen, gen._spawn_cell)
	var reachable := true
	for book in books:
		if from_start[book.y][book.x] < 0:
			reachable = false
	if not reachable:
		_unreachable.append(seed_value)

	var min_pair := 1000000
	for a in books.size():
		for b in range(a + 1, books.size()):
			min_pair = mini(min_pair, gen.graph_distance_between(books[a], books[b]))
	if min_pair < MIN_DIST:
		_min_violations.append(seed_value)
		_relaxed_min += 1

	# Anchor rule: every book after the first within MAX_DIST of another book
	# or the start. Violations mean a later relaxation step was used.
	for i in range(1, books.size()):
		var best: int = from_start[books[i].y][books[i].x]
		for j in books.size():
			if i == j:
				continue
			best = mini(best, gen.graph_distance_between(books[i], books[j]))
		if best > MAX_DIST:
			_relaxed_max += 1
			break

	# Altar and notes are placed after books and skip book cells; use the real
	# placement code to prove there is no overlap.
	gen._book_cells = books
	gen._spawn_altar()
	var notes: Array[Vector2i] = gen._select_note_cells()
	var overlap := false
	for book in books:
		if book == gen._spawn_cell or book == gen._altar_cell or notes.has(book):
			overlap = true
	if overlap:
		_overlap_violations.append(seed_value)


func _collect_metrics(gen, books: Array[Vector2i], start_last: Array[float],
		farthest: Array[float], nearest: Array[float], tour: Array[float]) -> void:
	var from_start = _dist_from(gen, gen._spawn_cell)
	var last := books[books.size() - 1]
	start_last.append(float(from_start[last.y][last.x]))
	var far := 0
	for book in books:
		far = maxi(far, from_start[book.y][book.x])
	farthest.append(float(far))

	var from_last = _dist_from(gen, last)
	var near := 1000000
	for i in books.size() - 1:
		near = mini(near, from_last[books[i].y][books[i].x])
	nearest.append(float(near))

	tour.append(_tour_length(gen, books) * CELL_METERS)


# Greedy nearest-neighbour collection tour: start, then all books.
func _tour_length(gen, books: Array[Vector2i]) -> int:
	var remaining := books.duplicate()
	var current: Vector2i = gen._spawn_cell
	var total := 0
	while not remaining.is_empty():
		var dists = _dist_from(gen, current)
		var best_i := 0
		var best_d := 1000000
		for i in remaining.size():
			var d: int = dists[remaining[i].y][remaining[i].x]
			if d >= 0 and d < best_d:
				best_d = d
				best_i = i
		total += best_d
		current = remaining[best_i]
		remaining.remove_at(best_i)
	return total


func _dist_from(gen, cell: Vector2i) -> Array:
	var seeds: Array[Vector2i] = [cell]
	return gen._multi_source_bfs(seeds)


func _stats(values: Array[float]) -> String:
	values.sort()
	var count := values.size()
	if count == 0:
		return "   -      -     -     -"
	var total := 0.0
	for v in values:
		total += v
	var p95_index := clampi(int(ceil(count * 0.95)) - 1, 0, count - 1)
	return "%4d %6.1f %5d %5d" % [int(values[0]), total / count,
		int(values[p95_index]), int(values[count - 1])]


func _print_report() -> void:
	print("BOOK PLACEMENT FAIRNESS (N=%d, 15x15, cell=%.1fm, min=%d, max=%d)" % [
		N, CELL_METERS, MIN_DIST, MAX_DIST])
	print("metric (cells)              OLD min  avg  p95  max    NEW min  avg  p95  max")
	print("start -> 6th book          %s   %s" % [_stats(_old_start_last), _stats(_new_start_last)])
	print("start -> farthest book     %s   %s" % [_stats(_old_farthest), _stats(_new_farthest)])
	print("6th -> nearest book        %s   %s" % [_stats(_old_nearest), _stats(_new_nearest)])
	print("greedy tour (m)            %s   %s" % [_stats(_old_tour), _stats(_new_tour)])
	var old_time: Array[float] = []
	for v in _old_tour:
		old_time.append(v / WALK_SPEED)
	var new_time: Array[float] = []
	for v in _new_tour:
		new_time.append(v / WALK_SPEED)
	print("estimated walk time (s)    %s   %s" % [_stats(old_time), _stats(new_time)])
	print("6th book in a dead end     OLD %.1f%%   NEW %.1f%%" % [
		100.0 * _old_dead_end / maxi(_old_tour.size(), 1),
		100.0 * _new_dead_end / maxi(_new_tour.size(), 1)])
	print("hard checks: unreachable=%d min_dist=%d overlap=%d too_few=%d" % [
		_unreachable.size(), _min_violations.size(), _overlap_violations.size(), _too_few.size()])
	print("relaxed seeds observed: min-step=%d max-step=%d (real selector does not expose its step)" % [
		_relaxed_min, _relaxed_max])
	print("determinism: book replay identical %d/%d - _select_book_cells() calls rng.randomize()" % [
		_book_replay_matches, N])
	var old_worst := _max_of(_old_tour) / WALK_SPEED
	var new_worst := _max_of(_new_tour) / WALK_SPEED
	print("worst-case tour time: OLD %.1fs NEW %.1fs (%s by %.1fs)" % [
		old_worst, new_worst, "LOWER" if new_worst < old_worst else "HIGHER",
		absf(old_worst - new_worst)])
	var clean := _unreachable.is_empty() and _min_violations.is_empty() \
		and _overlap_violations.is_empty() and _too_few.is_empty()
	if clean:
		print("PASS")
	else:
		print("FAIL first seeds: unreachable=%s min=%s overlap=%s too_few=%s" % [
			_unreachable.slice(0, 5), _min_violations.slice(0, 5),
			_overlap_violations.slice(0, 5), _too_few.slice(0, 5)])


func _max_of(values: Array[float]) -> float:
	var best := 0.0
	for v in values:
		best = maxf(best, v)
	return best
