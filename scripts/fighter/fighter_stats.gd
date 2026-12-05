class_name FighterStats
extends Resource
## Tunable per-character numbers. Edit the .tres files in data/fighters/.

@export var display_name := "Fighter"
@export var max_hp := 100.0
@export var move_speed := 140.0
@export var ground_accel := 1400.0
@export var air_accel := 700.0
@export var jump_speed := 400.0
@export var max_jumps := 2
@export var punch_damage := 10.0
@export var punch_knockback := 340.0
## Higher = gets knocked back less.
@export var weight := 1.0
## Overall size: 1 = adult. Kai (9 years old) is smaller.
@export var body_scale := 1.0
## Head size. A kid's head is big for their body, so it shrinks less than body_scale.
@export var head_scale := 1.0

@export_group("Look")
## "anime" (Kai), "spiky", "bald" (Chris) or "long" (Philas).
@export var hair_style := "spiky"
## "hoodie", "sweater" or "jacket".
@export var outfit := "hoodie"
@export var skin_color := Color("f1c7a1")
@export var hair_color := Color("1a1a22")
@export var top_color := Color("4caf50")
## The shirt under a hoodie or jacket, or the sweater's ribbing.
@export var top_accent := Color("e8e8e0")
@export var pants_color := Color("3d5a8c")
@export var shoe_color := Color("2a3550")
## Impact bursts and the KO blast use this colour.
@export var vfx_color := Color("4ab8ff")
