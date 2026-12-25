# FAM FIGHT — Game Plan (Godot 4)

A chaotic local party fighter for 2–4 players: physics-driven, floppy fighters
brawling across a pixel-art suburb, grabbing weapons that drop from the sky.
The last fighter standing wins the round, and the first to **5 round wins** wins the match.

---

## 1. Art direction (from `concepts/`)

| Aspect | Direction |
|---|---|
| Style | **Bright 16-bit-style pixel art** with clean outlines and saturated colours |
| Setting | **Sunny American-style suburb**: clapboard houses, picket fences, porches, trees, an asphalt street |
| Camera | Side view; stages are wider than one screen (about 1.6×). A slow dynamic zoom keeps all fighters in frame, zooming out as they spread, down to the whole stage (zoom 0.625) |
| Layering | 3–4 parallax layers: sky → far houses/trees → street → playable platforms (porches, decks, a wooden bridge) |
| HUD | A top bar with 4 player cards: portrait, name + `(P1..P4)`, a coloured HP bar (P1 red, P2 blue, P3 green, P4 yellow) and the round-win count |
| VFX | Anime-style impact bursts (blue for Kai, green for Chris, pink for Philas, orange for Snowball, violet for Grandma, gold for Grandpa Jan, grass green for Ivar, coral pink for Janna, magic teal for Johan), dust clouds and speed lines |
| Logo | The chunky gold **FAM FIGHT** logo with a blue outline |

> Concept fixes: the AI art has a few glitches that need fixing in the final assets.
> Philas's portrait is labelled "Miko" in one concept, the HP text is garbled, and
> the labels read "P3(P3)" and "P0". Each fighter also needs **one consistent portrait**.
> **Chris is too bulky in the concepts.** Draw him as a slimmer, more average-build dad:
> narrower shoulders and torso, thinner arms, and a sweater that hangs looser rather than stretching over muscle.
> Keep the bald head, the grey cable-knit sweater and the jeans.
>
> **Character sheets:** `concepts/characters/` has a side / front / rear sheet for each fighter. They set each
> fighter's look and win over the older concepts: Chris in a grey cable-knit sweater, jeans and dark sneakers with
> a yellow/blue patch; Kai with messy brown hair, a charcoal pullover hoodie with a glowing gamepad logo, grey
> joggers and blue light-up sneakers; Philas with long straight black hair, a beige zip hoodie over a grey tee,
> black leggings and navy slip-ons; Snowball white with a grey patch on her head, pink ears and odd eyes
> (amber and blue); Grandma short and round (147 cm), red hair pinned up in a bun with a hairpin, round wire
> glasses, an olive-green knit jumper, plum trousers with rolled-up cuffs and brown lace-up shoes; Grandpa Jan bald on top with a grey fringe and a
> short grey beard, round glasses, a navy knit sweater over a round belly, khaki trousers and brown lace-ups; Ivar
> (Kai's friend) with a short blonde buzz cut, green eyes, a green raglan tee with navy sleeves and a yellow chest
> stripe, a wristwatch, rolled-up jeans and blue sneakers with orange flashes; Janna with copper-red hair in a
> high ponytail (red scrunchie), green eyes, red lips, a rose-pink skater dress with puffed sleeves, a white round
> collar and sash, black leggings and pink flats; Johan (48, brother-in-law) with short blond hair combed over and
> thinning on the crown, blue eyes, a navy zip jacket worn open over a grey tee, khaki trousers and brown sneakers.

**Fallback: cartoon style.** Pixel art is the goal, but a clean cartoon style (flat colours,
thick dark outlines, like the grey-box prototype) is an accepted alternative if pixel art proves too hard.
Ragdoll limbs rotate freely, and rotated pixel art can look jaggy. Cartoon cut-out limbs rotate cleanly
and are faster to draw, so decide after the first real character is in (M4).
The concept art still sets the colours, the suburb setting and the HUD layout either way.

**Base resolution:** 640×360 is the logical layout size. The game renders at the window's native
resolution (`stretch_mode = canvas_items`, `aspect = keep`, `scale_mode = fractional`, 4× MSAA 2D), so the
code-drawn art and text stay sharp at 1080p, 1440p and 4K: ×3 on 1080p, ×4 on 1440p, ×6 on 4K, and ×2 on the
Steam Deck (1280×800). Other aspect ratios get letterbox bars (thin ones on the Deck's 16:10 screen).
F11 or Alt+Enter toggles fullscreen. The **Menu** ([Esc] / Select on the title screen or character select)
picks the stage, sets the display mode (windowed / fullscreen / exclusive), the window resolution and VSync
(saved to `user://settings.cfg`), and has Quit Game (press twice).
Character sprites are about 48–64 px tall, and Snowball is about 24 px.

---

## 2. Core feel: the "Stick Fight" dynamic

What makes this genre fun, and what we must nail:

1. **Physics bodies all the time.** Fighters are *active ragdolls*: they wobble, stumble and flail,
   and a strong hit sends them flying limp.
2. **Short, chaotic rounds** of 30–90 s. They restart instantly with no menus between rounds.
3. **Weapons rain from the sky.** Everyone scrambles for them, and that creates the drama.
4. **Knockback beats damage.** Most kills come from being knocked off the map or into hazards.
   HP is the secondary way to lose.
   **Fists only knock people down. Big launches come from weapons.** Two jabs make the target stagger,
   and the third hit of a quick combo knocks them over (a short slide and fall, then they get back up).
   A punch can ring someone out only near an edge, so picking up a weapon is what wins fights.
5. **Interactive levels** with things that move, break, fall or launch you.
6. **Easy to learn.** You need only move, jump, attack, block, pick up/throw. Anyone in the family can play in 10 seconds.

### Controls (per player, gamepad first, 2 players can share a keyboard)
| Action | Pad | Keyboard P1 / P2 |
|---|---|---|
| Move / aim | Left stick | WASD / Arrows |
| Jump (hold = higher) | A | W / Up |
| Punch / use weapon | X | F / . |
| Kick | B | G / / |
| Pick up / throw | Y | R / , |
| Block / parry | Right bumper | H / ; |
| Special (full FAM meter) | Left bumper | T / ' |
| Taunt (hold to keep going) | Right trigger | E / L |

Holding up or down while attacking aims high or low. A kick in the air becomes a diving kick.
Holding down on the ground ducks: punches, kicks and swung weapons aimed level or high from someone clearly taller
go over you (thrown weapons, ultimates and the level still hit). Keep holding for 0.8 s and you lie flat on the floor;
only attacks aimed low reach you there. Let go (or jump) to get up. `Fighter.Posture`, `Fighter.dodges()`.

A taunt is only for show and any other move (or a hit) breaks it off.
Each fighter has their own (`Taunts`): Kai dances the loser dance, Chris polishes his bald head until it gleams, Philas
pats a slipper in her palm, Snowball points her bum at the nearest opponent and wiggles it, Grandma paints your portrait in the air (a stick figure, out cold),
Grandpa Jan revs a motorbike that is only handlebars until his back goes, Ivar scores a goal and slides on his knees, Janna blows a kiss and
Johan naps in mid-air.

---

## 3. The fighters

Everyone shares the same base move set (punch combo, jump-kick, block, grab/throw).
Each has **stat tweaks + one special** (their ultimate, §3.1), so picking a character matters, but none is unbeatable.

| | **Kai** | **Snowball** | **Chris** | **Philas** | **Grandma** | **Grandpa Jan** | **Ivar** | **Janna** | **Johan** |
|---|---|---|---|---|---|---|---|---|---|
| Who | Boy, messy brown hair, half Asian, charcoal gamepad hoodie, light-up sneakers | Small white kitten, grey head patch, odd eyes (amber + blue) | Bald dad with a slim, average build, grey cable-knit sweater, jeans | Thai mom, long black hair, beige zip hoodie over a grey tee, leggings, folding fan | Short, round grandma and family painter: red bun with a hairpin, round glasses, olive jumper, plum trousers | Big, round grandpa: bald with a grey fringe, short grey beard, round glasses, navy sweater, khakis | Kai's friend: blonde buzz cut, green raglan tee with navy sleeves, rolled-up jeans | Red ponytail, rose-pink skater dress, black leggings | Brother-in-law: short blond hair, navy jacket open over a grey tee, khakis, a magic wand |
| Archetype | All-rounder / speed | Tiny trickster | Power hitter | Technical / reach | Artist / heavy brawler | Road hog / heavyweight | Striker / zoner | Summoner / trickster | Magician / zoner |
| Mass | 1.0 | 0.45 (flies far!) | 1.25 | 1.0 | 1.15 | 1.3 | 0.95 | 0.95 | 1.1 |
| Move speed | ★★★★ | ★★★★★ | ★★½ | ★★★ | ★★ | ★★ | ★★★★ | ★★★ | ★★★ |
| Punch power | ★★★ | ★ | ★★★★★ | ★★★ | ★★★★ | ★★★★ | ★★½ | ★★½ | ★★★ |
| Jump | Double jump, highest | Triple jump + wall-cling | Double jump (a bit lower) + ground-pound | Double jump | Double jump (low) | Double jump (lowest) | Double jump (high) | Double jump | Double jump |
| HP | 100 | 70 | 120 | 100 | 105 | 115 | 95 | 100 | 105 |
| Special | **BOOM!** (§3.1) | **Close Relative** (§3.1) | **Dad Sneeze** (§3.1) | **Lightning Slipper** (§3.1) | **Masterpiece** (§3.1) | **Sidecar Sunday** (§3.1) | **Screamer** (§3.1) | **Kitty Attack** (§3.1) | **Grand Finale** (§3.1) |
| Idle / taunt | Hair flick | Licks paw, "mrrp" | Checks phone, "back in my day" | Fans herself | Squints at you over her glasses, thumb out like a painter | Rubs his back, polishes his glasses | Keepy-uppies | Makes a heart with her hands | Pulls a coin from behind his ear |
| Hit SFX flavour | Teen yelps | Hisses and meows | Dad grunts | Scolding shout | Wobbly "ooh!"s | Gravelly old-man grunts | Bright kid yelps | Bright, sharp yelps | Warm "oof"s |

**Small hitbox balance:** Snowball is hard to hit but gets knocked very far.
Weapons are scaled for the kitten (she drags the bat, and the recoil from guns sends her flying, which is funny).

### 3.1 Ultimates ✅ first pass

Each fighter gets **one ultimate**: a big, rare, telegraphed move that powers up during the match. It's the
"everyone screams" moment of a round. It follows the core rules: it **launches** people rather than deleting HP,
and anyone paying attention can **dodge** it.

#### The FAM meter
| Rule | Value / behaviour |
|---|---|
| Size | 0–100 per fighter. Full = ultimate ready |
| Dealing damage | +1.0 per HP dealt (fists, kicks, weapons, thrown weapons) |
| Taking damage | +0.6 per HP taken (comeback: the one getting beaten up charges too) |
| Ring-out / KO of someone else | +15 |
| Passive | none (camping must not charge it) |
| Between rounds | **The meter carries over** and resets only at match start. Rounds are 30–90 s, so a per-round meter would rarely fill. Target: roughly one ultimate per fighter every 2–3 rounds |
| Your own ultimate | Gives no meter, so ultimates can't chain |
| Tuning | `ult_gain_dealt`, `ult_gain_taken` in `FighterStats`. Snowball deals little damage, so her gain multiplier is higher (≈1.6) |

#### Input
**The Special button** (LB on the pad, T / ' on the keyboard) while the meter is full. With the meter not full
it does nothing. The ultimate *is* the fighter's special: the earlier signature-special ideas (Dash Kick, Pounce,
Dad Headbutt, Muay Thai Combo) are dropped.
When the meter is full, the fighter has a soft glow in their VFX colour, a sparkle loops on their HUD card, and an "ult ready" chime plays once.

#### The super-freeze (shared intro for every ultimate)
1. Hit-stop: `Engine.time_scale = 0.05` for about 0.6 s (real time), the same trick the arena already uses for hits.
2. The screen darkens except for the caster, and the camera zoom-punches in on them.
3. A diagonal **cut-in banner** slides across: the fighter's portrait + the ultimate's name in the gold logo font + a voice bark.
4. Time snaps back to normal and the ultimate runs. The caster can't be hit during the freeze. After that they can be hit unless the ultimate says otherwise.

#### The ultimates

| | Name | What happens | Counterplay | Wind-down |
|---|---|---|---|---|
| **Kai** | **BOOM!** | Kai dives into a wooden **TNT crate** with a lit fuse on top (he peeks out through the planks). The fuse burns for **3 s**, ticking faster and faster, and he can make the crate **hop** (stick left/right, or jump for a big hop) to chase people. When the fuse is gone he bursts out of the top ("BYE!") and 0.18 s later the crate **explodes**: up to 25 damage and a big launch to everyone within ~110 px (weaker toward the edge), plus scorch smoke. "KA-BOOM!" | The fuse is a clear timer: run, get onto another platform, or **punch/kick the crate away** (a punch shoves it ~90 px; knocking it off the stage rings Kai out with it) | Sooty and dizzy for 0.6 s |
| **Snowball** | **CLOSE RELATIVE** | A burst of snow and out steps her big cousin: a **snow tiger** (white with dark stripes, icy blue eyes, 1.7× her size). For **12 s** she plays normally (scratch, bite, jump) but is fast and hits hard, and has a **150 HP tiger pool** on top of Snowball's HP (a temporary boost: her own HP waits underneath, untouched). A frosty bar above her head counts down, and her HUD bar turns icy blue | Heavy hits don't cancel it, but everyone can gang up on the tiger HP; when it runs out the tiger breaks early. A ring-out still KOs her | A dizzy Snowball tumbles out with the HP she had before: wide open for 1 s |
| **Grandma** | **MASTERPIECE** | She pulls out a paintbrush as long as she is tall and raises it high while the bristles soak up every colour (0.55 s, she can turn to aim). Then she sweeps it down in one huge **rainbow stroke**: anyone within ~120 px in front is launched (13 damage) with a **face full of paint**. The paint flies off the end in a fan of **9 blobs** that arc further and splat whoever they hit (4 damage, more paint) or the floor. **Paint in the eyes** blinds for 4 s (3 s from a blob): blobs of colour cover the face, the stick only half works, the fighter lurches about on their own and sometimes left and right swap, they swing wildly, and they can't find weapons to pick up. Every button press wipes some paint off | The raised brush telegraphs the stroke, and it only reaches so far. A guard halves the launch and the blinding, and stops a blob outright. Spread out or jump over the arc of blobs | Holds the brush up at arm's length to admire her work ("Magnifique!") for 0.8 s |
| **Grandpa Jan** | **SIDECAR SUNDAY** | His old black boxer-twin motorbike with a sidecar (a big teddy bear with a red bow tie riding in it) rolls in under him. He kick-starts it ("VROOM!", 0.5 s, he can turn to aim), honks, pops a wheelie and rides for **3.2 s** at ~330 px/s (stick forward: ~430). Stick back = a skidding U-turn; jump = hop; Punch = honk ("TOOT TOOT!" / "OPZIJ!"). He brakes and turns at the stage edge and at walls; crates and bins are smashed. A fighter **standing** in the way is bowled over the handlebars (17 damage, big launch); anyone **ducking, lying down or knocked flat is driven over** (15 damage, a small bounce, **tyre tracks** across them and dazed 2.2 s). Each fighter can be hit twice per ride, the second for half | He is **not invulnerable** on the bike: a heavy hit from behind or above knocks him off and the bike crashes. Jump over it or get onto another platform; a guard halves it | Climbs off holding his back ("Oof, my back...") while the bike putters off on its own, 0.9 s |
| **Ivar** | **SCREAMER** | A football drops out of the sky onto his foot. He juggles it once, swings his kicking leg way back (0.45 s; he can turn, and aim up/down while a dashed line shows the shot), then volleys it as hard as he can ("BAM!"). The ball rockets off at ~980 px/s with a fiery trail, nearly straight. It **banks off walls and the floor** (twice) and smashes crates and fences on the way. The **first fighter it touches** takes the blast (20 damage, 23 on the head: "HEADER!"; a big launch, dazed 1.2 s, "GOAL!"), and the ball bounces off them, spent | The wind-up is slow and he is **not invulnerable**: a heavy hit makes him fluff it ("whoops"). The aim line shows where it goes, and it's one shot that can miss: jump it, duck a high one, get behind cover. A guard halves it | "GOOOAL!" with both arms up and a crowd cheer if it hit; hands on his head after a miss, 1 s |
| **Janna** | **KITTY ATTACK** | She throws her arms up ("Kitty~!") and a big white kitty with a red bow pops out beside her in a puff of pink smoke and hearts ("NYA~!"). The kitty hunts on its own while **Janna keeps her normal controls**: it picks the nearest opponent (someone new when it can), a pink paw print marks them, it wiggles its bum (0.42 s) and pounces at where they were. Whoever it lands on is clawed 3 times (2 damage each) and then bopped flying ("MEOW!", 10 damage, a big launch, dazed 1.2 s). **3 pounces**, then it waves bye-bye and vanishes in a burst of hearts | The paw print and the crouch telegraph every pounce and it leaps to where the target *was*: move or jump away and it misses ("?"). A heavy hit on Janna makes the kitty vanish. The same fighter is mauled at most twice, the second time for half; a guard halves the launch | Waves bye-bye to the kitty, 0.6 s |
| **Johan** | **GRAND FINALE** | He pulls a magic wand out of his jacket and twirls it ("Abracadabra!"). A glowing magic circle appears on the floor ~110 px in front of him and **he steers it left/right with the stick** (up to ~340 px away) while the shadow of something big grows in it (0.95 s). "TA-DA!": a **grand piano** crashes out of the sky onto the circle. Anyone it falls through is flattened and launched sideways ("KLANG!", 22 damage, a big launch, dazed 1.6 s); the landing shockwave knocks over anyone close by (7 damage, a small launch) and smashes props. Then the piano **shakes, glows and ticks for 1 s and EXPLODES** ("KA-BOOM!", up to 30 damage in a small 85 px radius around the piano, less toward the edge, a big launch, dazed 1.8 s, scorched; hits fighters in the air too) and **smashes every breakable prop in range** | The circle and the growing shadow show exactly where it lands, and the circle **locks in place and flashes for the last 0.35 s**: run out of it. The piano and its shockwave only hit fighters on the ground, so **jumping as it comes down dodges it**. Johan is **not invulnerable** while conjuring: a heavy hit makes the wand fizzle ("poof"). A guard halves the launch whichever way you face. The explosion is telegraphed by the shaking and the speeding-up ticks: **take a couple of steps away** (the radius is small), or **face the piano and guard** (a normal block: chip damage and a shove, no launch; a well-timed guard parries it) | Takes a theatrical bow, 0.9 s |
| **Chris** | **DAD SNEEZE** | The legendary dad sneeze. He plants his feet and winds up for ~1 s ("ah…" "ah…" "AHH…", head tipping back, he can still turn to aim), then: **"CHOO!"** A **sonic boom** rolls out from his face and pushes **everyone** away, in every direction, at whatever height. In front of him it's a big launch (up to 18 damage); behind him a weaker shove (up to 6). It weakens with distance (to 30% at ~560 px). Loose weapons and Kai's crate are blown away too. He rocks back from the recoil | The wind-up is loud and slow, and a heavy hit during it **chokes the sneeze back** (the ultimate is lost). Get behind him or far away; blocking halves it | Sniffs, wipes his nose, "'scuse me" for 0.9 s |
| **Philas** | **LIGHTNING SLIPPER** | She pulls off a slipper and raises it overhead. A storm cloud rolls in above her, and the slipper crackles with sparks for 0.4 s while a glowing aim line shows where it's going. She hurls it: a fast, spinning, electrified slipper. The first fighter it hits gets a **lightning bolt from the sky**: a white flash, an x-ray skeleton frame, "ZAP!", and a big upward launch. The bolt **chains** to anyone within ~60 px of the target (a smaller launch). On a miss, lightning strikes where the slipper lands (a small area). The slipper then lies there as a normal pickup | During the wind-up the aim line telegraphs the throw: jump or drop off the line. It's a projectile, so platforms and props block it. Stay spread out to avoid the chain | Hops on one shoe for 0.5 s, wide open |

Balance notes:
- An ultimate does at most ~25 damage per target. The kill comes from the launch and the stage edge.
- Kai's crate has a visible fuse and can be kicked away. Chris's sneeze can be punched out of him during the wind-up, and is weak behind him and at range. Philas gets one throw that can miss. Snowball's tiger lasts longest but its hits are normal-sized (no ultimate launches) and its HP pool can be broken. Grandma's stroke is short-ranged and telegraphed, and the paint can be wiped off by mashing. Jan can be knocked off his bike, never hits anyone more than twice, and stays on the ground (jump over him). Ivar's shot hits only one fighter, can be punched out of his wind-up, and telegraphs its line. Janna's kitty telegraphs every pounce, can be dodged by moving, and vanishes if Janna takes a heavy hit. Johan's piano lands only where his circle shows, the circle locks before the drop, a well-timed jump dodges it, and the conjuring can be punched out of him. Each has a clear weakness.
- The tiger was toned down from the first idea (20 s, 300 HP) to 12 s and 150 HP, so it doesn't eat a whole round.
- A blocking target takes 50% of the knockback (built: `Fighter.Guard.HALF`). The freeze, the lock-on and Philas's lightning can't be blocked (but blocking the slipper itself stops the bolt, built).
- An ultimate that lands the last KO of a round triggers the normal slow-mo, plus a bigger confetti burst.
- The match rules have an **Ultimates: on / off** toggle for "pure" matches ✅ built.

#### Implementation ✅ built (U0–U5)

| Step | What | Where |
|---|---|---|
| U0 ✅ | **Meter**: `meter`, `add_meter()`, `meter_changed` on `Fighter`. `take_hit(..., attacker)` charges both sides, so every hit path passes its attacker (fists, `holder`, `_thrower`). A KO within 4 s of your last hit on them gives +15. The arena keeps `meters[]` per player, so it carries over between rounds and resets with a new match | `fighter.gd`, `weapons/*.gd`, `levels/test_arena.gd` |
| U0 ✅ | **HUD**: a 4 px meter strip beside the round-win pips, in the fighter's VFX colour; when full it shimmers and says ULT. A glow + sparkles around the fighter while it's ready, and the `ult_ready` chime | `ui/player_card.gd`, `fighter.gd` |
| U0 ✅ | **Framework**: `Ultimate` (`scripts/fighter/ultimates/ultimate.gd`): FREEZE → ACTIVE → WIND_DOWN, `invulnerable_while_active`, `pose_overrides()`, `interrupt()` (a heavy hit while vulnerable, or a KO). Picked by `ultimate` in each `.tres`. While it runs the fighter's input goes to the ultimate. Hits use `Ultimate.hit()`, which also lets the target pass through the caster's body for 0.4 s so the launch isn't absorbed | `fighter.gd`, `cat_fighter.gd`, `fighter_stats.gd` |
| U0 ✅ | **Super-freeze**: `ultimate_started` → the arena slows time to 0.05 for 0.6 s (real time), darkens the world behind the caster, pushes the camera in and slides `UltCutIn` across (portrait + name). Hit-stop doesn't cut it short | `levels/test_arena.gd`, `ui/ult_cut_in.gd` |
| U0 ✅ | **Debug**: `--full-meter`; `sim_runner.gd -- ult_<id> --full-meter` (log) and `screenshot.gd -- arena out 5 ult_<id> --full-meter` (frames) | `scripts/debug/*` |
| U1 ✅ | **Chris: Dad Sneeze** (replaces Cannonball). The wave is a growing radius (1500 px/s): each fighter is hit once when it reaches them, front/back judged by his facing when he sneezed. Not invulnerable during the wind-up, so a heavy hit interrupts it. `SonicBoom` draws the rings. Tuning: the constants at the top | `ultimates/dad_sneeze.gd` |
| U2 ✅ | **Philas: Lightning Slipper**. A real `Slipper` in her hand, `electrify()`d; the strike, chain and x-ray live in `Slipper._strike()`, so they still work after her ultimate ends. `Vfx.lightning()`, `Fighter.xray()` | `ultimates/lightning_slipper.gd`, `weapons/slipper.gd`, `vfx/vfx.gd` |
| U3 ✅ | **Kai: BOOM!** (replaces Speedrun). `BoomCrate` is a `RigidBody2D` on the fighter layer (upright, leans as it moves). Kai is hidden inside with his body's collisions off, riding along. Fighters' punches and kicks call `struck()` on props they hit. Tuning: the constants at the top | `ultimates/boom.gd`, `fighter.gd` |
| U4 ✅ | **Snowball: Close Relative** (replaces 3 AM Zoomies). Swaps in a duplicated `FighterStats` (`TIGER` constants, `fur_pattern = "tiger"`) and rebuilds the body at 1.7× with `Fighter.rebuild_body()`. New `Ultimate` hooks: `keeps_control` (normal input during the move), `interruptible`, `absorb_ko()` (the tiger HP breaking ends the move instead of a KO) and `hp_bar_color` (HUD) | `ultimates/close_relative.gd`, `cat_fighter.gd`, `player_card.gd` |
| U4b ✅ | **Grandma: Masterpiece**. `Paintbrush` follows her right forearm; `PaintStroke` draws the rainbow band along the tip's path; `PaintBlob` raycasts its arc like `NerfDart` and leaves a `PaintSplat`. Blinding is `Fighter.paint_blind()` (`PAINT_*` constants): a paint mask over the face, steering via `_blind_steer()`, no pickups. New look options: `hair_style = "bun"`, `outfit = "jumper"`, `shoe_style = "oxford"`, `glasses`, `girth`. Sounds: `python3 tools/audio/gen_audio.py grandma` | `ultimates/masterpiece.gd`, `fighter.gd`, `puppet_3d.gd`, `fighter_portrait.gd` |
| U4c ✅ | **Grandpa Jan: Sidecar Sunday**. `Motorbike` is a Node2D (not a physics body) that rolls along the ground with rays, hops and falls; the sidecar is a child drawn in front of the rider. Jan's body follows the saddle with its collision mask off (still on the fighter layer, so he can be hit off). `TyreTracks` follows a run-over fighter's torso. New look options: `hair_style = "fringe"`, `beard`, `outfit = "crewneck"`. Also new: `FighterStats.id` (Grandma is shown as "Ans" but her files are `grandma`). Sounds: `python3 tools/audio/gen_audio.py jan` | `ultimates/sidecar_sunday.gd`, `puppet_3d.gd`, `fighter_portrait.gd` |
| U4d ✅ | **Ivar: Screamer**. `PowerBall` (inside `screamer.gd`) is a Node2D like `NerfDart`: it checks fighters by distance in small sub-steps along its path and raycasts the level and props, banking off with `Vector2.bounce()`. The aim line reuses `LightningSlipperUltimate.AimLine`. New look options: `hair_style = "buzz"`, `outfit = "raglan_tee"` (with `sleeve_color`: short sleeves over bare arms), `watch`. Sounds: `python3 tools/audio/gen_audio.py ivar` (voice, `ball_kick`, `crowd_cheer`) | `ultimates/screamer.gd`, `puppet_3d.gd`, `fighter.gd`, `fighter_portrait.gd` |
| U4e ✅ | **Janna: Kitty Attack**. `Kitty` (inside `kitty_attack.gd`) is a Node2D the ultimate steers: it falls onto the ground with a ray and leaps in a fixed arc to the target's locked position, catching anyone it touches on the way. `Hearts` is a little self-freeing heart burst. Janna keeps control after the summon (`blocks_input()` is overridden). New look options: `hair_style = "ponytail"`, `outfit = "dress"` (short puffed sleeves in `sleeve_color` over bare arms; a "flare" mesh for the skirt). Sounds: `python3 tools/audio/gen_audio.py janna` (voice, `meow`) | `ultimates/kitty_attack.gd`, `puppet_3d.gd`, `fighter.gd`, `fighter_portrait.gd` |
| U4f ✅ | **Johan: Grand Finale**. `Wand` follows his right forearm like `Paintbrush`; `MagicCircle` raycasts down onto whatever is under it; `Piano` (inside `grand_finale.gd`) is a Node2D that falls in a column and crushes any fighter part it passes, then a shockwave on landing and a shape query that smashes props. New look options: `hair_style = "short"`, `outfit = "jacket"`. Sounds: `python3 tools/audio/gen_audio.py johan` (voice, "Abracadabra!", `piano_crash`) | `ultimates/grand_finale.gd`, `puppet_3d.gd`, `fighter.gd`, `fighter_portrait.gd` |
| U5 ✅ | **Audio**: `ult_ready`, `ult_start`, `thunder`, `zap`, `sneeze_build`, `sneeze`, `sniff`, `fuse`, `fuse_tick`, `kaboom`, `roar`, `frost_poof`, `ult_voice_<id>` (`python3 tools/audio/gen_audio.py ult` makes just these) | `tools/audio/gen_audio.py` |
| U6 | **Family playtest + tuning**: meter gain, launch strength, how often ultimates happen per match. Bots (M9) fire their ultimate when ≥2 enemies are in its area | data `.tres`, the constants at the top of each ultimate |

**Not done yet:** the **Ultimates: on / off**
setting, a tiger roar for the tiger's hit voices (she still meows), and weapons swinging at Kai's crate (only fists and kicks shove it).

**Open questions:** should the meter carry over between rounds (current plan) or reset each round with faster gain?
Should a full meter be visible to the other players
(current plan: yes, so they can play around it)?

---

## 4. Weapons & pickups (suburban-themed)

Weapons spawn from the sky in crates every 6–10 s (Stick Fight style). They have limited
ammo or durability. Every weapon can also be **thrown** for damage when empty.

### Melee
| Weapon | Behaviour |
|---|---|
| Frying pan ✅ | Overhead swing, big launch, loud *BONK*. Later: reflects bullets |
| Towel ✅ | A twisted striped beach towel on a floppy rope sim (gripped in the fist, cloth stiffness, flaps when thrown). Wind up, then it unrolls along the aim and the tip cracks. Long reach, short pop. Always snaps the butt (target turned away: "THWAP!", yelping hop with legs pedalling, red welt, steam) or the groin (facing: "OOF!" + stars, doubles over knock-kneed and trembling, clenched grimace); the victim clutches the spot |
| Guitar ✅ | An acoustic guitar swung overhead by the neck. Each hit strums the next chord of C–G–Am–F (9 dmg, a small push): the target goes stiff as a board, arms pinned, and wobbles like a plucked string for 1.25 s, eyes wide and teeth chattering, with music notes flying off. It cracks with every hit; the third smashes it over their head (16 dmg, big launch, a crash of snapping strings, splinters), and they wear the broken body round their neck for 3.5 s with notes circling instead of stars. Thrown, it strums too; a guard gets a dead-string thud. Sounds: `gen_audio.py guitar` |
| Baseball bat | Slow, huge knockback. A charged swing hits a "home run" |
| Garden rake | Long reach. If dropped tine-side up, stepping on it smacks you in the face |
| Pool noodle | Zero damage, massive knockback. A troll weapon |
| Spatula (BBQ) | Flips enemies upside down, launching them upward |

### Ranged
| Weapon | Behaviour |
|---|---|
| Super Soaker ✅ | A pump-action water gun (was: water pistol). Hold attack for a steady stream you keep aiming with up / down: about 2 HP a second (never a KO), but it shoves whoever it hits along at ~115 px/s (you can walk into it, slowly), so it's deadly near an edge. After ~1 s of it they're **soaked** for 5 s: dripping, shiny, hair flat, little grip, and turning hard can land them on their bum. A guard keeps you dry. Sprayed straight down in the air it holds you up for ~1.5 s. 3 s of water, shown in the see-through tank; the pond at Thuis (`Level.ponds`) fills it again. Empty: one dribble ("pfrt."), then attack throws it. The stream is `WaterStream`, the effect `Fighter.spray()`. Sounds: `gen_audio.py soaker`. **Snowball hates water**: five droplets soak her and she shoots into the air, away from the stream, hissing and puffed up like a toilet brush, dropping what she holds (the snow tiger doesn't care). **On ice** (any floor with less `floor_grip()`: the rink, Grandma's ditch) a soaked fighter freezes solid, mid-movement, in a block that slides when it's sprayed or shoved, for 1.4 s; button presses chip at it and a heavy hit smashes it. Then dry, and 4 s safe (`Fighter.freeze_solid()`) |
| Garden hose | Continuous push stream. You can spray people off ledges |
| Nerf blaster ✅ | Six suction-cup foam darts (orange pips on top show what's left). Fast, almost straight: a light flinch (3 dmg, 5 on the head with a "BOOP!"), never a launch. Darts stick to whoever or whatever they hit, then drop off and fade; a guard swats them away. Empty: one dry "click.", then attack throws it. An empty blaster on the floor poofs after 4 s |
| Leaf blower | Cone of wind. Also launches you if aimed down (recoil jumping) |
| Firework rocket | Slow, explosive, big ragdoll launch |
| Snowball launcher | Freezes the target for 1 s (also a joke about the cat) |

### Throwables
| Item | Behaviour |
|---|---|
| Slipper ✅ | The attack button throws it. Fast, knocks the target down, then lies on the floor to pick up again |
| Tomato soup ✅ | A steaming pan from Grandma (`Soup`), every 25–40 s of fighting, announced with a banner. Attack drinks it (0.8 s, a big hit knocks it out of your hands): 9 s of 1.4x speed, 1.4x damage and 1.35x knockback with fists, feet and weapons, not ultimates (`Fighter.soup_up`). Thrown it's a hot SPLOSH! (10 dmg) and the soup is gone. None in sudden death |
| Irish coffee ✅ | Oma's (`IrishCoffee`), every 30–45 s of fighting. Drunk or thrown like the soup, but it gives 9 s of 1.55x speed, 1.2x jump speed and 0.65x knockback taken (`Fighter.coffee_up`), with a cosmetic hic. None in sudden death |
| Garden gnome | Heavy, bounces |
| Water balloon | Splash area push |
| Rubber duck | Squeaks. Does nothing but is hilarious |

### Pickups (from the concept art)
- **First-aid kit**: +40 HP
- **Soda can**: a short speed boost (and a burp)

---

## 5. Levels

Single-screen arenas with platforms, kill zones (fall off the screen) and one signature gimmick each.

**Platform spacing rule:** every fighter has at least a double jump. A single jump rises about 80 px,
so neighbouring platforms sit **≤ 70 px apart vertically** (one single jump). The highest spots need
a double jump (≤ 140 px). Nothing in a level may need Snowball's triple jump. That's a bonus, not a requirement.

| # | Level | Gimmick |
|---|---|---|
| 1 | ~~**Suburb Street** (concept_level)~~ **removed** | A central wooden bridge, porch decks on both houses, a chain-link mesh walkway. **A car drives down the street** under the bridge every ~30 s and knocks fighters flying |
| 2 | ~~**Backyard BBQ**~~ **removed** | At sunset under string lights. A **trampoline** (bounces you ~190 px up), a **pool** that slows you and holds you up (you can always jump out; no lethal deep end yet), a **grill** that sears you if you're knocked or jump into it — walking past is safe (7 damage, a pop into the air, smoke + "SIZZLE!"), a treehouse deck, the shed roof and a pergola |
| 2b | **Restaurant Mizo** ✅ first pass | The family's sushi place (an old white Dutch house), as a dollhouse cut-away. Outside: brick pavers, the facade's window awning, a street lamp with blue road signs, the oval Mizo sign on its iron bracket and the roof gutter, with the canal off the left end. Inside: oak tables, woven pendant lamps that swing when you barge through them, the Mizo logo over the bar. The **sushi belt** on the bar carries anyone standing on it (and ragdolls, weapons, plates) toward the kitchen at 70 px/s. The **flambé wok**: every 7–11 s the chef tosses it (1.4 s of glow, sizzle and licking flames), then a pillar of fire roars up to the hood for 0.7 s: 10 damage, scorched, launched up and back toward the dining room (never over the kitchen wall). It reaches the bottle shelf above too |
| 2c | **'t Padland** ✅ first pass | The kids' primary school in Venhuizen, outside (from the photos): the low red-brown brick school with its navy cladding band, white window strip and tall navy entrance gable (puzzle-piece stickers on the door, red bike racks, blue downpipes, the round teal sign), the grey tiled schoolyard and the sand playground with the brick ruins (a wall with an arch, the cone-topped kiln tower inside its round wall), the blue somersault bars and the climbing frame (red/yellow decks, rope net, slide, fireman's pole). **Recess football**: every 14–20 s the bell rings ("PAUZE!", an arrow blinks at the side it comes from) and 1.4 s later a football bounces across the whole yard in ~45 px hops: 8 damage and a knock-over to anyone it touches (and 18 to props). Platforms: the low roof, the gable roof, the door canopy, the bars, the arch, the frame's three decks, the kiln ring and the cone's tip |
| 2d | **Padland Classroom** ✅ first pass | Inside, as a cut-away: the hallway (coat hooks, the hat shelf, coloured lockers) and the classroom (three desk groups, the teacher's desk, the tall cupboard, the digibord, the letter line). **Loose TL lamps**: the three ceiling lamps are platforms. Every 8–12 s one flickers and buzzes ("BZZZT!", 1.3 s), then a chain snaps ("KRAK!") and it swings down on the other like a bat (a damped rod pendulum), dumping whoever stood on it and batting anyone in its arc (up to 9 damage, less near the hinge). 2.4 s later it's hoisted back up |
| 2e | **IJsbaan Venhuizen** ✅ first pass | The ice club's rink at Christmas (from the photo): a frozen field under a grey sky, snowy banks, white flags, floodlights, bare trees, the church spire over the village and the greenhouses, little skaters gliding at the far end, orange cones, benches with bags and sledges, and snow falling. Christmas: a big tree in the middle of the rink (its star is the top platform) with presents under it, fairy lights everywhere, the clubhouse (wreath, "IJSCLUB VENHUIZEN") and the koek-en-zopie stand. **Slippery ice**: the rink floor has a `"traction"` meta (0.15, `Fighter.traction()`): you speed up and slow down slowly and glide up to 1.2× your run speed, flinches slide you a long way, and turning hard faster than 110 px/s can put you on your bum (`Fighter.slip()`, a short pratfall, no damage). Ragdolls slide too (friction 0.02). **Snowballs**: three snow piles (both banks and the snow ridge) always keep a snowball ready (a new one 1.4 s after one is taken). Attack throws it: 4 damage and a push, no knockdown (`SnowballWeapon`); on the ice a few in a row slide someone off the rink. Dropped ones melt after 7 s. Platforms: the clubhouse roof, the stand's canopy, the snow ridge, two banners, two floodlight heads and the star |
| 2f | **Grandma's House** ✅ first pass | Grandma's house in Hem (from the photos) in winter: the brick house with the green wooden upper storey and wide white gable boards, the red van under the pergola, the garden with the bare cherry tree (bird feeder, robin) and the mosaic garden ball, the tall hedge, the narrow ditch frozen over, the iron farm gate and the flat snowy polder with pollard willows. Lit windows, a candle arch upstairs, lights under the gable, snow falling. **Frozen ditch**: it lies in a dip between snowy banks (sloped ground: `_add_ground` takes a surface polyline), and its ice has the `"traction"` meta (0.15). **The sled** (`Sled`, `scripts/levels/sled.gd`): stands on the snow heap in the meadow; Pick up (empty-handed) next to it to sit on it. Its own physics along the floor: gravity down slopes, a little friction on snow, almost none on ice, takes off over a lip. Stick pushes off (up to a walk) and turns it when slow, down brakes, jump hops it (in the air: bail out), attack punches, Pick up gets off, Special gets off and fires. Faster than 130 px/s it rams whoever is in front (a heavy hit, 6–20 damage with speed) and smashes props. A heavy hit or KO knocks the rider off; an empty sled can be punched or kicked into someone. The ditch is a half-pipe. **Droppie** (`Droppie`, `scripts/levels/droppie.gd`): grandma's black cat sits, washes, naps and hops between her spots; anything rushing at her (faster than 220 px/s) makes her hiss and flee to a high spot; stand still next to her and Pick up to pet her (+6 HP, every 10 s). Snow piles in the garden and the meadow. Platforms: the van roof, the pergola, the flower box, the dormer, the gable ridge, a cherry branch, the gate's top bar |
| 2g | **De Speeltuin** ✅ first pass | A Dutch neighbourhood playground on a sunny summer day (from the photos): brick terraced houses with dark tiled roofs, dormers and solar panels, a church spire, a tall poplar and a weeping willow, white lamp posts (one with party balloons), parked cars, a bench, bark under the swings, a paved path with a traffic-training line, red rubber under the climbing wall. All the toys are rides (`PlaygroundRide`, `scripts/levels/playground_ride.gd`, the shared base): Pick up (empty-handed) grabs on; the body stops touching the level and the others; **Kick** = a two-footed kick out in front (7–16 damage and a heavy launch, harder the faster you go), **Punch** = the **Superman punch**: let go and fly fist first with the ride's speed plus a push (the stick aims it: none = a slight dive, down = steep dive, up = higher); the first fighter the fist/head/body reaches takes 9–18 and a big launch (`SupermanFlight`, itself a short `Fighter.ride`); Pick up lets go, Special lets go and fires the ultimate. **Zipline** (`Zipline`): a cable from the blue start tower (deck + step) down across the whole stage to an end post; hang from the T-handle and whizz down (gravity ×1.7 along the cable, up to ~560 px/s), swinging under the trolley (a pendulum driven by its acceleration); slams into the rubber buffer at the end; stick pumps the swing, or pulls you back up hand over hand when slow; Jump lets go with a hop. An empty trolley coasts to a stop and is pulled back up to the top. **Swings** (`PlaySwing`, ×2): sit on one, rock the stick to pump it up to ~75°, Jump launches you off; an empty swing punched or kicked swings and bonks whoever it hits (4–12). **Draaischijf**: the blue-and-yellow spinning disc (a one-way platform with a `"conveyor"` meta that follows its spin); punches, kicks and thrown things on its rim spin it up; above 2.8 rad/s standing on it makes you dizzy, above 4.0 it flings you off ("WHEEE!", 3 damage, a heavy launch credited to whoever spun it). **Climbing wall** (`ClimbingWall`): up/Jump climbs, down climbs down, over the top onto the frame's bar; Jump + away leaps off; Kick is a mule kick behind you; Punch pushes off the wall into a Superman punch. Sounds: `python3 tools/audio/gen_audio.py playground` (`zip_whirr`, `chain_creak`) |
| 2h | **Thuis** ✅ first pass | Home (from the photos), on a grey-and-blue Dutch summer day: the pond with two weeping willows, reeds, ducks and a wooden jetty; the little arched bridge (grey pavers, blue mesh railing, steel handrail, concrete bollard balls); the herringbone klinker street with the row of green and grey klikos; the red-brick corner house (dark tiled hip roof with a skylight, white window frames, the white bay window with its striped awning, the dark front door with a climbing rose, round clipped shrubs and a variegated standard), the garage and the red Toyota in the drive. **Pond**: water like the BBQ pool (slows you, holds you up, you can always jump out); splashing in scares the ducks ("KWAK!"). **Rope swing** (`Thuis.RopeSwing`, a `PlaySwing` with a rope and a round wooden seat) hangs from the willow at the end of the jetty: swing out over the pond and jump off onto the bridge. **The kliko** (`Kliko`, `scripts/levels/kliko.gd`, a `Sled` subclass on two wheels): climb in and scoot it along (up to 165 px/s, enough to ram), faster down the bridge; rams people and props; rolled into the pond it sinks ("PLONS!") and comes back. **Bouncy awning**: launches you up to the gutters and the roof ridge. **The red car**: every 18–26 s (first at 9–13 s) it beeps ("PIEP PIEP!") and reverses out of the drive along the street up onto the bridge, waits, honks ("TOET TOET!") and drives back in; whoever it reaches is run over (8–16 damage, a big launch), it smashes props and shoves the kliko; its roof and bonnet are moving one-way platforms you can ride. Platforms: the jetty, a willow branch, the maple's branch, both gutters, the skylight, the ridge, the garage roof, the awning, the car. Sounds: `python3 tools/audio/gen_audio.py home` (`car_beep`, `quack`) |
| 3 | **Rooftops** | Sloped roofs you slide on, a chimney, and gusts of wind that push everyone sideways |
| 4 | **Garage** | Swinging lights, a moving garage door and a car lift platform that rises and falls |
| 5 | **Kitchen (tiny mode)** | Everyone is tiny on a giant counter: a toaster that launches you, a hot stove and a sink |

**Level framework ✅:** every stage is a `Level` (`scripts/levels/level.gd`): its scenery, platforms (`add_platform`,
`add_deck`), spawns, kill rect, camera bounds, weapon drop range, gimmicks (in its own `_physics_process`) and how it
lights the fighters (`light_dir`, `rim_color`, `ambient`, fed to the sprite shader). `Game.LEVELS` lists them; the
character select picks one (the stage bar cycles Restaurant Mizo / 't Padland / Padland Classroom / IJsbaan Venhuizen / Grandma's House / De Speeltuin / Thuis / Random); `Game.level_id`.
Stages: `restaurant_mizo.gd`, `padland_schoolyard.gd`, `padland_classroom.gd`, `ijsbaan_venhuizen.gd`, `grandma_house.gd` (`--level oma`), `playground.gd` (`--level speeltuin`), `thuis.gd` (`--level thuis`). Debug: add `--level mizo` (or any stage id) to the screenshot / sim commands;
`sim_runner.gd -- mizo --level mizo` checks the belt and the flambé.
`sim_runner.gd -- school --level padland` (or `klas`) checks the recess football / a falling TL lamp and an extinguisher and brick burst.
`sim_runner.gd -- ijs --level ijsbaan` checks gliding on the ice and a snowball hit sliding the target.
`sim_runner.gd -- sled --level oma` rides the sled down the snow heap, rams P2 and swings through the ditch; `-- droppie --level oma`
pets the cat and then startles her (screenshot modes `sled` and `droppie` show the same).
`sim_runner.gd -- zip_kick --level speeltuin` (or `zip_super`, `swing`, `wheel`, `wall`) rides the zipline into P2 and kicks (or Superman punches), pumps a swing and jumps off, spins the disc until P2 is flung off, climbs the wall (screenshot modes `zip_kick`, `zip_super`, `swing`, `wall` show close-ups).
Screenshot modes `kliko`, `car`, `awning`, `rope` (`--level thuis`) ride the kliko into P2, ride the car's roof while it runs P2 over, bounce off the awning onto the roof, and swing off the rope over the pond (each logs its state).
**Usables:** a level node in the `"usables"` group with `can_use(fighter)` / `use(fighter)` is what Pick up does when there's no
weapon in reach (the sled, Droppie, the playground's rides). **Rides:** `Fighter.ride` (a `Sled`) takes over the controls (`steer`), carries the body
(`carry`, after the pose) and poses it (`pose_overrides`); the standing spring is off while riding.
A floor body with a `"traction"` meta (0..1) is slippery: it scales the ground acceleration (`Fighter.traction()`).
A floor body with a `"conveyor"` meta (px/s) carries the fighters standing on it (`Fighter.floor_speed()`); give it a matching
`constant_linear_velocity` so ragdolls and weapons ride it too.

Each level also has **destructible props** (fences, crates) and **physics props** (bins, balls) to make the chaos more emergent.

### 5.1 Destructible props ✅ first pass
A `Destructible` (`scripts/levels/destructible.gd`) is a solid prop: you stand on it, it blocks you, weapons
clatter onto it, and enough damage smashes it into debris. Props are part of the level, so they come back at the
start of every round (`Level.reset_round()`, called by the arena).

| Kind | Size | HP | Breaks into | Extra |
|---|---|---|---|---|
| **Crate** | 24×24 | 40 | planks and splinters, "CRASH!" | 60 % chance a weapon pops out |
| **Trash bin** | 18×26 | 30 | the lid flies off, trash spills, "CLANG!" | |
| **Picket fence** | 30×18 | 20 | pickets, "SNAP!" | An edge guard: walks stop at it, a launch smashes through it (and still rings you out) |
| **Flower pot** | 14×14 | 8 | shards and soil | One good hit |

**What damages a prop** (HP is in the same units as fighter damage):
- A punch or kick: the fighter's `punch_damage × move.damage` (Kai needs 5 punches for a crate, Chris 3). Attacks
  find a prop through its `Hurtbox`, a body on the new `PROP_LAYER` (8) that reaches 6 px past the solid shape (so a
  chest-high punch still connects with a crate that only comes up to the chest). The fist uses a direct shape query
  (`Fighter._props_at_fist`): a limb's Area2D doesn't report static bodies.
- A weapon swing: the weapon's hit damage (`Weapon._hit_circle` also queries `PROP_LAYER`).
- A thrown weapon: `throw_damage × 2` on impact.
- A fighter flung into it: `speed × 0.1` from 380 px/s up (a 400 px/s launch smashes a crate). Sideways speed always
  counts (running tops out at 170); a fall only while ragdolled, so landing on a crate from a double jump is safe.
  When it breaks, the fighter keeps flying at 75 % speed: they go through it, not bounce off.
- Blasts (`Level.blast`): Kai's BOOM breaks everything in its radius, Chris's sneeze wave smashes the props in front of
  him (60 damage, less further out), and the lightning slipper's bolt hits props within 40 px for 42.

**Feel:** each hit shakes the prop, flashes it, chips off a few bits, shows cracks as HP drops, and plays a hit
sound. Breaking it bursts debris (cheap drawn chunks that bounce on the prop's floor and fade, no physics bodies,
so it's fine on the Deck), dust, a comic word and a small screen shake.

**Placement:**
- Restaurant Mizo: a bin on the street, a plant pot each side of the front door, a fish crate in the kitchen.
- 't Padland: a bin and a school bag by the bikes, two crumbling brick piles on the sand, a lost-property box by the climbing frame.
- Padland Classroom: an extinguisher in the hall and one by the teacher's desk, the lost-property box, two school bags, a bin.
- IJsbaan Venhuizen: a snowman on each bank, a bin by the clubhouse, two presents under the Christmas tree.
- Grandma's House: a firewood crate by the house, the bin, a snowman in the garden and one on the snow heap, a cone on the ice.
- De Speeltuin: a toy crate by the tower, a school bag on the grass, the bin by the bench, two traffic-training cones.
- Thuis: a moving box out with the klikos, two flower pots by the front door, a crate by the garage (the car smashes whatever is in its way).

**Winter props:** a **snowman** (20×34, 16 HP, "PLOF!") falls apart into 3 snowballs (a `SPECS` `"snowballs"` count);
a **Christmas present** (18×16, 10 HP, "CADEAU!") always has a weapon inside.

**School props** (they either pay out weapons or hurt whoever's close; a burst never hurts the fighter who smashed it,
gives them the meter, and also blasts nearby props through `Level.blast`):

| Kind | Size | HP | Extra |
|---|---|---|---|
| **School bag** | 16×18 | 10 | 75 % chance of a weapon; pencils and books spill out |
| **Lost-property box** ("GEVONDEN VOORWERPEN") | 26×20 | 14 | Always drops a weapon; gloves and socks fly out |
| **Fire extinguisher** | 10×24 | 12 | Bursts into a cone of foam the way it was hit: up to 12 damage and a launch within 84 px in front (a guard halves it) |
| **Brick ruins** | 30×22 | 45 | Crumble: up to 10 damage and a launch to everyone within 56 px |

A prop's `SPECS` entry can carry a `"burst"` (`radius`, `damage`, `knock`, `cone`, `fx` colour) for this.

Debug: `godot --headless --script res://scripts/debug/sim_runner.gd -- props --level thuis` (Kai punches a crate to
bits, Chris is flung through the props, then the round reset restores them, logging every
prop's HP), and `godot --path . --script res://scripts/debug/screenshot.gd -- arena out 3 props prop=0 --level thuis`
(a close-up of one prop: intact, worn, then smashed).

Next: physics props (bins and balls you can kick around, from the line above), a crate that's also a weapon
spawner in the sky drop, and props on the later stages (the garage's paint cans, the kitchen's cereal boxes).

---

## 6. Technical architecture (Godot 4.3+, GDScript)

### 6.1 Active ragdoll fighter: the biggest technical risk, so prototype it first
Each fighter is built from **segmented pixel-art parts** (cut-out style):

```
Fighter (Node2D)
├── Torso        RigidBody2D  (the "root" body, input forces applied here)
├── Head         RigidBody2D  ─ PinJoint2D → Torso
├── UpperArm_L/R RigidBody2D  ─ PinJoint2D → Torso
├── LowerArm_L/R RigidBody2D  ─ PinJoint2D → UpperArm
├── UpperLeg_L/R RigidBody2D  ─ PinJoint2D → Torso
├── LowerLeg_L/R RigidBody2D  ─ PinJoint2D → UpperLeg
├── HandSlot     Marker2D     (weapon attaches here)
├── GroundRay    RayCast2D
└── FighterController (script)
```

- **Standing up:** each frame, apply a PD-controlled torque to every limb toward
  the target angle from a lightweight "pose" (idle / run cycle / punch / jump).
  That's the active ragdoll: limbs *try* to follow the animation but get pushed around by physics.
- **Balance:** keep the torso upright with a strong torque + extra upward force while grounded.
- **Stiffness value (0–1):** high while in control, then drops to 0 when stunned or KO'd so the body goes limp.
  It recovers after a stun timer.
- **Movement:** apply horizontal forces/velocity to the torso, and do jumps as impulses.
- **Hits:** apply an impulse at the contact limb, with damage based on relative velocity + weapon stats.
- **Collision layers:** a fighter's own limbs don't collide with each other.
  Fighters collide with the world, other fighters and weapons.
- **Snowball** uses the same system with a quadruped rig (4 legs, tail as a 2-segment chain) ✅ built:
  `CatFighter` (`scripts/fighter/cat_fighter.gd`, picked by `rig = "cat"` in the `.tres`). The front legs reuse
  the arm part names, so weapons and hits work unchanged. **Attack = scratch** (the paws take turns; she rears up to
  swipe and leaves claw marks). **Kick = bite** (a hiss, then a lunge with the head: "CHOMP!"). Both count toward
  the 3-hit combo. Turning around mirrors the whole rig and re-pins the joints, so the head stays in front.
  The eye you see is amber facing right and blue facing left.

*Fallback, if active ragdoll feels too uncontrollable:* use a hybrid. A CharacterBody2D
with animated sprites while in control, which swaps to a full ragdoll on big hits or KO
and back again on recovery. Decide by the end of Milestone 0.

### 6.2 Project structure
```
fam-fight/
├── project.godot
├── assets/
│   ├── sprites/{fighters,weapons,levels,ui,vfx}/
│   ├── audio/{sfx,music,voices}/
│   └── fonts/
├── scenes/
│   ├── main/            Main.tscn (boot, scene switching)
│   ├── menus/           Title, CharacterSelect, Results, Settings
│   ├── fighters/        Fighter.tscn (base), Kai/Snowball/Chris/Philas.tscn (inherited)
│   ├── weapons/         Weapon.tscn (base) + one scene per weapon
│   ├── pickups/
│   ├── levels/          Level.tscn (base) + one per arena
│   └── ui/              HUD, PlayerCard
├── scripts/
│   ├── autoload/        Game.gd (match state), InputManager.gd, Audio.gd
│   ├── fighter/         Fighter.gd, RagdollPose.gd, FighterStats.gd (Resource)
│   ├── weapons/         Weapon.gd, MeleeWeapon.gd, RangedWeapon.gd, Throwable.gd
│   └── levels/          Level.gd, WeaponSpawner.gd, hazards/*
└── data/
    ├── fighters/*.tres  (FighterStats resources: mass, speed, hp, special…)
    └── weapons/*.tres   (WeaponData: damage, knockback, ammo, fire rate…)
```

### 6.3 Key systems
| System | Notes |
|---|---|
| **InputManager** (autoload) | Maps devices to players: join by pressing A on any pad. Supports 2 keyboard players. Creates per-player actions at runtime (`p1_jump`, …) |
| **Game** (autoload) | Match state machine: `CharacterSelect → RoundStart (3-2-1) → Fighting → RoundEnd (slow-mo on last KO) → next round / Results` |
| **Data-driven stats** | `FighterStats` and `WeaponData` as `Resource`s, so balance can be tuned in the inspector without code |
| **WeaponSpawner** | Weighted random crates dropped from spawn points, with a max of N weapons on the map |
| **Camera** | Camera2D that tracks the bounding box of living fighters, with screen shake on big hits. Zoom is clamped between 1.8 and the zoom that shows the level's whole `view_rect` (keep it 16:9) |
| **Juice** | Hit-stop (40–80 ms freeze), screen shake, impact sprites, dust particles, slow-mo final KO, and character voice barks |
| **AI bots** ✅ built | `Bot`: a simple state machine (seek weapon → approach → attack → avoid edges), so you can play with fewer than 4 humans. Easy / normal / hard is `Bot.skill` (`Settings.CPU_SKILL`); `sim_runner.gd -- bots skills=normal,hard` measures it |
| **Match rules** ✅ built | `RulesMenu` (Rules or Taunt on the character select), saved by `Settings`: rounds to win, weapon drops, ultimates, comeback gift, sudden death, CPU level |
| **Comeback gift** ✅ built | A rule, on by default. Lose 3 rounds in a row (2 in a first to 3, never in a first to 1) and a `ComebackGift` lands next to you with a golden weapon: `GoldenPan` (huge launch, 3 hits), `GoldenSlipper` (homes in and flies back, 3 throws) or `MegaSoaker` (2x push, 2x water). One present a round, for the side with the longest losing streak, then the fewest wins; in a team, for whoever was knocked out first. A draw changes nothing (`test_arena.gd`, `_player_to_help`). Check: `sim_runner.gd -- comeback soon what=golden_slipper` |
| **Sudden death** ✅ built | After 60 s (a rule): weapons rain down, knockback grows, and 20 s later everyone loses 3 HP/s, so a round always ends (`test_arena.gd`, `SUDDEN_*` and `HUNGER*`) |
| **After a match** ✅ built | The finale puts everybody on a podium by rounds won (`VictoryPodium`, equal wins share a place), then `MatchMenu`: next stage, rematch or change fighters. The character select remembers everyone's picks |
| **Online** (stretch) | Physics ragdolls are hard to sync, so start local-only and consider Steam Remote Play Together instead of netcode |

---

## 7. Platforms: PC + Steam Deck

| | PC (Windows) | Steam Deck |
|---|---|---|
| Export | Windows Desktop (x86_64) | **Native Linux export** (x86_64). The Windows build via Proton works as a fallback |
| Resolution | Native: 1080p, 1440p, 4K (rendered sharp at any size) | 1280×800 (×2, letterboxed) |
| Input | Gamepads + 2-player shared keyboard | Built-in controls = P1, plus extra pads over Bluetooth/USB for P2–P4 |
| Performance target | 60 fps | **Locked 60 fps on battery**. Cap ragdoll limbs and active particles, and test on real hardware early (from M2) |

Steam Deck checklist ("Deck Verified"-style):
- Every menu works with a gamepad only. The keyboard and mouse are never required.
- Button prompts show Xbox/Steam Deck glyphs, not keyboard keys, when a pad is in use.
- HUD and menu text is readable on a 7" screen (minimum ~8 px font at base resolution).
- The game pauses on suspend/resume and when a controller disconnects.
- Default to fullscreen, with no launcher.

Development happens on the Mac, but the Mac is not a release target.

---

## 8. Milestones

| # | Milestone | Done when… |
|---|---|---|
| **M0** | **Ragdoll prototype** ✅ first pass | One grey-box fighter walks, jumps, punches and falls over in a funny way. *Decide active vs. hybrid ragdoll.* (Built: active ragdoll, test arena, 2–4 players, round loop, hit-stop, camera. Needs a hands-on feel test.) |
| M1–M3 (partly) | Combat + first weapons ✅ in progress | Punch combo, kick, pick up / throw, sky-drop spawner, frying pan, slipper, towel, nerf blaster |
| M1 | Combat core | 2 players on one keyboard can punch, block and knock each other off a test level. HP + KO work |
| M2 | Round loop | 4-player gamepad join, round start/end, scoring, instant restart, basic HUD |
| M3 | Weapons v1 | Sky crate spawner, pick up/throw, frying pan + bat + water pistol + gnome |
| M4 | The family | All 4 fighters with stats + specials (the ultimates, M4b), placeholder art |
| M4b | Ultimates ✅ first pass (needs a playtest) | FAM meter + HUD strip, super-freeze cut-in, and all 4 ultimates (§3.1, steps U0–U6) |
| M5 | Suburb Street (removed) | The first real level in pixel art from the concept, with parallax and the car hazard. (Built: procedural pixel-style art drawn in code: a 4-layer parallax suburb, a bridge with a truss, house balconies, a tree-swing plank. The car hazard is still to do.) |
| M6 | Art & juice pass 🟡 first pass | Final fighter sprites + portraits, VFX bursts, SFX, music, hit-stop, screen shake. (Built: cartoon cut-out fighters in their concept outfits, drawn per body part in code; portraits; HUD player cards; per-character impact bursts, dust, launch streaks, KO blasts; ROUND / FIGHT! / WINS banners. Juice pass 2: synthesized SFX + chiptune music (`Audio` autoload), hit sparks, comic words (POW!/BONK!/K.O.!), swing trails, landing shockwaves, double-jump rings, dizzy stars, facial expressions (blink/shout/hurt/KO), screen flash + zoom punch, confetti, weapon glints, birds/leaves/butterflies, vignette. Voices are formant-synth placeholders.) |
| M7 | Content | The remaining weapons, levels 2–5 and pickups |
| M8 | Menus & polish ✅ title screen, character select with stage picker, controls screen, match-winner finale | Title screen (FAM FIGHT logo), character select with portraits, settings, results screen with silly awards ✅ (`silly_awards.gd`: one for every player, for whatever they did most) |
| M9 | Bots & release | AI bots, a balance pass with the family, Windows + Linux exports, Steam Deck verification |

**First playable target:** M0–M3. That's enough to have the family test whether the core floppy brawl is fun before investing in art.

---

## 9. Open questions
1. Active ragdoll vs. hybrid, to be decided after the M0 prototype.
2. Win condition: last-one-standing only, or also stock/lives modes?
3. ~~Friendly fire / team mode~~ ✅ 2 vs 2 is a match rule. Friendly fire (ultimates included) is a rule of its own, off by default.
4. Art style + pipeline: pixel art (hand-pixel the cut-out limbs in Aseprite) or the cartoon fallback (vector cut-outs)? Decide at M4.

---

## 10. Art tooling
All art is currently drawn in code (`scripts/art/suburb_art.gd` helpers, `_paint_*` functions in `fighter.gd`,
`FighterPortrait`), so there are no image assets yet. Fighter looks (hair, outfit, colours, VFX colour) are in the
`Look` group of each `data/fighters/*.tres`.
**Pixel-art fighters:** Chris, Kai and Philas are drawn from pixel-art sprites instead of code, matching their
character sheets in `concepts/characters/`. `tools/art/gen_fighter_sprites.py`
pixels every body part at 2 texels per game unit into `assets/sprites/fighters/<id>/`: a head per facial expression,
the torso, upper/lower arm and leg, and a front-view `portrait.png` for the select screen and HUD. Each sprite is
centred on its physics body's origin. A fighter uses them when `sprite_dir` is set in its `.tres` (clear it to get the
code-drawn look back). Snowball is pixelled too, from `concept_sneewbal_kitten.jpg`: each cat part is a fill-only
sprite plus a `<part>_ink.png` (the silhouette grown by the outline), and `cat_fighter.gd` puts every ink on one layer
under all the fur, so she reads as one furry shape with one outline. Her heads come twice, `head_<face>.png` (amber
eye, facing right) and `head_<face>_blue.png` (facing left); the front paws swap to `lower_arm_claws.png` while
scratching. The snow tiger has its own set in `snowball_tiger/` (`tiger_parts()`: icy fur, bold forked stripes, a spiky ruff, glowing eyes, fangs, ice claws). In the 3D look (`Puppet3D._build_tiger()`) its stripes taper like a real tiger's: `toon.gdshader`'s `stripe_mode` lays them out in the part's own space, so they run on across the body's meshes. Check it with `puppet_sheet.gd -- out faces --tiger --close 3`. The `_paint_cat_*` vector art is still the fallback. The side-view head and the
expressions are shared (`skull()`, `make_faces()`); each fighter adds their own hair, brows, eye colour and lips. `scripts/fighter/fighter_sprite.gdshader` anti-aliases the texel edges, so the freely rotating
limbs and the zooming camera stay crisp without jaggies or shimmer. It also does the hit flash and the KO grey.
After changing the generator: `python3 tools/art/gen_fighter_sprites.py`, then `godot --headless --path . --import`.

To check the art without playing, render screenshots (needs a window, not `--headless`):
```
godot --path . --script res://scripts/debug/screenshot.gd -- arena out 2.5 four   # 4-player overview
godot --path . --script res://scripts/debug/screenshot.gd -- arena out 4.6 ko     # pan KO, frames out_00..29.png
godot --path . --script res://scripts/debug/screenshot.gd -- select out 1         # character select
```

### Hit reactions
Light hits: a flinch (lean away, hands up to the face, or lurch forward from behind), a "wince" face, the head
whips back. Heavy hits: squash-and-stretch on the head and body, sweat flying off the face, a "hurt" face; a launch
(knockback > `LAUNCH_SPEED`) windmills the arms, bicycles the legs and shows the screaming "launch" face. Dazed
fighters show spiral "dizzy" eyes; getting back up shakes the head off with an "angry" face. The faces are sprites
(`head_wince/launch/dizzy/angry.png`); Snowball has all of them too (her launch face has the huge pupils).

### Lighting
`fighter_sprite.gdshader` adds a rim light on the edge of each body part that faces the stage's light and tints the
body with the stage's ambient colour. `SunLight` (`scripts/levels/sun_light.gd`) draws soft additive light shafts.

Depth: each parallax layer gets a `SuburbArt.haze_material()` (`scripts/art/depth_haze.gdshader`) that blends it toward
the sky's horizon colour and takes out some saturation, more toward the top of the layer, so the far rows sit back
(aerial perspective). Houses have a sunlit roof slope, an eaves shadow and a darker base; decks cast a soft shadow
on what's under them (`cast_shadow = false` for ones hanging in the air, like the swing). Fighters and loose weapons
have a soft contact shadow on the floor below that shrinks and fades the higher they are.
Shared backdrop helpers in `SuburbArt`: `sky()` / `gradient()` (smooth skies instead of hard colour bands), `glow()`
(sun and lamp blooms), a shaded `cloud()` whose lumps vary with its position, and `soil()`, the cut-away earth under
every stage's floor (strata, pebbles, roots) so the bottom of the screen isn't a flat slab.

### Audio
All sounds and music are generated by `tools/audio/gen_audio.py` (numpy + scipy) into `assets/audio/sfx/` and
`assets/audio/music/`. Re-run it after a tweak, then `godot --headless --path . --import`. Variants (`punch_1`, `punch_2`, …)
are grouped under one name, and the `Audio` autoload picks one at random with slight pitch jitter:
`Audio.play("ui_move")`, `Audio.play_at("bonk", pos)`, `Audio.voice("kai", pos, launched)`, `Audio.play_music("fight")`.
To swap in recorded sounds, drop a WAV/OGG with the same name in `assets/audio/sfx/`.
