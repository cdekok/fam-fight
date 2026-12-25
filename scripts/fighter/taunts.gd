class_name Taunts
## Every fighter's taunt (FighterStats.taunt), in beats of BEAT seconds: how long it is, the faces and sounds on each
## beat (`on_beat`), and where the puppet's body and hands are (`pose`, which PuppetMotion acts out).
## "loser" (Kai), "float" (Johan) and "flaunt" (Snowball) are posed in PuppetMotion itself.

const BEAT := 0.25
const BEATS := {
	"loser": 8,      # Kai: an L on the forehead, the legs kicking out from side to side
	"float": 12,     # Johan: a nap in mid-air
	"shine": 10,     # Chris: polishes his bald head until it gleams
	"slipper": 12,   # Philas: a slipper from behind her back, patted in her palm
	"paint": 16,     # Grandma: paints your portrait in the air: a stick figure, out cold
	"moto": 16,      # Grandpa Jan: revs a motorbike that is only handlebars, until his back goes
	"goal": 16,      # Ivar: a ball off his knee, a screamer, and a slide on his knees
	"kiss": 10,      # Janna: blows a kiss
	"flaunt": 14,    # Snowball: points her bum at you, tail up, and wiggles it
}
const TUNE := [1.0, 0.841, 1.122, 1.0, 0.841, 0.0, 0.0, 0.0]   # Kai's "na na na-na na": a pitch per beat (0: silent)

## The middle of Grandma's portrait from her own (x forward, y up, at body scale 1), and its strokes: from which beat to
## which, and the points of the line.
const PORTRAIT_AT := Vector2(25.0, 7.0)
const STROKES := [
	[2.0, 3.8, [Vector2(0, 13.4), Vector2(-2.3, 13), Vector2(-4.2, 11.9), Vector2(-5.7, 10.1), Vector2(-6.5, 7.9), Vector2(-6.5, 5.7),
		Vector2(-5.7, 3.5), Vector2(-4.2, 1.7), Vector2(-2.3, 0.6), Vector2(0, 0.2), Vector2(2.3, 0.6), Vector2(4.2, 1.7),
		Vector2(5.7, 3.5), Vector2(6.5, 5.7), Vector2(6.5, 7.9), Vector2(5.7, 10.1), Vector2(4.2, 11.9), Vector2(2.3, 13),
		Vector2(0, 13.4)]],   # the head
	[4.0, 4.35, [Vector2(-3.9, 9.8), Vector2(-1.3, 7.2)]], [4.5, 4.85, [Vector2(-1.3, 9.8), Vector2(-3.9, 7.2)]],   # x
	[5.0, 5.35, [Vector2(1.3, 9.8), Vector2(3.9, 7.2)]], [5.5, 5.85, [Vector2(3.9, 9.8), Vector2(1.3, 7.2)]],       # x
	[6.1, 6.7, [Vector2(-2.6, 3.0), Vector2(-1.4, 4.2), Vector2(0, 4.6), Vector2(1.4, 4.2), Vector2(2.6, 3.0)]],     # not a happy mouth
	[7.0, 7.7, [Vector2(0, 0), Vector2(0, -7)]],                                                # the body
	[7.9, 8.7, [Vector2(-6.0, 0.0), Vector2(0, -2.8), Vector2(6.0, 0.0)]],                      # hands up
	[9.0, 10.2, [Vector2(-4.5, -14), Vector2(0, -7), Vector2(4.5, -14)]],                       # the legs
]
const PORTRAIT_FACE := [1, 5]   # which strokes are the face

## From the middle of Grandpa Jan's handlebars to the far grip.
const BAR := Vector3(4.6, 0.0, -3.8)


static func beats(taunt: String) -> int:
	return BEATS[taunt]


## The sounds and effects as `beat` starts. Returns the face for it.
static func on_beat(f: Fighter, beat: int) -> String:
	var at := f.torso.global_position
	match f.stats.taunt:
		"loser":
			if TUNE[beat] > 0.0:
				Audio.play_at("taunt_kai", at, -5.0, TUNE[beat], 0.0)
			return "taunt"
		"float":
			if beat == 0:
				Audio.play_at("sparkle", at, -8.0)
			elif beat == 4:
				Audio.play_at("taunt_johan", at, -4.0, 1.0, 0.03)
			if beat % 2 == 0:   # the magic that holds him up
				Vfx.sparks(f.get_parent(), at + Vector2(randf_range(-16.0, 16.0), 7.0) * f._s,
						f.stats.vfx_color.lightened(0.3), 3, 45.0, Vector2.DOWN)
			return "yawn" if beat >= 4 and beat < 9 else "nap"
		"shine":
			if beat < 6:
				Audio.play_at("squeak", at, -9.0, 1.0 if beat % 2 == 0 else 1.15, 0.03)
			elif beat == 6:
				Audio.play_at("ting", at, -5.0, 1.0, 0.0)
			return "smug"
		"slipper":
			if beat >= 5 and beat % 2 == 1:
				Audio.play_at("slap", at, -9.0, 0.9)
			return "glare"
		"paint":
			if beat == 0:
				AirPortrait.start(f)
			elif beat == 1:
				Audio.play_at("paint_dip", at, -10.0, 1.4)
			elif beat in [2, 4, 7, 9]:
				Audio.play_at("brush_swish", at, -9.0, 1.35)
			elif beat == 11:
				Audio.play_at("ting", at, -7.0, 0.9, 0.0)
			return "squint" if beat < 11 else ("smug" if beat < 13 else "glee")
		"moto":
			var tail := f._feet() - Vector2(9.0 * f.facing, 0)
			if beat == 2:   # the kick-start
				Audio.play_at("moto_start", at, -7.0)
				Vfx.dust(f.get_parent(), tail, 2)
			elif beat in [5, 7, 8]:
				Audio.play_at("moto_rev", at, -6.0, 0.9 + 0.06 * (beat - 5))
				Vfx.dust(f.get_parent(), tail, 4)
				if beat != 8:
					Vfx.comic_word(f.get_parent(), at + Vector2(-26.0 * f.facing, -26.0) * f._s, "VROOM!", f.stats.vfx_color)
			elif beat == 10:
				var back := f.pelvis_point(false) + Vector2(0, -5.0) * f._s
				Audio.play_at("crack", at, -3.0, 1.2)
				Audio.voice(f.fighter_id(), at, false, -4.0, f.voice_pitch)
				Vfx.comic_word(f.get_parent(), back + Vector2(-16.0 * f.facing, -18.0) * f._s, "CRACK!", Color("ff5a4a"), true)
				Vfx.sparks(f.get_parent(), back, Color("ffd84a"), 10, 130.0)
			elif beat == 11:
				Audio.play_at("clatter", at, -10.0, 1.1)
			return "glee" if beat < 10 else "teeth"
		"goal":
			if beat == 1:
				Audio.play_at("ball_kick", at, -14.0, 1.4)   # off the knee
			elif beat == 2:
				Audio.play_at("whoosh", at, -10.0)
			elif beat == 3:
				Audio.play_at("ball_kick", at, -5.0)
			elif beat == 4:
				Audio.play_at("crowd_cheer", at, -5.0)
				Vfx.comic_word(f.get_parent(), at + Vector2(0, -40.0) * f._s, "GOAL!", f.stats.vfx_color, true)
			if beat >= 6 and beat <= 9:   # the slide
				Vfx.dust(f.get_parent(), f._feet() + Vector2((beat - 7.0) * 4.0 * f.facing, 0), 2)
			if beat < 3:
				return "squint"
			return "shout" if beat < 14 else "glee"
		"kiss":
			if beat == 3:
				Audio.play_at("taunt_janna", at, -4.0, 1.0, 0.03)
				BlownKiss.blow(f, f.face_point() + Vector2(8.0 * f.facing, 2.0))
			return "kiss" if beat < 4 else "wink"
		"flaunt":
			if beat == 2:
				Audio.play_at("meow", at, -7.0, 1.1)
			elif beat == 10:
				Audio.play_at("boing", at, -9.0, 1.3)
			return "smug"
	return ""


## Where the body is, `t` beats into the taunt (in the facing frame, x forward, y up, z to the camera; at body scale 1).
## pelvis: how far it moves; spine, head: their angles (+ leans back); yaw, head_yaw: how far they turn to the camera
## (PI / 2: square to it); L, R: a hand (the far, the near) as [from "head" (its middle), "body" (between the
## shoulders) or "torso" (the middle of the body, before any of this), where, which way the elbow points]; foot_L, foot_R: a foot, y over the ground. What is left out stays
## as it was. prop: how the thing in the near hand is turned.
static func pose(taunt: String, t: float) -> Dictionary:
	var hip := ["body", Vector3(1.0, -11.0, -7.5), Vector3(-0.6, 0.0, -1.0)]
	match taunt:
		"shine":
			var done := smoothstep(5.6, 6.4, t) * (1.0 - smoothstep(9.4, 10.0, t))
			var rub := sin(t * PI)
			var polish := Vector3(0.5 + 3.4 * rub, 5.6 - 0.8 * absf(rub), 3.6)
			return {"pelvis": Vector3(0, 0.5 * absf(rub) * (1.0 - done), 0), "spine": lerpf(-0.12, 0.14, done), "yaw": 0.9,
				"head": lerpf(-0.32 + 0.05 * rub, 0.12, done), "head_yaw": 1.05, "L": hip,
				"R": ["head", polish.lerp(Vector3(-3.0, -15.0, 7.5), done), Vector3(-0.4, 0.2, 1.0)]}
		"slipper":
			var out := smoothstep(1.4, 3.6, t) * (1.0 - smoothstep(11.4, 12.0, t))
			var up := absf(cos(t * PI / 2.0))   # down in the palm on the odd beats
			var hold := Vector3(6.5, -6.4 + 6.0 * up, 1.5)
			return {"pelvis": Vector3(-0.8, 0, 0), "spine": 0.08, "yaw": 0.8, "head": 0.1, "head_yaw": 0.95,
				"R": ["body", Vector3(-6.0, -11.0, 3.0).lerp(hold, out), Vector3(-0.8, -0.4, 0.7)],
				"L": ["body", Vector3(3.0, -10.0, -5.0).lerp(Vector3(11.0, -8.0, 0.0), out), Vector3(0.0, -1.0, -0.4)],
				"prop": 0.1 + 1.0 * up}
		"paint":
			var out := smoothstep(0.6, 1.8, t) * (1.0 - smoothstep(15.2, 16.0, t))
			var proud := smoothstep(10.4, 11.4, t) * (1.0 - smoothstep(15.2, 16.0, t))   # stepping back to look at it
			var tip := brush_tip(t)
			var hold := Vector3(tip.x - 7.0, tip.y - 1.2, 2.5).lerp(Vector3(9.0, 2.0, 5.0), proud)
			var nod := absf(sin((t - 11.4) * PI * 0.7)) * proud
			return {"pelvis": Vector3(2.5 * out - 4.5 * proud, 0, 0), "spine": -0.16 * out + 0.34 * proud,
				"head": 0.02 * (tip.y - 10.0) * (1.0 - proud) - 0.3 * nod + 0.12 * proud, "L": hip,
				"R": ["torso", Vector3(-6.0, -5.0, 4.0).lerp(hold, out), Vector3(0.0, -1.0, 0.6)],
				"tip": Vector3(tip.x, tip.y, 2.0), "prop": lerpf(0.2, 1.25, proud), "painting": out * (1.0 - proud)}
		"moto":
			var gone := smoothstep(9.8, 10.2, t) * (1.0 - smoothstep(14.2, 16.0, t))   # his back
			var on := smoothstep(0.0, 1.0, t) * (1.0 - smoothstep(9.8, 10.2, t))         # in the saddle
			var engine := smoothstep(2.0, 2.4, t) * on
			var rev := (_bump(t, 5.0, 1.5) + _bump(t, 7.0, 0.9) + _bump(t, 8.0, 1.7)) * on   # the front wheel comes up
			var shake := (0.45 + 0.5 * rev) * sin(t * 26.0) * engine
			var kick := _bump(t, 1.0, 1.1)     # the foot goes up, and stamps down on the starter
			var bars := Vector3(12.5 - 2.0 * rev, -5.0 + 7.5 * rev + shake, 0.0)
			return {"pelvis": Vector3(-2.0 * on - 1.5 * gone, -5.5 * on - 2.5 * gone + 1.5 * kick + shake, 0),
				"spine": 0.05 * on + 0.46 * rev - (1.0 + 0.04 * sin(t * 9.0)) * gone, "yaw": lerpf(0.9, 0.4, gone), "head": 0.05 + 0.18 * rev + 0.1 * gone + 0.05 * shake,
				"L": ["body", (bars + BAR).lerp(Vector3(1.0, -13.0, -4.0), gone), Vector3(-0.2, 0.3, -1.0)],
				"R": ["body", (bars - BAR).lerp(Vector3(-11.0, -2.5, 4.0), gone), Vector3(-0.3, 1.0, 0.6)],
				"foot_L": Vector3(6.0 + 2.0 * rev, 5.0 * rev, -4.0), "foot_R": Vector3(-2.0 + 2.0 * kick, 8.0 * kick, 4.5),
				"prop": 0.35 * rev, "fall": maxf(t - 10.0, 0.0)}
		"goal":
			var up := smoothstep(14.2, 16.0, t)                                  # getting back on his feet
			var leap := _bump(t, 3.8, 1.8)
			var down := smoothstep(5.2, 5.9, t) * (1.0 - up)
			var slide := (1.0 - pow(1.0 - clampf((t - 5.4) / 4.0, 0.0, 1.0), 2.0)) * (1.0 - up)
			var party := smoothstep(3.6, 4.3, t) * (1.0 - up)                    # turned to the crowd
			var sky := smoothstep(9.6, 10.6, t) * (1.0 - up)                     # both arms up, head back
			var pump := 2.2 * sin(t * PI) * smoothstep(8.0, 9.0, t)
			var x := 17.0 * slide
			var foot := Vector3(-3.0, 0, 3.0)                                    # the near one: knee, backswing, strike
			foot = foot.lerp(Vector3(3.0, 9.0, 2.5), _bump(t, 0.4, 1.2))
			foot = foot.lerp(Vector3(-11.0, 8.0, 3.0), smoothstep(1.7, 2.4, t) * (1.0 - smoothstep(2.6, 3.0, t)))
			foot = foot.lerp(Vector3(15.0, 14.0, 2.0), smoothstep(2.6, 3.0, t) * (1.0 - smoothstep(3.4, 4.0, t)))
			foot = foot.lerp(Vector3(x - 9.0, -1.2, 3.0), down) + Vector3(-2.0, 9.0, 0) * leap
			var swing := _bump(t, 2.4, 1.4)
			var wide := Vector3(19.0, 5.0 + pump, 1.0).lerp(Vector3(7.0, 18.0 + pump, 1.0), maxf(sky, leap))
			return {"pelvis": Vector3(x + 2.0 * swing, -6.6 * down + 7.0 * leap, 0),
				"spine": 0.2 * swing + 0.24 * down + 0.1 * sky, "yaw": lerpf(0.6, 1.15, party),
				"head": lerpf(-0.25, 0.25, party) + 0.15 * sky, "head_yaw": lerpf(0.8, 1.2, party),
				"L": ["body", Vector3(9.0, -3.0, -8.0).lerp(wide, party), Vector3(0.2, -1.0, 0.0)],
				"R": ["body", Vector3(-7.0, -5.0, 9.0).lerp(wide * Vector3(-1, 1, 1) + Vector3(0, 0, 2.0), party), Vector3(-0.2, -1.0, 0.0)],
				"foot_L": Vector3(2.0, 0, -3.0).lerp(Vector3(x - 7.0, -1.2, -3.0), down) + Vector3(1.0, 6.0, 0) * leap, "foot_R": foot,
				"prop": t * 1.5, "ball": ball(t)}
		"kiss":
			var blow := smoothstep(2.8, 3.8, t) * (1.0 - smoothstep(9.0, 10.0, t))
			var wave := 1.5 * sin(t * PI) * smoothstep(4.0, 5.0, t)
			return {"pelvis": Vector3(-1.0 + 3.0 * blow, 0.6 * blow, 0), "spine": lerpf(0.1, -0.2, blow), "head": lerpf(0.12, 0.05, blow),
				"L": ["body", Vector3(-4.0, -9.0, -6.0), Vector3(-0.6, 0.0, -1.0)],
				"R": ["body", Vector3(7.0, 5.0, 1.5).lerp(Vector3(14.0, 4.0 + wave, 3.5), blow), Vector3(0.0, -1.0, 0.5)],
				"foot_L": Vector3(lerpf(3.0, -7.0, blow), 7.0 * blow, -2.0), "foot_R": Vector3(lerpf(-2.0, 1.5, blow), 0.0, 2.0)}
	return {}


## Snowball's act, `t` beats into it: how far she has turned (away), the hop she turns with, how far the tail is up,
## the wiggle (-1..1) and how lively it is, and the bump of her bum at the end.
static func flaunt(t: float) -> Dictionary:
	var up := clampf((t - 1.4) / 1.6, 0.0, 1.0)
	var back := smoothstep(12.2, 13.8, t)
	var fast := smoothstep(5.0, 5.6, t) * (1.0 - smoothstep(9.0, 9.5, t))
	var slow := smoothstep(2.6, 3.2, t) * (1.0 - smoothstep(4.8, 5.3, t))
	return {
		"away": smoothstep(0.2, 1.8, t) * (1.0 - back),
		"hop": sin(PI * clampf((t - 0.2) / 1.6, 0.0, 1.0)) + 0.7 * sin(PI * clampf((t - 12.2) / 1.6, 0.0, 1.0)),
		"tail": (up + 0.35 * sin(up * PI) * up) * (1.0 - back),   # shoots up a bit too far, then settles
		"wiggle": 0.75 * slow * sin((t - 2.6) * PI) + fast * sin((t - 5.0) * TAU * 1.25),
		"lively": fast,
		"bump": sin(PI * clampf((t - 10.0) / 0.9, 0.0, 1.0)) - 0.45 * sin(PI * clampf((t - 9.4) / 0.6, 0.0, 1.0)),   # drawn back first
	}


## The point a share `u` (0..1) of the way along a line.
static func along(points: Array, u: float) -> Vector2:
	var total := 0.0
	for i in points.size() - 1:
		total += (points[i] as Vector2).distance_to(points[i + 1])
	var left := total * clampf(u, 0.0, 1.0)
	for i in points.size() - 1:
		var step := (points[i] as Vector2).distance_to(points[i + 1])
		if left <= step:
			return (points[i] as Vector2).lerp(points[i + 1], left / step)
		left -= step
	return points[-1]


## Where the tip of Grandma's brush is, `t` beats into the taunt: on the stroke, or on its way to the next one.
static func brush_tip(t: float) -> Vector2:
	var from := 0.5
	var last: Vector2 = STROKES[0][2][0]
	for stroke: Array in STROKES:
		if t < float(stroke[0]):
			return PORTRAIT_AT + last.lerp(stroke[2][0], smoothstep(from, float(stroke[0]), t))
		if t < float(stroke[1]):
			return PORTRAIT_AT + along(stroke[2], (t - float(stroke[0])) / (float(stroke[1]) - float(stroke[0])))
		from = stroke[1]
		last = stroke[2][-1]
	return PORTRAIT_AT + last


## Up and down again: 0, 1, 0 over `long` beats from `from`.
static func _bump(t: float, from: float, long: float) -> float:
	return sin(PI * clampf((t - from) / long, 0.0, 1.0))


## Ivar's ball, from the middle of his body: dropped onto his knee, up again, and booted out of sight.
static func ball(t: float) -> Vector3:
	if t < 1.0:
		return Vector3(10.0, lerpf(6.0, -2.0, t * t), 2.5)
	if t < 2.8:
		var u := (t - 1.0) / 1.8
		return Vector3(lerpf(10.0, 13.0, u), lerpf(-2.0, -14.0, u) + 11.0 * 4.0 * u * (1.0 - u) * 0.6, 2.5)
	var fly := t - 2.8
	return Vector3(13.0 + 46.0 * fly, -14.0 + 36.0 * fly - 3.0 * fly * fly, 2.5)
