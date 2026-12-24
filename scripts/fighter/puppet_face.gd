class_name PuppetFace
extends RefCounted
## The acting in a 3D puppet's face. Puppet3D builds the parts (eyes, lids, brows, jaw, mouth, tongue, cheeks); this
## moves them. An expression is a line in LOOKS, and every number in it is chased by a loose spring, so eyes pop out
## and wobble back, jaws drop and tongues flap. A new hit goes straight to the pose and past it, so the hit-stop holds
## on the worst of it.
##
## The fighter only says roughly how it feels (Fighter._face: "hurt", "wince", "launch"...). Which face that becomes
## depends on where the hit landed, and is never the same one twice running (HIT_LOOKS).

## Per eye ("far" and "near" the camera; "eyes" sets both): h, w the size; pop: how far it bulges out; pupil: its size;
## lid: how far the upper lid is down; up, out: where it looks (out: away from the nose); lift, tilt: the brow (tilt +:
## angry, - : worried); mark: drawn instead of the eye: "-" shut, ">" squeezed shut, "x" knocked out, "@" a swirl.
const EYE := {"h": 1.0, "w": 1.0, "pop": 0.0, "pupil": 1.0, "lid": 0.0, "up": 0.0, "out": 0.0, "lift": 0.0,
	"tilt": 0.0, "mark": ""}
## The rest: mouth ("smile", "wave", "open", "grit"), its half height mh and half width mw, mz: slid to the side, roll:
## crooked; jaw: how far it drops; tongue: how far it hangs out; cheek: puffed up; teeth, tears; gap: a missing tooth;
## quake: everything trembling.
const REST := {"mouth": "smile", "mh": 1.0, "mw": 1.0, "mz": 0.0, "roll": 0.0, "jaw": 0.0, "tongue": 0.0, "cheek": 0.0,
	"teeth": false, "tears": false, "gap": false, "quake": 0.0}

const LOOKS := {
	"normal": {},
	"blink": {"eyes": {"mark": "-"}},
	"shout": {"eyes": {"h": 1.05, "w": 1.1, "pupil": 0.8, "lift": 0.1, "tilt": 0.6}, "mouth": "open", "mh": 1.8, "mw": 1.9,
		"jaw": 1.0, "teeth": true},
	"angry": {"eyes": {"h": 0.85, "pupil": 0.8, "lid": 0.3, "lift": -0.4, "tilt": 0.6}, "mouth": "grit", "mh": 0.9},
	# Running for the fun of it.
	"glee": {"eyes": {"h": 1.1, "w": 1.05, "lift": 0.6, "tilt": -0.15}, "mouth": "open", "mh": 1.15, "mw": 1.6, "jaw": 0.4,
		"teeth": true, "cheek": 0.25},
	"puff": {"eyes": {"lift": 0.5, "tilt": -0.4, "lid": 0.15}, "mouth": "open", "mh": 0.6, "mw": 0.7, "cheek": 0.55},
	"smug": {"eyes": {"lid": 0.35, "lift": 0.35, "tilt": 0.05}, "mw": 1.2, "roll": 0.18, "mz": 0.3},

	# "Loser!": one brow up, the tongue out.
	"taunt": {"far": {"lid": 0.45, "lift": -0.1, "tilt": 0.35}, "near": {"h": 1.15, "lid": 0.2, "lift": 1.0, "tilt": 0.1},
		"mouth": "open", "mh": 1.1, "mw": 1.6, "jaw": 0.4, "teeth": true, "tongue": 1.8, "roll": 0.15},
	# Dozing in mid-air.
	"glare": {"far": {"lid": 0.45, "lift": -0.3, "tilt": 0.5}, "near": {"lid": 0.3, "lift": 0.9, "tilt": 0.25}, "mw": 0.8, "mh": 0.5},
	"squint": {"eyes": {"h": 0.8, "lid": 0.5, "lift": -0.4, "tilt": 0.45}, "mouth": "smile", "mw": 0.7, "roll": -0.15},
	"kiss": {"eyes": {"mark": "-", "lift": 0.6, "tilt": -0.2}, "mouth": "open", "mh": 0.55, "mw": 0.45, "cheek": 0.3},
	"wink": {"far": {"h": 1.1, "lift": 0.7}, "near": {"mark": "-", "lift": 0.1}, "mouth": "open", "mh": 1.0, "mw": 1.5, "jaw": 0.3,
		"teeth": true, "cheek": 0.25},
	"nap": {"eyes": {"lid": 0.7, "lift": 0.5, "tilt": -0.1}, "mw": 1.1, "roll": 0.1},
	"yawn": {"eyes": {"mark": "-", "lift": 1.0, "tilt": -0.4}, "mouth": "open", "mh": 2.5, "mw": 1.5, "jaw": 2.2, "teeth": true,
		"tongue": 0.4},

	# --- Hits ---
	# One eye out on a stalk, the other squeezed shut, the mouth knocked round the side.
	"bonk": {"far": {"h": 1.75, "w": 1.6, "pop": 1.5, "pupil": 0.4, "lift": 1.9, "tilt": -0.5}, "near": {"mark": ">", "tilt": 0.6},
		"mouth": "open", "mh": 1.35, "mw": 1.5, "mz": -1.2, "roll": 0.55, "jaw": 0.7, "tongue": 2.6, "cheek": 0.8, "gap": true, "teeth": true},
	# Nobody home: each eye its own way, the tongue out.
	"walleye": {"far": {"h": 1.35, "w": 1.35, "pop": 0.6, "pupil": 0.55, "up": 0.5, "out": 0.5, "lift": 0.6, "tilt": -0.4},
		"near": {"h": 1.75, "w": 1.7, "pop": 1.0, "pupil": 0.5, "up": -0.45, "out": 0.5, "lift": 1.7, "tilt": 0.1},
		"mouth": "wave", "mw": 1.25, "tongue": 3.2, "roll": -0.2},
	# The wind knocked out: cheeks full, eyes on stalks, a tiny "oof".
	"winded": {"eyes": {"h": 1.8, "w": 1.6, "pop": 1.7, "pupil": 0.35, "lift": 1.9, "tilt": -0.55},
		"mouth": "open", "mh": 0.85, "mw": 0.75, "cheek": 1.0, "quake": 0.5},
	# About to be sick.
	"queasy": {"eyes": {"h": 1.3, "w": 1.3, "pop": 0.4, "pupil": 0.5, "lid": 0.4, "up": -0.3, "out": -0.35, "lift": 0.8, "tilt": -0.7},
		"mouth": "wave", "mw": 0.9, "cheek": 1.15, "quake": 0.8},
	# Every tooth on show (but one).
	"teeth": {"eyes": {"mark": ">", "lift": -0.2, "tilt": -0.5}, "mouth": "grit", "mh": 1.9, "mw": 1.25, "jaw": 0.9, "gap": true,
		"tears": true, "quake": 0.7},
	# Bawling.
	"bawl": {"eyes": {"mark": ">", "lift": 0.8, "tilt": -0.7}, "mouth": "open", "mh": 2.6, "mw": 2.1, "jaw": 2.4, "teeth": true,
		"tongue": 1.6, "tears": true, "quake": 0.6},
	# "Who was that?!"
	"yelp": {"eyes": {"h": 1.95, "w": 1.7, "pop": 1.6, "pupil": 0.3, "out": 0.25, "lift": 2.3, "tilt": -0.3},
		"mouth": "open", "mh": 2.1, "mw": 1.0, "jaw": 1.9, "quake": 0.3},
	# Off into the distance: all eyes, jaw and flapping tongue.
	"launch": {"eyes": {"h": 2.05, "w": 1.8, "pop": 1.9, "pupil": 0.32, "lift": 2.6, "tilt": -0.4},
		"mouth": "open", "mh": 2.7, "mw": 1.9, "jaw": 2.6, "teeth": true, "tongue": 3.6, "quake": 0.8},
	"launch2": {"far": {"h": 1.9, "w": 1.8, "pop": 1.7, "pupil": 0.4, "up": 0.4, "out": 0.3, "lift": 2.4, "tilt": -0.5},
		"near": {"mark": ">", "lift": 0.8, "tilt": -0.5}, "mouth": "open", "mh": 2.3, "mw": 2.1, "roll": 0.25, "jaw": 2.2, "gap": true,
		"teeth": true, "tongue": 3.8, "tears": true, "quake": 0.6},
	"dizzy": {"far": {"mark": "@", "h": 1.3, "w": 1.35, "pop": 0.3, "lift": 1.0, "tilt": -0.4},
		"near": {"mark": "@", "h": 1.65, "w": 1.7, "pop": 0.5, "lift": 1.6, "tilt": 0.2}, "mouth": "wave", "mw": 1.2, "tongue": 3.0, "roll": 0.2},
	# Shaking the stars out.
	"groggy": {"far": {"h": 1.2, "lid": 0.75, "pupil": 0.7, "up": -0.2, "lift": 0.2, "tilt": -0.3},
		"near": {"h": 1.35, "w": 1.1, "lid": 0.35, "pupil": 0.7, "lift": 1.1, "tilt": -0.1}, "mouth": "wave", "mw": 1.1, "roll": -0.15},
	"sting_front": {"eyes": {"mark": ">", "lift": 0.5, "tilt": -0.7}, "mouth": "grit", "mh": 1.4, "mw": 1.1, "cheek": 0.5,
		"tears": true, "quake": 0.8},
	"sting_back": {"eyes": {"h": 2.0, "w": 1.75, "pop": 1.8, "pupil": 0.3, "up": 0.3, "lift": 2.5, "tilt": -0.4},
		"mouth": "open", "mh": 2.5, "mw": 1.4, "jaw": 2.3, "tongue": 1.8, "tears": true, "quake": 0.6},
	# Crossed eyes on stalks and a tiny squeal.
	"nutshot": {"eyes": {"h": 1.8, "w": 1.6, "pop": 1.9, "pupil": 0.4, "up": 0.15, "out": -0.6, "lift": 2.2, "tilt": -0.8},
		"mouth": "open", "mh": 0.8, "mw": 0.55, "cheek": 1.15, "tears": true, "quake": 1.0},
	"twang": {"eyes": {"h": 1.7, "w": 1.6, "pop": 1.0, "pupil": 0.4, "lift": 1.6, "tilt": -0.2}, "mouth": "grit", "mh": 1.3, "mw": 1.1,
		"quake": 1.6},
	"ko": {"far": {"mark": "x", "h": 1.2, "w": 1.2, "lift": 0.3, "tilt": -0.4}, "near": {"mark": "x", "h": 1.45, "w": 1.45, "lift": 1.0, "tilt": -0.2},
		"mouth": "open", "mh": 0.9, "mw": 1.4, "roll": 0.25, "jaw": 0.6, "tongue": 4.0, "gap": true, "teeth": true},
}

## What a hit there can look like: [on their feet, knocked down].
const HIT_LOOKS := {
	"head": [["bonk", "walleye", "teeth"], ["bonk", "walleye", "bawl"]],
	"gut": [["winded", "queasy"], ["winded", "queasy", "bawl"]],
	"back": [["yelp", "teeth"], ["yelp", "bawl"]],
	"leg": [["teeth", "bawl"], ["bawl", "teeth"]],
	"balance": [["yelp"], ["yelp"]],
}
const LAUNCHES := ["launch", "launch2"]
## The face of somebody running, where it isn't just the usual one.
const RUN_LOOKS := {"kai": "angry", "ivar": "glee", "janna": "glee", "jan": "puff", "grandma": "puff", "chris": "smug", "philas": "smug"}
const SPRING_HZ := {"tongue": 3.0, "jaw": 4.2, "cheek": 4.0, "mz": 4.0, "roll": 3.6}

var eyes: Array[Dictionary] = []
var brows: Array[Dictionary] = []
var cheeks: Array[Dictionary] = []
var mouth := {}
var jaw: Node3D            # drops with the mouth (null on the cats)
var ears: Array[Dictionary] = []
var sweat: Node3D

var _f: Fighter
var _motion: PuppetMotion
var _cat := false
var _rng := RandomNumberGenerator.new()
var _springs := {}
var _look := ""
var _hit_seen := 0
var _hit_look := ""
var _last_pick := ""
var _launch_look := "launch"
var _was_launched := false
var _t := 0.0
var _flap := PuppetMotion.Spring.new(3.2, 0.2)


func _init(fighter: Fighter, motion: PuppetMotion) -> void:
	_f = fighter
	_motion = motion
	_cat = fighter is CatFighter
	_rng.randomize()


## Which look it is right now.
func _choose() -> String:
	if not _f.alive:
		return "ko"
	var face := _f._face
	if _motion.hit_count != _hit_seen:
		_hit_seen = _motion.hit_count
		_hit_look = _pick(HIT_LOOKS.get(_motion.hit_kind, HIT_LOOKS.head)[1 if _f._knocked_down else 0])
	if face == "launch":
		if not _was_launched:
			_launch_look = LAUNCHES[_rng.randi() % LAUNCHES.size()]
		_was_launched = true
		return _launch_look
	_was_launched = false
	if face in ["hurt", "wince"]:
		return _hit_look if _hit_look != "" else "yelp"
	if face in ["", "blink", "angry"]:
		if _motion.is_reeling() and _hit_look != "":
			return _hit_look   # still in the middle of it
		_hit_look = ""
		if _motion.is_shaking_off():
			return "groggy"
		if face == "" and _motion.is_running() and not _cat:
			return RUN_LOOKS.get(_f.fighter_id(), "normal")
	return face if LOOKS.has(face) else "normal"


func _pick(from: Array) -> String:
	var fresh := from.filter(func(look: String) -> bool: return look != _last_pick)
	_last_pick = (from if fresh.is_empty() else fresh)[_rng.randi() % maxi(fresh.size(), 1)]
	return _last_pick


func update(delta: float) -> void:
	_t += delta
	var hits := _hit_seen
	var name := _choose()
	var look: Dictionary = LOOKS[name]
	var fresh := name != _look or _hit_seen != hits
	var slam := fresh and (_hit_seen != hits or _look == "")
	_look = name
	var quake: float = look.get("quake", 0.0)
	var now := Time.get_ticks_msec() / 1000.0   # real time: trembling goes on through the hit-stop
	for eye in eyes:
		_update_eye(eye, look, quake, now, slam, delta)
	_update_mouth(look, quake, now, slam, delta)
	if fresh:
		var pained := not name in ["normal", "blink", "shout", "angry", "glee", "smug", "puff", "groggy", "taunt", "nap", "yawn", "glare", "squint", "kiss", "wink"]
		if sweat:
			sweat.visible = pained and name != "ko"
		for ear in ears:   # the cat pins her ears back
			(ear.node as Node3D).rotation = Vector3(-0.9 * ear.side, 0, 1.0) if pained or name == "angry" else Vector3.ZERO


## The value of `key` on its spring. A slam goes past the pose at once, and swings back from there.
func _spring(key: String, kind: String, target: float, slam: bool, delta: float) -> float:
	var spring: PuppetMotion.Spring = _springs.get(key)
	if spring == null:
		spring = PuppetMotion.Spring.new(SPRING_HZ.get(kind, 5.5), 0.36)
		spring.snap(target)
		_springs[key] = spring
	if slam:
		spring.snap(target + (target - spring.x) * 0.2)
	return spring.to(target, delta)


func _update_eye(eye: Dictionary, look: Dictionary, quake: float, now: float, slam: bool, delta: float) -> void:
	var side: float = eye.side
	var which := "near" if side > 0.0 else "far"
	var own: Dictionary = look.get(which, look.get("eyes", EYE))
	var v := {}
	for key: String in EYE:
		if key != "mark":
			v[key] = _spring(which + key, key, own.get(key, EYE[key]), slam, delta)
	var mark: String = own.get("mark", "")
	var open := mark == "" or mark == "@"
	var white: MeshInstance3D = eye.white
	var pupil: MeshInstance3D = eye.pupil
	var glint: MeshInstance3D = eye.glint
	var base: Vector3 = eye.white_scale
	var size := Vector3(base.x + maxf(v.pop, -0.1) * 0.8, base.y * maxf(v.h, 0.2), base.z * maxf(v.w, 0.2))
	var at: Vector3 = eye.white_at + Vector3(maxf(v.pop, 0.0) * 0.35, 0.0, 0.0)
	white.scale = size
	white.position = at
	# The pupil rides on the eyeball's surface.
	var jitter := Vector2(sin(now * 71.0 + side), sin(now * 83.0 + side * 2.0)) * 0.05 * quake
	var py := clampf(v.up + jitter.x, -0.7, 0.7)
	# A bulging eye turns to the camera, or the pupil would be round the far side of it.
	var pz := clampf(v.out + jitter.y - side * -0.4 * clampf(v.pop, 0.0, 1.0) * (1.4 if side < 0.0 else 0.4), -0.75, 0.75)
	var front := at.x + size.x * sqrt(maxf(1.0 - py * py - pz * pz, 0.1))
	var small: float = maxf(v.pupil, 0.1)
	pupil.scale = Vector3(eye.pupil_scale.x, eye.pupil_scale.y * small, eye.pupil_scale.z * small)
	pupil.position = Vector3(front - 0.1, eye.pupil_at.y + py * size.y, pz * size.z * side)
	glint.position = pupil.position + Vector3(0.32, 0.45 * small, 0.3 * side * small)
	glint.scale = Vector3(0.3, 0.32, 0.3) * clampf(small * 1.2, 0.5, 1.0)
	white.visible = open
	pupil.visible = mark == ""
	glint.visible = mark == ""
	var swirl: Node3D = eye.swirl
	swirl.visible = mark == "@"
	if swirl.visible:
		swirl.position = Vector3(at.x + size.x + 0.02, 0, 0)
		swirl.scale = Vector3(1.0, size.y / 1.45, size.z / 1.45)
		swirl.rotation.x = _t * 9.0 * side
	# The upper lid: a cap of skin over the top of the eyeball.
	var hood: MeshInstance3D = eye.hood
	hood.visible = open and v.lid > 0.03
	if hood.visible:
		var cover := clampf(v.lid, 0.0, 0.9)
		hood.scale = Vector3(size.x + 0.4, size.y * (0.25 + cover * 0.85), size.z * 1.12)
		hood.position = at + Vector3(0.05, size.y * (1.05 - cover * 0.85), 0.0)
	(eye.lid as Node3D).visible = mark == "-"
	var marks: Array = eye.marks
	for i in 2:
		var stroke: MeshInstance3D = marks[i]
		stroke.visible = mark == "x" or mark == ">"
		if not stroke.visible:
			continue
		var up := 1.0 if i == 0 else -1.0
		var tremble := 0.08 * quake * sin(now * 60.0)
		if mark == "x":
			stroke.position = Vector3(0.4, 0, 0)
			stroke.basis = Basis(Vector3.RIGHT, 0.8 * up) * Basis.from_scale(Vector3(0.35, 0.36, 1.35 * v.w))
		else:   # two strokes meeting toward the nose
			stroke.position = Vector3(0.4, (0.5 + tremble) * up, 0.1 * side)
			stroke.basis = Basis(Vector3.RIGHT, -0.5 * up * side) * Basis.from_scale(Vector3(0.35, 0.36, 1.25))
	# Tears squirting out sideways.
	var tears: Array = eye.tears
	for i in tears.size():
		var drop: MeshInstance3D = tears[i]
		drop.visible = look.get("tears", false)
		if drop.visible:
			var k := fposmod(_t * 2.1 + float(i) / tears.size() + 0.17 * side, 1.0)
			drop.position = Vector3(0.6 + 1.6 * k, 0.4 + 4.0 * k - 8.0 * k * k, side * (0.9 + 3.4 * k))
			drop.scale = Vector3(0.95, 1.25, 0.95) * (1.0 - 0.45 * k)
	for brow in brows:
		if brow.side != side:
			continue
		var mesh: MeshInstance3D = brow.mesh
		var tilt := maxf(v.tilt, brow.tilt) if brow.has("tilt") and v.tilt >= 0.0 else float(v.tilt)
		# It sits on top of the eyeball, however big that gets.
		var lift := maxf(v.lift, (size.y - base.y) * 0.95 if open else -1.0)
		mesh.position = Vector3(0.3 + maxf(v.pop, 0.0) * 0.2, brow.get("y", 2.1) + lift, 0)
		# The brow lies along the eye's z; its inner end is toward -z on the near eye and +z on the far one.
		mesh.rotation = Vector3(-tilt * side, 0, 0)


func _update_mouth(look: Dictionary, quake: float, now: float, slam: bool, delta: float) -> void:
	var v := {}
	for key: String in ["mh", "mw", "mz", "roll", "jaw", "tongue", "cheek"]:
		v[key] = _spring(key, key, look.get(key, REST[key]), slam, delta)
	var k := 0.72 if _cat else 1.0
	var kind: String = look.get("mouth", "smile")
	if _look == "twang" and fmod(now, 0.09) < 0.045:   # teeth chattering
		kind = "open"
	var teeth: bool = look.get("teeth", false) or _look == "twang"
	var drop := clampf(v.jaw, -0.4, 3.4)
	if jaw:
		jaw.position.y = -drop
	var node: Node3D = mouth.node
	node.position = Vector3(0.15, drop * 0.5 if jaw else 0.0, v.mz * k)
	node.rotation = Vector3(v.roll + 0.06 * quake * sin(now * 47.0), 0.0, 0.0)
	var smile: Node3D = mouth.smile
	smile.visible = kind == "smile"
	smile.scale = Vector3(1, 1, maxf(v.mw, 0.3))
	var wave: Node3D = mouth.wave
	wave.visible = kind == "wave"
	wave.scale = Vector3(1, 1.0 + 0.35 * sin(_t * 8.0), maxf(v.mw, 0.3))

	var open: Node3D = mouth.open
	open.visible = kind == "open"
	if open.visible:
		var h: float = maxf(v.mh, 0.25) * k * (1.0 + 0.05 * quake * sin(now * 55.0))
		var w: float = maxf(v.mw, 0.25) * k
		# The bigger, the deeper it sits in the jaw, so the edges of the hole don't stand off the round face.
		var deep := 0.45 + 0.6 * maxf(h, w * 0.6)
		var back := 0.5 - deep
		(mouth.hole as Node3D).position = Vector3(back, 0, 0)
		(mouth.hole as Node3D).scale = Vector3(deep, h, w)
		_inside(mouth.teeth, back, deep, h, w, 0.62, 0.26, 0.78)
		(mouth.teeth as Node3D).visible = teeth
		_inside(mouth.tongue, back, deep, h, w, -0.55, 0.38, 0.62)
		(mouth.tongue as Node3D).visible = h > 0.9
		for fang: Node3D in mouth.get("fangs", []):
			fang.position.y = h * 0.9 - 0.4
	(mouth.gap as Node3D).visible = look.get("gap", false) and (open.visible and teeth or kind == "grit")
	var grit: Node3D = mouth.grit
	grit.visible = kind == "grit"
	if grit.visible:
		grit.scale = Vector3(1.0, maxf(v.mh, 0.3) * k, maxf(v.mw, 0.3) * k)
	(mouth.gap as Node3D).position = Vector3(0.42, 0.5 * v.mh * k if open.visible else 0.35 * v.mh * k, 0.55 * k)

	# The tongue: lolls over the lip and flaps about with the head.
	var tongue: Node3D = mouth.loll
	var long: float = v.tongue * k
	tongue.visible = long > 0.25
	if tongue.visible:
		var wind := _motion.head_velocity
		var swing := _flap.to(clampf(-wind.x * 0.004 - wind.y * 0.005, -0.4, 1.9), delta)
		var windy := clampf(wind.length() / 250.0, 0.0, 1.0)
		tongue.position = Vector3(0.35, -0.25 * v.mh * k if open.visible else -0.1, 0.35 * k)
		tongue.rotation.z = clampf(0.45 + swing + 0.35 * windy * sin(_t * 31.0), 0.12, 2.4)
		tongue.scale = Vector3(1.0, long / 3.0, 1.0)
		(mouth.tip as Node3D).rotation.z = -0.3 + 0.8 * windy * sin(_t * 31.0 - 1.4) + 0.12 * sin(_t * 5.0)
	for cheek in cheeks:
		var full := clampf(v.cheek, 0.0, 1.5) * (1.0 + 0.05 * quake * sin(now * 40.0))
		(cheek.node as Node3D).visible = full > 0.05
		(cheek.node as Node3D).scale = Vector3(2.5, 2.3, 2.0) * maxf(full, 0.05)


## Lays something inside the open mouth, at `y` (a share of its height), on its curved front.
func _inside(node: Node3D, back: float, deep: float, h: float, w: float, y: float, tall: float, wide: float) -> void:
	var front := back + deep * sqrt(1.0 - y * y)
	node.position = Vector3(front - 0.2, y * h, 0)
	node.scale = Vector3(0.35, tall * h, wide * w)
