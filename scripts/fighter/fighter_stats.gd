class_name FighterStats
extends Resource
## Tunable per-character numbers. Edit the .tres files in data/fighters/.

@export var display_name := "Fighter"
## The id for sounds and portraits (voice_<id>, assets/sprites/fighters/<id>). Empty: the display name in
## lower case. Set it when the shown name differs from the files' (Grandma is shown as "Ans").
@export var id := ""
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
## How wide and round the body is (3D look only): 1 = average, Grandma is a little rounder.
@export var girth := 1.0
## The body: "human" (Fighter) or "cat" (CatFighter, a quadruped that scratches and bites).
@export_enum("human", "cat") var rig := "human"

## What the taunt button does: one of Taunts.BEATS. Empty = nothing.
@export var taunt := ""

@export_group("Ultimate")
## The fighter's ultimate: a script extending Ultimate (scripts/fighter/ultimates/). Empty = none.
@export var ultimate: Script
## FAM meter gained per HP of damage dealt.
@export var ult_gain_dealt := 1.0
## FAM meter gained per HP of damage taken (the comeback charge).
@export var ult_gain_taken := 0.6

@export_group("Look")
## "messy" (Kai), "spiky", "bald" (Chris), "long" (Philas), "bun" (Grandma: pinned up at the back) or
## "fringe" (Grandpa: bald on top with a grey horseshoe of hair round the sides and back) or "buzz" (Ivar:
## clipped short all over, close to the head) or "ponytail" (Janna: swept back into a high ponytail with a red tie)
## or "short" (Johan: short and combed over, receding at the temples and thin on the crown).
@export var hair_style := "spiky"
## "hoodie" (a pullover with a logo on the chest), "sweater" (cable knit), "zip_hoodie" (open over a tee)
## "jumper" (a plain knit crew neck with ribbed cuffs and hem, over trousers with rolled-up cuffs)
## "crewneck" (the same knit pullover over a round belly, with plain straight trousers)
## "raglan_tee" (a short-sleeved tee with sleeves in `sleeve_color`, a stripe across the chest in `top_accent`,
## over jeans with rolled-up cuffs) or "dress" (a short-sleeved skater dress with puffed sleeves in `sleeve_color`,
## a round collar and a waist sash in `top_accent`, over leggings in `pants_color`) or "jacket" (a short zip
## jacket with a turn-down collar and ribbed waistband, worn open over a tee in `top_accent`).
@export var outfit := "hoodie"
@export var skin_color := Color("f1c7a1")
@export var hair_color := Color("1a1a22")
@export var top_color := Color("4caf50")
## The hoodie's chest logo, the tee under a zip hoodie or jacket, or the sweater's ribbing and cables.
@export var top_accent := Color("e8e8e0")
## The raglan tee's sleeves and collar, or the dress's short sleeves.
@export var sleeve_color := Color("2a3550")
@export var pants_color := Color("3d5a8c")
@export var shoe_color := Color("2a3550")
## "sneaker" (a coloured side patch), "light_up" (glowing dots), "slip_on" or "oxford" (laced leather shoes).
@export var shoe_style := "sneaker"
## The sneaker's side patch or the light-up dots.
@export var shoe_accent := Color("f2c230")
@export var eye_color := Color("3a2a1e")
## A wristwatch on the front wrist.
@export var watch := false
## Round wire-rimmed glasses.
@export var glasses := false
## A short trimmed beard and moustache, in hair_color.
@export var beard := false
## Cats only: "" (plain fur) or "tiger" (dark stripes in hair_color: Snowball's snow tiger form).
@export var fur_pattern := ""
## A folder of pixel-art body-part sprites (made by tools/art/gen_fighter_sprites.py).
## Empty: the fighter is drawn in code from the colours above.
@export_dir var sprite_dir := ""
## Impact bursts and the KO blast use this colour.
@export var vfx_color := Color("4ab8ff")
