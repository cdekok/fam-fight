# Fam Fight

A chaotic local party fighter for 2–4 players, made with Godot 4.8. Physics-driven, floppy
fighters brawl across a pixel-art suburb and grab weapons that drop from the sky. See
[PLAN.md](PLAN.md) for the full game design.

**[▶ Play it in your browser](https://cdekok.github.io/fam-fight/)**, or [download it](https://github.com/cdekok/fam-fight/releases/latest)
for Windows, macOS, Linux and the Steam Deck.

![The title screen: the family fighting in the street](docs/screenshots/title.jpg)

| | |
|---|---|
| ![Choosing a fighter](docs/screenshots/character-select.jpg) Nine fighters to choose from | ![A grand piano falling out of the sky at Thuis](docs/screenshots/grand-finale.jpg) Johan drops a grand piano |
| ![Kai starting his ultimate, BOOM!](docs/screenshots/ultimate.jpg) Everybody has their own ultimate | ![A sneeze blowing through a frozen restaurant](docs/screenshots/ice-age.jpg) A Dad Sneeze in an Ice Age round |
| ![Kai and Chris with giant heads](docs/screenshots/wobbly-heads.jpg) Silly rounds: Wobbly Heads | |

## Controls

| Player | Keyboard | Gamepad |
|---|---|---|
| P1 | WASD | Gamepad 1 (the Steam Deck's built-in controls) |
| P2 | Arrow keys | Gamepad 2 |
| P3, P4 | – | Gamepads 3 and 4 |

On a gamepad: A jump, X attack, B kick, Y pick up, RB block, LB special, RT taunt (E and L on the keyboard).
In the menus A picks things too, just like X, and Start works like Enter.

You can change the keys and the gamepad buttons under Settings → Controls. A key that is already in use swaps places. The gamepad
buttons are the same for every gamepad and only change the fight: in the menus A always picks and B always goes back.

**Character select:** press Punch (F, `.` or A) to join, pick a fighter with Left/Right and press Punch again when you're ready.
The match starts when everybody is, or right away with FIGHT! or Enter / Start. On your own you get a computer player to fight.
The line at the bottom always shows what your own keys do.

- **Up** goes to the panels: Left/Right picks a seat, Punch adds a computer player and lets you pick its fighter, Pick up removes it.
  In a 2 vs 2 Up goes to your team first.
- **Down** goes to the match setup: computer players, stage, mode, silly rounds, all rules and FIGHT!. Left/Right moves along them,
  Punch goes to the next choice (or adds a computer player), Pick up to the previous one, Kick goes back to your fighter. On a gamepad
  LB and RB change the stage at any time.
- **The mouse** works too: click a fighter for P1 and click again when you're ready, click an empty panel to add a computer player,
  and the left or right half of its panel to change its fighter.
- Tab (or clicking a stick) shows the table of keys, Esc (or Select) a menu with the settings and the way back to the start menu.
  Kick goes there too when nobody has joined.

**Match rules:** pick Rules (or press Taunt: E, L or RT) on the character select, or Match Rules in the pause menu, to set the rounds to win, weapon drops, ultimates,
the comeback gift, sudden death and how good the computer players are. After a match you can go to the next stage, rematch or change fighters.

**Comeback gift:** lose 3 rounds in a row (2 in a first to 3) and Grandma drops a present next to you. Only you can open it, by
walking into it. There is a golden weapon inside for this round: a frying pan that breaks after 3 hits, a slipper that flies back
to you, or a Mega Soaker. But anybody can knock it out of your hands and take it.

**Picking each other up:** when somebody is seeing stars (after a combo, a knockdown or a parry), stand next to them with empty
hands and press Pick up to lift them over your head. Attack, Kick or Pick up throws them; hold up for a high lob, down for a low
throw. Throw them into somebody else and both go down. Being carried? Hammer the buttons to wriggle free, and whoever
is holding you stumbles. Any hit makes them drop you. Somebody who is knocked out can be picked up too, and makes a fine
missile. In 2 vs 2 you can pick up your teammate any time, and use them as a
bowling ball. They don't get hurt by it.

**Grandma's tomato soup:** now and then a steaming pan of soup drops from the sky, for whoever gets there first. Pick it up and
press attack to drink it: for 9 seconds you run faster and hit harder. The ring around you shows how long it lasts. A big hit
while you drink knocks it out of your hands. Or throw it at somebody, but then it's gone.
But look before you drink: sometimes it's secretly Mom's UNOX soup from a tin, and that costs you health and makes you slower for 6 seconds. It's a duller orange, without
Grandma's leaf of basil on top.

**Oma's Irish coffee:** a glass with whipped cream drops from the sky now and then too. Drink it the same way: for 9 seconds you
run even faster, jump higher and hardly get knocked back, with a hic now and then. It goes together with the soup, if you can get both.

**2 vs 2:** set Mode to *2 vs 2* on the character select (or in the match rules). Press Up, then Left/Right, to switch teams (before locking in),
and Enter / Start fills the empty seats with computer players. The last team standing wins the round. Hits, shots and
ultimates go straight through your teammate, unless you turn Friendly Fire on.

**Silly rounds:** set Silly Rounds on the character select (the purple button, or in the match rules) to *Now and Then*, *Every Round*, *Two at Once* or *Three at Once*, and rounds get a random
effect for everybody: wobbly heads, a shrunken family, moon gravity, frozen floors, hiccups, pinball knockback, too much
coffee or a slipper storm. They are a line each in `scripts/levels/silly_rounds.gd`; add `-- --silly big_heads,tiny` on the command line to try some out.

**The replay:** the hit that decides a round is shown once more in slow motion, close up, before the winner is announced. The game
doesn't film it: it notes down everybody's poses 30 times a second and acts them out again (`scripts/cinema/replay.gd`), so it
costs next to nothing.

**The podium:** after the last round everybody gets a place on it, by rounds won. Equal wins share a place.

**Silly awards:** at the end of a match every player gets one, for whatever they did more than anybody else: falling off,
dancing, eating sushi, losing to the furniture... They are a line each in `scripts/ui/silly_awards.gd`.

## Running from source

Open the project in Godot 4.8 and press F5. Or run it from a terminal:

```sh
godot --path .
```

## Building

The export presets are in `export_presets.cfg`. You need Godot 4.8 with its export
templates installed (Editor → Manage Export Templates).

| Preset | Output | Notes |
|---|---|---|
| `Steam Deck (Linux)` | `export/linux/FamFight.x86_64` | Linux x86_64. The game data is built into the file. |
| `Windows` | `export/windows/FamFight.exe` | Windows x86_64. The game data is built into the file. Not code-signed. |
| `macOS` | `export/macos/FamFight.zip` | A universal app (Intel and Apple Silicon), signed ad hoc only. |
| `Web` | `export/web/index.html` | Built without threads, so it runs on any static host. |

Build one from the command line:

```sh
godot --headless --export-release "Steam Deck (Linux)" export/linux/FamFight.x86_64
godot --headless --export-release "Windows"            export/windows/FamFight.exe
godot --headless --export-release "macOS"              export/macos/FamFight.zip
godot --headless --export-release "Web"                export/web/index.html
```

On macOS, `godot` is `/Applications/Godot.app/Contents/MacOS/Godot`. The `export/` folder is
git-ignored.

### App icon

The icon is drawn in `tools/art/icon.svg`. After changing it, run `tools/art/make_icons.sh` (on macOS, with
`brew install librsvg imagemagick`) to remake the files in `assets/ui/icon/`: `.ico` for Windows, `.icns` for macOS and
`.png` for the web page and the game window.

### Steam library pictures

`tools/art/steam/` holds the pictures for the Steam library (`capsule`, `wide`, `hero` and `logo`), made from the real
fighters by `scripts/debug/steam_art.gd`. After changing the fighters' looks or the logo, make them again:

```sh
godot --path . --quit-after 3000 --script res://scripts/debug/steam_art.gd
```

### Effects levels

Settings → Resolution also works in fullscreen, where it draws fewer pixels than the screen has and stretches them. On *Auto*
(the default) a screen above 1080p drops to 1080p when the game can't hold 60 fps, before the effects are turned down.

Settings → Effects is *Auto* by default: it starts on High and steps down to Medium (no glow, cheaper fighter
outlines) and Low (no screen effects) when the game can't hold 60 fps. Measure with `scripts/debug/bench.gd`. After
changing a stage's art, refresh its picture on the character select with `scripts/debug/stage_thumb.gd`.

### Fighter animation

The fighters are physics ragdolls (`scripts/fighter/fighter.gd`), drawn as 3D puppets (`puppet_3d.gd`). The acting on
top (run cycle, planted feet, follow-through, hit reactions) lives in `puppet_motion.gd`. It is only for show: reach,
timing and knockback come from the physics, so changing it never changes the balance. Each fighter's stance and bounce
is a line in its `STYLE` table, and their walk a line in `GAIT`. The faces live in `puppet_face.gd`: every expression is
a line in `LOOKS`, and `HIT_LOOKS` says which ones a hit can give. `scripts/debug/acting_sheet.gd` renders
walks, hits and faces of all the fighters into one picture.

The heading font is Lilita One, under the SIL Open Font License (`assets/fonts/LilitaOne-OFL.txt`).

### Platform notes

- **Web audio** uses Godot's normal audio engine (`audio/general/default_playback_type.web=0`).
  Godot's default web mode plays sounds through the browser's own audio, which went silent
  with our runtime audio buses and effects. The downside is possible crackling under heavy
  load in a build without threads.
- **macOS** needs `import_etc2_astc=true` in the project settings to build for Apple Silicon.
- **Unsigned builds:** on macOS, players right-click the app → Open the first time (or use
  System Settings → Privacy & Security → Open Anyway). On Windows, SmartScreen asks them to
  click "More info" → "Run anyway".

## Releasing

`.github/workflows/release.yml` builds every platform when you push a tag that starts with `v`,
then attaches the builds to a GitHub release for that tag:

```sh
git tag v1.0
git push origin v1.0
```

The release gets these files, with release notes generated from the commits:

- `FamFight-<tag>-linux-steamdeck.tar.gz`
- `FamFight-<tag>-windows.zip`
- `FamFight-<tag>-macos.zip`
- `FamFight-<tag>-web.zip`

A tagged release also publishes the web build to GitHub Pages, at
`https://cdekok.github.io/fam-fight/`. This needs a one-time setup: in the repo, go to Settings → Pages →
Build and deployment and set Source to **GitHub Actions**. Pages for a private repo needs a paid
GitHub plan, and the published site is public even if the repo is private. The Pages deploy is a
separate job, so if it fails the release still gets its builds.

You can also run the workflow by hand from the Actions tab. A manual run builds everything
and keeps the files as downloads on the run page, but makes no release. To update the Godot
version, change `GODOT_VERSION` in the workflow.

## Playing on a Steam Deck

1. Copy `FamFight.x86_64` to the Deck, for example with Warpinator, KDE Connect, `scp` or a USB
   stick. From a release, unpack the `linux-steamdeck.tar.gz` file.
2. In Desktop Mode, make it executable (Dolphin → Properties → Permissions → "Is executable",
   or `chmod +x FamFight.x86_64`).
3. In Steam, choose Games → Add a Non-Steam Game to My Library → Browse and pick the file.
   Set the file type to "All files" if it doesn't show up.
4. For the icon, open the game's Properties in Steam, click the square next to its name and pick
   `FamFight.png` (in the release download, or `assets/ui/icon/icon.png` here).
5. For the library pictures, use the files in `steam-art/` (in the release download, or `tools/art/steam/` here). In
   Desktop Mode's Steam library, right-click each spot → Set Custom Artwork (or Set Custom Background / Logo):
   - `capsule.png`: the tall cover in the library grid.
   - `wide.png`: the wide cover, shown when it's the game you played last.
   - `hero.png`: the background at the top of the game's page.
   - `logo.png`: the logo on that background. It goes at the bottom left, where the picture leaves room.
6. Back in Gaming Mode it's under the Non-Steam tab. Don't force a Proton version: this is a
   native Linux build.

## Publishing the web build

- **itch.io:** create an HTML project and upload `FamFight-<tag>-web.zip`, or zip the contents
  of `export/web/` yourself with `index.html` at the top level. Tick "This file will be played
  in the browser" and set the viewport to 1280×720.
- **GitHub Pages:** done automatically for each release tag (see [Releasing](#releasing)).
- **Any other static host** (Netlify, Cloudflare Pages): upload the contents of
  `export/web/`. No special server headers are needed.
- **Testing locally:** run `python3 -m http.server 8000 -d export/web` and open
  http://localhost:8000. Opening `index.html` straight from disk doesn't work. Browsers only
  start audio after the first click or key press, and a gamepad only shows up after you press
  one of its buttons.
