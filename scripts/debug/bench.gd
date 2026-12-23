extends SceneTree
## Performance check: a 4-player match with P1 and P2 mashing random buttons for 16 seconds. Run (not headless) with:
##   godot --path . --disable-vsync --fixed-fps 60 --resolution 1280x800 --script res://scripts/debug/bench.gd -- --level <id> [stress]
## `stress` smashes every prop each second and keeps ~14 weapons and a stream of hit effects around (the "lots of
## stuff flying around" moment). Prints the frame times (with --fixed-fps 60 the wall time per frame is the real
## cost of a frame), the draw calls, and then the draw calls each of the level's canvas items is responsible for
## (hiding them one by one), which is where to look when a stage gets slow.
## With --disable-vsync the frame time is what the game could do, not the monitor's rate. "render cpu / gpu" is what the renderer reports for the root viewport and the
## fighters' viewports together. `noprobe` skips the (slow) per-item list.
## Measure the whole process's CPU time with `/usr/bin/time -p` around it: that is the closest stand-in on a
## Mac for the Steam Deck's slower CPU.

const DURATION := 16.0
const WARMUP := 2.0

var _scene: Node
var _t := 0.0
var _last := 0
var _frames: Array[float] = []
var _rng := RandomNumberGenerator.new()
var _held := {}
var _stress := false
var _vfx: GDScript
var _items: Array = []
var _item_i := -1
var _item_wait := 0
var _base_calls := 0.0
var _item_calls := {}
var _reported := false
var _calls: Array[float] = []
var _render_cpu: Array[float] = []
var _render_gpu: Array[float] = []


func _initialize() -> void:
	_rng.seed = 7
	seed(7)
	_vfx = load("res://scripts/vfx/vfx.gd")
	_stress = "stress" in OS.get_cmdline_user_args()
	var picks := {}
	var ids := ["kai", "chris", "philas", "snowball"]
	for i in 4:
		picks[i] = load("res://data/fighters/%s.tres" % ids[i])
	root.get_node("Game").picks = picks
	_scene = load("res://scenes/levels/test_arena.tscn").instantiate()
	root.add_child.call_deferred(_scene)


func _process(delta: float) -> bool:
	_t += delta
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:   # the saved settings turn it back on
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _t > WARMUP + DURATION:
		if not _reported:
			_reported = true
			_report()
		return true if "noprobe" in OS.get_cmdline_user_args() else _probe_items()
	var now := Time.get_ticks_usec()
	if _t > WARMUP and _last != 0:
		_frames.append((now - _last) / 1000.0)
		_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_measure()
	_last = now
	_mash()
	if _stress and _scene.get("level"):
		_make_a_mess(delta)
	return false


func _measure() -> void:
	var cpu := RenderingServer.get_frame_setup_time_cpu()
	var gpu := 0.0
	var views: Array = [root] + root.find_children("*", "SubViewport", true, false)
	for v: Viewport in views:
		var rid := v.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	_render_cpu.append(cpu)
	_render_gpu.append(gpu)


func _stats(values: Array[float]) -> String:
	var sorted := values.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in sorted:
		sum += v
	return "avg %.2f  p95 %.2f  p99 %.2f" % [sum / sorted.size(), sorted[int(sorted.size() * 0.95)],
			sorted[int(sorted.size() * 0.99)]]


func _mash() -> void:
	for p in [1, 2]:
		for a in ["left", "right", "jump", "attack", "kick", "special"]:
			var action := "p%d_%s" % [p, a]
			if _rng.randf() < 0.04:
				_held[action] = not _held.get(action, false)
				if _held[action]:
					Input.action_press(action)
				else:
					Input.action_release(action)


func _make_a_mess(delta: float) -> void:
	var args := OS.get_cmdline_user_args()
	if fmod(_t, 1.0) < delta:
		for prop in _scene.level.props if not "noprops" in args else []:
			prop.damage(999.0, Vector2.RIGHT)
		for i in 3 if not "noweapons" in args else 0:
			_scene.spawn_weapon(_scene.WEAPON_TYPES.pick_random(), Vector2(randf_range(-200, 200), -200))
		var weapons := get_nodes_in_group("weapons")
		while weapons.size() > 14:
			weapons.pop_front().queue_free()
	if fmod(_t, 0.25) < delta and not "novfx" in args:
		_vfx.burst(_scene, Vector2(randf_range(-150, 150), randf_range(0, 100)), Color.ORANGE, 3.0)
		_vfx.comic_word(_scene, Vector2(randf_range(-150, 150), 50), "", Color.YELLOW, true)
		_vfx.smoke(_scene, Vector2(randf_range(-150, 150), 80), 8)


func _report() -> void:
	var sorted := _frames.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in sorted:
		sum += v
	var n := sorted.size()
	print("BENCH %d frames: avg %.2f ms  p50 %.2f  p95 %.2f  p99 %.2f  max %.2f" % [n, sum / n, sorted[n / 2],
			sorted[int(n * 0.95)], sorted[int(n * 0.99)], sorted[-1]])
	print("render cpu ms: ", _stats(_render_cpu))
	print("render gpu ms: ", _stats(_render_gpu))
	var calls := 0.0
	for c in _calls:
		calls += c
	_calls.sort()
	print("draw calls: avg %d  max %d" % [calls / _calls.size(), _calls[-1]])


## Hides the level's canvas items one at a time (a few frames each) and lists the draw calls each one costs.
func _probe_items() -> bool:
	_item_wait += 1
	if _item_wait < 4:
		return false
	_item_wait = 0
	var calls := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	if _item_i == -1:
		_items = _scene.level.find_children("*", "CanvasItem", true, false).filter(
				func(c: CanvasItem) -> bool: return c.visible)
		_item_i = 0
		return false
	if _item_i == 0:
		_base_calls = calls
	else:
		var c = _items[_item_i - 1]
		if is_instance_valid(c):
			c.visible = true
			var parent: Node = c.get_parent()
			var script: Script = parent.get_script() if parent else null
			var desc := "%s %s/%s (%s)" % [c.get_class(), parent.name, c.name,
					script.resource_path.get_file() if script else ""]
			_item_calls[desc] = _base_calls - calls
	if _item_i >= _items.size():
		var keys := _item_calls.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return _item_calls[a] > _item_calls[b])
		print("Draw calls per level canvas item (of %d):" % _base_calls)
		for k in keys.slice(0, 15):
			print("  %5d %s" % [_item_calls[k], k])
		return true
	var next = _items[_item_i]
	if is_instance_valid(next):
		next.visible = false
	_item_i += 1
	return false
