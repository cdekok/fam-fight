class_name Replay
extends CanvasLayer
## The replay of the hit that decided the round, acted out again by the fighters themselves.
## While a round is on, record() notes down where everything is, RATE times a second: the body parts, the 3D puppets with
## their faces (Puppet3D.snapshot), the weapons, and the effects that start. play() then holds the game still, puts it
## all back and moves it from pose to pose, slower around the hit, with the camera close up. As it is the real scene that
## gets drawn, it is as sharp as the fight, and the recording costs next to nothing on the graphics card.
## Things that are gone by then (a crate that blew up) are only in it if they were let go with Replay.retire().
## Of the stage it records what physics moves, whatever is in the group "replayed", and everything with these two methods
## (the rides and the props): replay_state() returns what it takes to draw it, show_replay(state) draws that.

signal began
signal ended
signal hit_shown(at: Vector2)

const RATE := 30.0            # poses per second of game time
const KEEP := 3.2             # seconds that are kept
const OLDEST_HIT := 2.4       # somebody who flies off longer than this after a hit just walked off
const BEFORE := 0.6           # game seconds to show before the hit
const AFTER := 0.4            # ... and after it
const SPEED := 0.9            # playback speed
const SLOW_SPEED := 0.35      # ... around the hit
const SLOW_BEFORE := 0.12
const SLOW_AFTER := 0.22
const LONGEST_FLIGHT := 0.9   # real seconds for what comes after that: a long flight is sped up
const TOGETHER := 170.0       # attacker and victim closer than this are both kept in view
const FADE_TIME := 0.15
const BAR := 26.0             # the black bars, like a film
const VIEW := Vector2(640, 360)

static var _live: Replay      # the one that is recording, for retire()

var playing := false
var focus := Vector2.ZERO     # where the camera should look
var zoom := 2.0

var _arena: Node2D
var _level: Node2D
var _recording := false
var _time := 0.0              # game time, so hit-stop and slow-mo don't fill up the recording
var _since := 0.0
var _shots: Array[Dictionary] = []     # oldest first: {time, actors: instance id -> _note_actor()}
var _lists := {}                       # instance id -> [child count, the nodes to record]
var _hits := {}                        # fighter id -> [game time, attacker] of the last hit they took
var _kept: Array[Array] = []           # retired nodes: [node, game time]
var _fresh: Array[Vfx] = []            # effects that started this frame
var _effects: Array[Dictionary] = []   # {time, transform, z, filter, vars}
var _effect_vars: Array[String] = []

var _head := 0.0                       # the game time that is showing
var _hit_time := 0.0
var _open := 0.0
var _title := ""
var _color := Color.WHITE
var _held := {}                        # node -> its process mode from before
var _panel: Control


func _init(arena: Node2D, level: Node2D) -> void:
	_arena = arena
	_level = level
	layer = 1                  # like Cinema, which comes after it in the tree
	process_priority = 100     # after everything has moved


func _ready() -> void:
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.size = VIEW
	_panel.visible = false
	_panel.draw.connect(_draw_panel)
	add_child(_panel)
	for property in (Vfx as GDScript).get_script_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			_effect_vars.append(property.name)
	_arena.child_entered_tree.connect(func(node: Node) -> void:
		if _recording and node is Vfx:
			_fresh.append(node))


func _exit_tree() -> void:
	if _live == self:
		_live = null
	if playing:   # quit from the pause menu
		PhysicsServer2D.set_active(true)
		Engine.time_scale = 1.0
	_free_kept(INF)


## A new round: forget the last one and record again. (The headless sims have nobody to show it to.)
func start() -> void:
	_forget()
	_recording = DisplayServer.get_name() != "headless"
	_live = self if _recording else null


func _forget() -> void:
	_recording = false
	_live = null
	_shots.clear()
	_lists.clear()
	_hits.clear()
	_effects.clear()
	_fresh.clear()
	_free_kept(INF)


## Use this in place of queue_free() for a thing worth seeing again: it leaves the arena, but waits a while in case a
## replay needs it.
static func retire(node: Node) -> void:
	if _live == null or not node.is_inside_tree() or node.get_parent() != _live._arena:
		node.queue_free()
	elif not node.has_meta("retired"):
		node.set_meta("retired", true)
		_live._kept.append([node, _live._time])
		_live._arena.remove_child.call_deferred(node)


func _free_kept(before: float) -> void:
	while not _kept.is_empty() and _kept[0][1] < before:
		var node: Variant = _kept.pop_front()[0]
		if is_instance_valid(node):
			node.queue_free()


func note_hit(victim: Fighter, attacker: Fighter) -> void:
	if _recording:
		_hits[victim.get_instance_id()] = [_time, attacker]


# --- Recording --------------------------------------------------------------

func _process(delta: float) -> void:
	if not _recording:
		return
	_time += delta
	_since += delta
	for fx in _fresh:
		if is_instance_valid(fx) and not fx.is_queued_for_deletion():
			_note_effect(fx)
	_fresh.clear()
	if _since >= 0.95 / RATE:
		_since = 0.0
		_note()


func _note() -> void:
	var actors := {}
	for node in _arena.get_children():
		if node is Node2D and node is not Vfx and node is not Camera2D and not node.is_queued_for_deletion():
			actors[node.get_instance_id()] = _note_actor(node)
	_shots.append({"time": _time, "actors": actors})
	while _shots[0].time < _time - KEEP:
		_shots.pop_front()
	while not _effects.is_empty() and _effects[0].time < _time - KEEP:
		_effects.pop_front()
	_free_kept(_time - KEEP)


## [the nodes, their transforms, whether they show, extras: node index -> what else it needs]
func _note_actor(actor: Node2D) -> Array:
	var id := actor.get_instance_id()
	var known: Array = _lists.get(id, [-1, []])
	# (Snowball gets a whole new body when she turns into the tiger and back, with as many parts as the old one.)
	if known[0] != actor.get_child_count() or not known[1].all(func(n: Variant) -> bool: return is_instance_valid(n)):
		var found: Array[Node2D] = []
		if actor == _level:
			_find_movers(actor, found)
		else:
			_find_nodes(actor, found)
		known = [actor.get_child_count(), found]
		_lists[id] = known
	var nodes: Array[Node2D] = known[1]
	var places: Array[Transform2D] = []
	var shown: Array[bool] = []
	places.resize(nodes.size())
	shown.resize(nodes.size())
	var extras := {}
	for i in nodes.size():
		var node := nodes[i]
		if not is_instance_valid(node):
			continue
		places[i] = node.transform
		shown[i] = node.visible
		if node is Puppet3D:
			extras[i] = (node as Puppet3D).snapshot()
		elif node is SwingTrail and not (node as SwingTrail)._points.is_empty():
			extras[i] = [(node as SwingTrail)._points.duplicate(), (node as SwingTrail)._ages.duplicate()]
		elif node.has_method("replay_state"):
			extras[i] = node.call("replay_state")
	return [nodes, places, shown, extras]


func _find_nodes(node: Node, into: Array[Node2D]) -> void:
	if node is CollisionShape2D or node is Area2D or node is Joint2D or node is RayCast2D:
		return
	if node is Node2D:
		into.append(node)
	if node is Puppet3D:
		return   # it looks after its own insides
	for child in node.get_children():
		_find_nodes(child, into)


## In a stage only what moves about or can be smashed: the rest would be hundreds of nodes standing still.
func _find_movers(node: Node, into: Array[Node2D]) -> void:
	for child in node.get_children():
		if child is RigidBody2D or child is AnimatableBody2D or child.has_method("replay_state") or child.is_in_group("replayed"):
			into.append(child)
		else:
			_find_movers(child, into)


func _note_effect(fx: Vfx) -> void:
	var vars := {}
	for key in _effect_vars:
		var value: Variant = fx.get(key)
		vars[key] = value.duplicate(true) if value is Array else value
	_effects.append({"time": _time, "transform": fx.transform, "z": fx.z_index, "filter": fx.texture_filter, "vars": vars})


# --- Playing ----------------------------------------------------------------

## Shows how `loser` was knocked out, and returns when it is over (at once if there is nothing to show). `out`: the
## now() of the knockout. `flew`: they went off the screen, so it follows their flight from the hit that sent them.
func play(loser: Fighter, out: float, flew: bool, title: String, color: Color) -> void:
	if not _recording or loser == null or _shots.is_empty():
		_forget()
		return
	# Let the fall after the knockout be recorded too.
	while _time < out + (0.1 if flew else AFTER):
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_note()
	_recording = false
	_live = null
	var hit: Array = _hits.get(loser.get_instance_id(), [out, null])
	_hit_time = hit[0] if out - hit[0] < OLDEST_HIT else out
	var attacker: Fighter = hit[1] if is_instance_valid(hit[1]) and hit[1] != loser else null
	_head = maxf(_hit_time - BEFORE, _shots[0].time)
	_title = title
	_color = color
	_open = 0.0
	zoom = 1.6 if flew else 2.2
	_hold()
	_show(_head)
	_look_at(loser, attacker)
	_panel.visible = true
	began.emit()
	await _run(loser, attacker, minf(_shots[-1].time, out + (0.1 if flew else AFTER)))
	if not is_inside_tree():
		return
	# Everything back to exactly how it was (_note() was called just before it started).
	for node: Variant in _held:
		if is_instance_valid(node):
			var now_: Array = _shots[-1].actors.get(node.get_instance_id(), [])
			if not now_.is_empty():
				_show_actor(now_, now_, 1.0)
	_let_go()
	_panel.visible = false
	ended.emit()
	_forget()


func _run(loser: Fighter, attacker: Fighter, to: float) -> void:
	var slow_to := _hit_time + SLOW_AFTER
	var rest_speed := maxf(SPEED, (to - slow_to) / LONGEST_FLIGHT)
	var next := 0
	while next < _effects.size() and _effects[next].time < _head:
		next += 1
	var last := Time.get_ticks_usec()
	var struck := false
	while _head < to:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		var now := Time.get_ticks_usec()
		var real := minf((now - last) / 1000000.0, 0.05)
		last = now
		if get_tree().paused:
			continue
		PhysicsServer2D.set_active(false)   # (closing the pause menu turns it on)
		var speed := SPEED if _head < _hit_time - SLOW_BEFORE else (SLOW_SPEED if _head < slow_to else rest_speed)
		Engine.time_scale = speed           # for the effects, which run by themselves
		_head = minf(_head + real * speed, to)
		_open = minf(_open + real / FADE_TIME, 1.0)
		_show(_head)
		_look_at(loser, attacker)
		while next < _effects.size() and _effects[next].time <= _head:
			_play_effect(_effects[next])
			next += 1
		if not struck and _head >= _hit_time:
			struck = true
			hit_shown.emit(loser.torso.global_position)
		_panel.queue_redraw()


## Stops the fight: nothing in it runs or falls until _let_go(). The effects still on the screen go.
func _hold() -> void:
	playing = true
	PhysicsServer2D.set_active(false)
	for kept in _kept:
		var node: Node = kept[0]
		if is_instance_valid(node) and node.get_parent() == null:
			_arena.add_child(node)
	for node in _arena.get_children():
		if node is CanvasLayer or node is Camera2D:
			continue
		if node is Vfx:
			node.queue_free()
			continue
		# A disabled body normally leaves the physics space, which would undo the ragdolls' joints.
		for body: CollisionObject2D in node.find_children("*", "CollisionObject2D", true, false):
			body.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
		if node is CollisionObject2D:
			node.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
		_held[node] = node.process_mode
		node.process_mode = Node.PROCESS_MODE_DISABLED


func _let_go() -> void:
	for kept in _kept:
		if is_instance_valid(kept[0]):
			_held.erase(kept[0])
			kept[0].queue_free()
	_kept.clear()
	for node: Variant in _held:
		if is_instance_valid(node):
			node.process_mode = _held[node]
	_held.clear()
	Engine.time_scale = 1.0
	PhysicsServer2D.set_active(true)
	playing = false


## Puts everything where it was at `time`.
func _show(time: float) -> void:
	var i := 1
	while i < _shots.size() - 1 and _shots[i].time < time:
		i += 1
	i = mini(i, _shots.size() - 1)
	var a := _shots[maxi(i - 1, 0)]
	var b := _shots[i]
	var k := clampf((time - a.time) / maxf(b.time - a.time, 0.001), 0.0, 1.0)
	for node: Variant in _held:
		if not is_instance_valid(node) or node is not Node2D:
			continue
		var id: int = node.get_instance_id()
		var from: Array = a.actors.get(id, [])
		if from.is_empty():   # it wasn't there yet, or not any more
			node.visible = false
			continue
		var to: Array = b.actors.get(id, from)
		_show_actor(from, to if to[0] == from[0] else from, k)


func _show_actor(a: Array, b: Array, k: float) -> void:
	var nodes: Array[Node2D] = a[0]
	for i in nodes.size():
		var node := nodes[i]
		if not is_instance_valid(node):
			continue
		node.visible = a[2][i]
		var at := _between(a[1][i], b[1][i], k)
		if node.transform != at:
			node.transform = at
		if node is Puppet3D:
			(node as Puppet3D).show_pose(a[3][i], b[3].get(i, a[3][i]), k)
		elif node is SwingTrail:
			var trail := node as SwingTrail
			var ribbon: Array = a[3].get(i, [])
			if not ribbon.is_empty() or not trail._points.is_empty():
				trail._points.assign(ribbon[0] if ribbon else [])
				trail._ages.assign(ribbon[1] if ribbon else [])
				trail.queue_redraw()
		elif a[3].has(i):
			node.call("show_replay", a[3][i])


## Turning round and jumps from one place to another are not smoothed out.
static func _between(a: Transform2D, b: Transform2D, k: float) -> Transform2D:
	if a == b:
		return a
	if a.x.dot(b.x) < 0.0 or a.determinant() * b.determinant() < 0.0 or a.origin.distance_squared_to(b.origin) > 14400.0:
		return a if k < 0.5 else b
	return Transform2D(a.x.lerp(b.x, k), a.y.lerp(b.y, k), a.origin.lerp(b.origin, k))


func _play_effect(effect: Dictionary) -> void:
	var fx := Vfx.new()
	for key: String in effect.vars:
		var value: Variant = effect.vars[key]
		if value is Object and not is_instance_valid(value):
			continue
		fx.set(key, value)
	fx.transform = effect.transform
	fx.z_index = effect.z
	fx.texture_filter = effect.filter
	_arena.add_child(fx)


func _look_at(loser: Fighter, attacker: Fighter) -> void:
	focus = loser.torso.global_position
	if attacker and attacker.torso.global_position.distance_to(focus) < TOGETHER:
		focus = (focus + attacker.torso.global_position) / 2.0


func now() -> float:
	return _time


func _draw_panel() -> void:
	if _open < 1.0:
		_panel.draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0, 0, 0, 1.0 - _open))   # a cut through black
	_panel.draw_rect(Rect2(0, 0, VIEW.x, BAR), Color.BLACK)
	_panel.draw_rect(Rect2(0, VIEW.y - BAR, VIEW.x, BAR), Color.BLACK)
	var font := SuburbArt.heading_font()
	var width := font.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var tag := Rect2(Vector2(22, BAR + 10), Vector2(width + 38, 26))
	_panel.draw_rect(tag.grow(2.0), MenuArt.INK)
	_panel.draw_rect(tag, _color.darkened(0.15))
	if fmod(Time.get_ticks_msec() / 1000.0, 0.7) < 0.45:
		_panel.draw_circle(tag.position + Vector2(14, 13), 5.0, Color.WHITE, true, -1.0, true)
	var at := tag.position + Vector2(27, 19.5)
	_panel.draw_string_outline(font, at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, MenuArt.INK)
	_panel.draw_string(font, at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
