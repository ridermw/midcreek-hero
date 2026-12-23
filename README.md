# Midcreek Hero

A pixel art side scroller set in a data center. You play as Max or Jo, technicians who run,
jump, slide, and climb through 10 levels, avoid hazards, and complete
work orders before the service level agreement (SLA) timer runs out.

**[Play in the browser](https://ridermw.github.io/midcreek-hero/)**

Built with Godot 4.7.2, GDScript, the Compatibility renderer, and a single
threaded Web export. All art is generated with MockUI and normalized to pixel
frames. All music and sound effects are CC0; see [audio/LICENSES.md](audio/LICENSES.md)
and [audio/PROVENANCE.md](audio/PROVENANCE.md).

## Build and run

Open `project.godot` in Godot and press F5, or export and preview in a browser:

```sh
godot --headless --editor --path . --import
mkdir -p build/web
godot --headless --path . --export-release Web build/web/index.html
cp web/mobile.js web/mobile.css build/web/
python3 -m http.server 18765 --bind 127.0.0.1 --directory build/web
```

Open `http://127.0.0.1:18765/`. Click the game once to give it keyboard focus;
browsers also start audio only after this first input. Install the matching
Godot export templates before exporting. The `Godot web viewer` workflow
imports, tests, and exports on pull requests, then deploys successful builds
from `main` to GitHub Pages.

Smoke mode plays a level's recorded route through the full game:
`http://127.0.0.1:18765/?route=03` in a browser (the page title reports the
result), or `godot --headless --fixed-fps 60 --path . -- --route=03` on the desktop.

The title screen has a Settings screen with music and sound effect volume
sliders. The volumes are saved with your progress.
Settings also selects Keyboard, Gamepad, or Touch control graphics.
This choice changes the displayed controls, not which input devices work.
Without a saved choice, detected phones use Touch and other devices use Keyboard.

### Explore

On desktop, choose **Explore** below **Start** with the mouse or press Down
and Enter, then scroll to a level. On a phone, turn to landscape, tap
**Explore**, then tap a number from 01 to 10. The Explore label replaces the countdown.
Use the usual movement controls. Hazards cannot hurt you, falls return you
to the last checkpoint or start, and every exit is open without repairs.
Walk past an open door to keep exploring. At the door, press **W** or **Up**,
drag the joystick up, or tap **Up** to return to Explore selection, including
from level 10.

Press Escape or tap Pause to restart or choose **Quit to level select**.
Choose **Back** there to return to the title. **Start** remains the default
campaign. Explore never records results or unlocks campaign levels.

Open How to Play from the title screen for graphical controls and animated
examples of the five original and six expansion work order types. During a level, press Escape and open
How to Play from the pause menu. Back returns to the pause menu without
restarting the level or resuming the timer.
Action hints show one control for the selected display. The control pulses
when an action is needed and stays steady while held. Task status remains
visible when a part is missing or a switch sequence is wrong.

The web loading screen and engine startup use the Midcreek Hero title artwork.
The app icon uses the same pixels centered on a transparent 480 by 480 canvas,
without stretching the logo. Loading progress and startup errors remain visible.

The original sprite viewer is still in `viewer.tscn`. Run its checks with:


```sh
godot --headless --path . --script tests/viewer_test.gd
```

## Cel Shift pixel sprites

The current [sprite set](art/cel-shift/sprites/README.md) contains normal and
hybrid male/female variants, four transparent sheets, and 24 individual sprites.
Normal technicians use real tools without fantasy effects. Hybrids retain the
industrial sword/shield silhouettes and effects.

![Current sprite comparison](art/cel-shift/sprites/preview.png)

## Data hall art test

The `game/world.tscn` scene is the earlier art test: two technicians, local
rack repair, camera tracking, and the cold aisle layers. It requires every
authored clip for both technicians and reports missing artwork instead of
using static sprites. The game itself starts from `game/main.tscn`.

Install the asset-tool dependency and normalize the checked-in environment
sources:

```sh
python3 -m pip install -r tools/requirements.txt
python3 tools/environment_assets.py normalize
```

Use `--layer far`, `--layer equipment`, or `--layer floor` to normalize one
layer. The command keeps `environment/layers/` for the older data hall art
test and writes the runtime cold aisle set under `environment/cold-aisle/`.
Other level sets use `render --set <name> --layer far` or `--layer equipment`,
then `normalize --set <name>`.
It uses nearest-neighbor sampling. Far layers on levels 01 to 10 use 1.0 world
px per texel and are normalized to exactly half of the campaign level height,
so runtime load rejects a far texture whose scaled height does not match the
level. Levels 11 to 15 still draw far layers at 2.0 and the full level height
until they get the same rework. Equipment
layers use 1.0 world px per texel and binary alpha. For levels 06 to 15,
this changes rendered equipment from scale 2 to scale 1, so existing objects
and their horizontal repeat render at half their previous size. The source
compositions are unchanged until art can be regenerated. The floor strip remains
640x96. Source dimensions and transparency must match the layer contract.
`tests/background_perf_probe.gd` measures native rendered background cost at
1280x720 with 120 warm up frames and a 600 frame camera sweep on levels 1, 9,
and 14. Write results with `godot --fixed-fps 60 --path . --script
tests/background_perf_probe.gd -- --output=docs/evidence/background/<name>.json`.
The browser probe is blocked on this host because headless Edge uses software
rendering too slow to measure. `HEIGHT_KNOWN_GAPS` in
`tests/test_asset_pipeline.py` lists the current equipment height failures.
Level 07 now measures 98 world px for floor-connected equipment against the
92 world px limit, so it remains listed. Each entry is strict and must be
removed when new art is generated.

### Background perspective

The camera sits at the hero's eye level, so every layer is sized from one
vanishing point about 62 px above the floor he stands on. Further away means
smaller, closer to eye level and slower:

| Layer | Size (world px per texel) | Floor line | Scroll speed |
|---|---|---|---|
| Hero, platforms, objects | Full | His feet | 1.0 |
| Equipment row | 1.0 | Just behind his feet (6 px above) | 0.8 to 0.9 |
| Far wall or outdoor view | 1.0, half of the old 2.0 | 31 px above his feet | 0.5 |

```text
 vanishing point  --------------------  62 px above the feet
 far wall meets floor  ~~~~~~~~~~~~~~~~  31 px above the feet
 equipment base  ____________________    6 px above the feet
 hero's feet  ======================    floor
```

A layer opts in with `floor_row` (the texture row where its floor line sits)
and `floor_above_feet` (world px) in its `manifest.json`. The space above a
shrunken far picture continues its top edge so the fill meets it without a
visible seam. Levels 01 to 10 follow the rule, and
`tests/background_perspective_test.gd` checks every one. The equipment rows on
levels 01 to 05 are normalized to 320x180 like the other levels, so their racks
are about 100 px tall instead of about 205 px, close to the racks the hero
repairs. Levels 11 to 15 still draw far layers at 2.0, so
`game/background_set.gd` accepts that size only for those five sets and
requires a floor line everywhere else.

Animation source sheets use 512x512 cells. The normalizer uses one fixed
512-to-171 scale and writes 208x208 frames. It reuses the published animation
palette when present, so replacing one clip does not recolor other clips.
An initial generation without a palette selects at most 96 colors.
Invalid palette data fails before frames or previews are replaced.
Ponytail guidance applies only to the woman. The normalizer checks all frame
hashes before it writes files, so duplicate artwork cannot overwrite prior
frames or previews.
After generating and normalizing all clips, run:

```sh
python3 tools/animation_assets.py manifest
godot --headless --editor --path . --import
godot --headless --path . --script tests/world_test.gd
```

Both runtime JSON manifests are included explicitly in Web exports.
Generated source sheets and previews are excluded from Web exports.
Local primary and diagnostic actions face the rack when it is in range.
Run the asset-pipeline regression checks with:

Install ffmpeg on your PATH first. The audio conversion regression test
uses its native Vorbis encoder. CI installs ffmpeg before running this suite.

```sh
python3 -m unittest discover -s tests -p 'test_*.py'
godot --headless --path . --script tests/environment_test.gd
godot --headless --path . --script tests/local_action_test.gd
```

CI also opens the exported resource pack from outside the project directory.
It checks that runtime textures remain available and source-art directories
are absent.
The export gate loads every declared animation frame, gameplay sprite, viewer
sprite, background layer, and audio stream. It also scans the exported art tree
for generated sources, prompts, previews, sheets, and metadata.

`tests/export_budget.json` declares the required published web files and records
an informational size baseline. There is no export size ceiling.
The recorded Godot 4.7.2 release artifact totals 52800035 bytes.
This counts file bytes before HTTP compression, not observed network transfer
or device performance. Additional files and nested directories count too.
Unreadable directories, symlinks, and nonregular files fail the check rather
than disappearing from the total.
The published file list must match the declared runtime files, with `.nojekyll`
as the only optional entry. Update the declaration when a reviewed change
intentionally adds a file.
Report a fresh size measurement when assets or the engine change.
Size growth alone does not fail validation.

```sh
python3 tools/check_export_budget.py build/web
```

Measure a fresh export before the editor scans its output directory.
Editor generated `.import` sidecars are not runtime files and intentionally
fail the published file check; do not exempt them from the upload gate.

## Play

### Campaign expansion status

Ten additional environments are approved for levels 06 through 15.
The [expansion design](docs/superpowers/specs/2026-10-05-campaign-expansion-design.md)
defines their task mapping and compatibility requirements.
Cooling Gallery is playable as level 06. Its upper service gallery contains
cooling controls and leak isolation work. Drain the lower gallery, then return
through it to install the cable. Operations Suite, Fiber Exchange, and Loading
Yard are playable as levels 07 through 09. Fire Response Hall, Pump Station,
and Rooftop Air Handlers are playable as levels 10 through 12. Generator
Courtyard, Facility Approach, and Expansion Site complete levels 13 through 15.
Expansion Site combines all six expansion mechanics. The published game ends
at level 10: the list, unlocking and Explore stop there. The files, art and
routes for levels 11 through 15 stay in the repository, and results an older
save holds for them are kept but not shown.

Finishing level 10 shows its results, then a final screen with total stars out
of 30, the total of the best times for levels 01 to 10, optional work done out
of the total, and one grade from S (every star) to D. If any level is
unfinished, the screen lists it and gives no grade. Once level 10 is finished,
**Final score** on the level list reopens it. It is computed from saved
results only, so the save format is unchanged.
The original five level definitions, routes, and targets remain unchanged.
Cable jobs draw each finished stretch as a heavy blue cable in the spool's
colors. It hangs from both connection points, sags, rests on the floor, bends
over ledges and stays out of solid tiles. It is only drawn, so it never blocks
or hurts the hero. A new stretch drops and settles in about a second; with
reduced motion, or after a respawn, it appears already settled.
`game/entities/draped_cable.gd` draws a draped cable between any two points.
Once the first point is connected, the spool clips to the hero's belt and loose
cable pays out behind him. It drops to the floor, lies along ledges and hangs
down ladders. Walking back over it winds it in. At the next point it becomes
the finished stretch, and at the last point the spool disappears. The loose
cable is only drawn. With reduced motion it follows without falling, and after a
respawn it is redrawn from the last connected point to the hero.
`game/entities/cable_trail.gd` holds it; only points still falling are simulated.

Expansion resources have task labels. Press Repair at a source to collect its
item. If the inventory slot is occupied, the prompt offers an explicit exchange
that returns the previous item to its source. Installed components and partial
cable, fire, and drainage work survive interruptions. Checkpoint restoration
restores resources, task progress, and bound hazard effects together.

Small pickups are drawn 50 to 100 percent bigger so they read on a phone: the
power supply, memory, fuse, filter, seal and spool, with a smaller step for the
extinguisher. The chassis and the hazards keep their size and damage area.
A soft halo marks every pickup and every unfinished job the hero can use now. The
one object the action button would use pulses brighter and faster, and a ring
sets it apart for players who do not see color well. The halo never follows
a work order's sequence, and scenery, finished work and hazards never get one.
When the browser asks for reduced motion, the halos stay still.

A version 1 save with at least one star on level 05 unlocks level 06.
An unlocked but unfinished level 05 does not. Existing scores, settings, and
the selected hero remain unchanged. The level list scrolls to the focused row.

Run their focused checks with:

```sh
tools/godot_test.sh tests/cable_work_test.gd CABLE_WORK_TEST
tools/godot_test.sh tests/rack_work_test.gd RACK_WORK_TEST
tools/godot_test.sh tests/fire_work_test.gd FIRE_WORK_TEST
tools/godot_test.sh tests/service_work_test.gd SERVICE_WORK_TEST
tools/godot_test.sh tests/work_runtime_test.gd WORK_RUNTIME_TEST
EXPANSION_ONLY=06,07 tools/godot_test.sh tests/expansion_route_test.gd EXPANSION_ROUTE_TEST
```

`tests/expansion_route_test.gd` is the gameplay gate for levels 01 to 10 (levels 11 to 15 are paused; run them with `EXPANSION_ONLY`).
It replays each full route and each checkpoint suffix for both heroes. It
requires completion within the SLA and route budget, no added respawns, and
zero hits. After each checkpoint restore it also holds the hero still for 2 s
and requires zero hits. `KNOWN_GAPS` in `tests/expansion_route_test.gd` lists
strict temporary exceptions; it is empty. Set `EXPANSION_ONLY` to comma separated level
numbers to run a group. The full gate exceeds the runner's 60 second limit, so
CI runs it in groups. Remaining work and its status are in [TODOS.md](TODOS.md).

Open the [web build](https://ridermw.github.io/midcreek-hero/) or run
`godot --path .`. The game starts on the title screen. Choose a technician,
then choose a work order. Finish every required task before the SLA timer
reaches zero, then reach the exit door.

| Action | Keyboard | Gamepad |
|---|---|---|
| Run | A and D, or the arrow keys | Left stick or D pad |
| Jump | Space | A |
| Climb a ladder | W or Up, S or Down | Left stick or D pad |
| Slide | C or Shift | B |
| Repair (hold) | E | X |
| Diagnose | Q | Y |
| Pause | Escape or P | Start |

### Phone touchscreen

The web build adds touch controls on phones with a coarse pointer and touch
support. Detection uses the screen size, not the browser name. The short
screen edge must be at most 600 CSS pixels. The long edge must be at most
1000 CSS pixels. Desktop windows and touch laptops keep the existing interface.
Detection runs at page load.

Menus are drawn inside the game, with a 1.25x menu scale for short phone
screens. Taps reach the game buttons and volume sliders directly. An invisible
browser mirror keeps those controls available to screen readers. Rotate to
landscape for both menus and gameplay; portrait shows a notice over the whole
screen.

How to Play follows the control display selected in Settings. Touch shows a
diagram of the joystick, contextual actions, Jump, tasks and Pause. The task
pages demonstrate the actions inside the game.

Touch the left half and drag from that spot to run or climb. Lift your thumb
to stop and hide the joystick. Tap **Move** at the lower left to show direction
buttons instead. Jump stays at the lower right at 1.5x the previous button
size. Slide stays left of Jump, above the work button, and glows near low trays and drones. The work button switches
between Diagnose and Repair as the task changes. Hold Repair at a rack.
Cable sequences show Repair, Diagnose, or Jump. Use Repair at each numbered
switch in order. Multiple fingers can hold different controls at the same time.

The camera looks a little ahead of the hero, eases across when he turns, and
ignores small hops while following falls and climbs quickly. Jumping, landing,
starting, stopping and turning leave small square dust puffs, and a landing
squashes the sprite slightly. A level opens with a short stepped wipe around the
hero; a respawn uses the same wipe in a quarter of a second. Finishing holds on
the room, lands the stars one at a time with a sound each, then closes the wipe.
Any key, click or tap skips the finish. These effects never delay a press or move
the collision shape. When the browser asks for reduced motion, wipes become quick
fades and there is no squash or shake.

In landscape the game fills the browser viewport without stretching the art.
The translucent controls stay clear of notches and the home indicator.
Health and the minutes and seconds countdown stay at the top center; at 30
seconds the countdown turns red and shows TIME LOW, and it stops pulsing when
the browser asks for reduced motion. Explore shows no timer or damage. Tap
**Tasks** at the top left to see your work order tasks. Where the
browser supports it, tap **Full screen** to hide the browser bars; this is
available on menus too. Pause opens Resume, How to Play, Restart work order,
and Quit to level select. Portrait rotation and loss of browser focus pause gameplay. Resume
explicitly after returning to landscape. Cancellation and screen changes clear
touch input without releasing physical keyboard input.
Screen reader users can activate direction buttons instead of dragging.
Activating movement or a work action that calls for a hold toggles it on;
activate it again to release it. Other actions remain single presses.

Two thumbs do not zoom the page during play. If the view is zoomed anyway, the
game resets it. If the browser refuses the reset, the game pauses and asks you
to pinch two fingers together; rotating the phone is not needed. Error messages
over a menu can still be enlarged by pinching.

Run the touch regression tests:

```sh
node --test tests/mobile_web_test.cjs tests/mobile_zoom_test.cjs
tools/godot_test.sh tests/mobile_input_test.gd MOBILE_INPUT_TEST
tools/godot_test.sh tests/mobile_bridge_test.gd MOBILE_BRIDGE_TEST
```

Loading screen checks run with `node --test tests/loading_shell_test.cjs`.

For rendered browser checks, open the local export in a dedicated
`agent-browser` session. Get that session's endpoint with
`agent-browser get cdp-url`. The test uses Chrome DevTools Protocol (CDP) to
tap the actual game menus and sliders through the canvas, navigate How to
Play, and exercise the gameplay controls. It also checks rotation, fullscreen,
safe areas and desktop detection, and captures desktop keyboard gameplay.
Supply an evidence directory:

```sh
node tests/mobile_browser_test.mjs <cdp-websocket-url> http://127.0.0.1:18765/ <evidence-directory>
```

Add `--smoke` to play the first recorded route through the exported game and
check the mobile results screen. This adds about 100 seconds.

Check two-thumb touches for zoom in a fresh browser. The last number is how
many times to try each combination:

```sh
node tests/mobile_zoom_browser_test.mjs <cdp-websocket-url> http://127.0.0.1:18765/ <evidence-directory> 5
```

This is emulated phone testing. It does not replace physical iPhone or Android
testing. Native mobile exports are not part of this feature.

### Exported animation checks

Use a debug export for the animation probe:

```sh
godot --headless --path . --export-debug Web build/web/index.html
cp web/mobile.js web/mobile.css build/web/
```

Serve it with the preview server above. Open a dedicated `agent-browser` session,
then run these checks with Node 22 or newer and the asset tool dependencies:

```sh
npx agent-browser --session midcreek-animation open http://127.0.0.1:18765/
npx agent-browser --session midcreek-animation get cdp-url
node tests/animation_browser_test.mjs <cdp-websocket-url> http://127.0.0.1:18765/ <evidence-directory> &&
python3 tests/animation_browser_frames.py <evidence-directory>
npx agent-browser --session midcreek-animation close
```

Use only a dedicated test browser. The script clears game storage for the
supplied origin in that browser. It does not copy or use a normal browser profile.
It drives an emulated gamepad through the game's normal input path, captures all
eight walking frames for each hero in both directions, and checks pause and
release behavior. The image check compares every opaque source pixel against
the captured frames. This is browser evidence, not a physical controller test.

Only debug web exports accept `?animation_probe=1`. That option publishes a
read only snapshot at `window.midcreekAnimationProbe`; it cannot control the
player. Ordinary URLs and release exports do not publish it.
The shared CDP helper bounds requests and closes connections after failures.
The committed `docs/evidence/animation-cadence/browser-*.png` sheets are copies
of the image checker's `{hero}-{direction}-sheet.png` outputs.
`browser-walking.json` summarizes the recorded cases. Its release gate result,
engine version, and asset commit are separately recorded observations, not
fields produced by the image checker.

## Levels

| # | Name | New mechanics | Hazards |
|---|---|---|---|
| 1 | Cold Aisle Onboarding | Run, jump, repair | Patrolling cable piles, open floor tiles |
| 2 | Hot Aisle | Fetch a PSU or DIMM, diagnose then repair | Heat vents (1.5 s off, 0.4 s warning, 1.0 s on) |
| 3 | Cable Jungle | Slide under trays, ladders, wall jump, reseat a cable | Moving cable piles |
| 4 | Power Room | Ride 5 tile lifts, reboot a switch in order | Spark arcs (1.4 s off, 0.5 s flicker, 0.6 s on) |
| 5 | Outage Night | Darkness with a flashlight, every task type, a row of 4 racks | Patrol drones with scanner beams (slide under them), all earlier hazards |

Work order types: hold E to repair a red rack. For a fetch order, run over the
spare part, then hold E at the rack that shows the part icon. For a diagnose
order, press Q at the rack with the amber marker, then hold E. To reseat a
cable, press E at the port, then press each button the HUD shows within 1 s.
To reboot a switch, press E at switch panels 1, 2, and 3 in that order; a wrong
panel turns them all off. A spark sound marks each arc becoming active.
Stand on a lift to ride its 96 px platform 5 tiles up. It moves at 64 px/s
and pauses 1.0 s at both landings. Slide under a low tray; the slide continues until there is room to stand. Press
into a wall in the air to slow your fall, and jump to kick off it. The left and
right ends of a level stop the hero with the whole body on the map; they are not
walls, so there is no wall slide or wall jump there, and no respawn. A restart at a
checkpoint undoes pickups, diagnoses, repairs, cable reseats, and switch throws
made after that checkpoint.

Progress (stars, best times, unlocked levels, and the chosen technician) is
saved in `user://save.json`. On the web this is browser storage.

Each level has a route file in `levels/routes/`. `tests/route_test.gd` plays every
route at a fixed 60 frames per second and checks that it finishes without a
restart.

    tools/godot_test.sh tests/route_test.gd ROUTE_TEST

A test can request engine flags with a first line such as
`# godot_test_args: --fixed-fps 60`.

Route steps accept only `tap`, only `wait`, or `hold` with `seconds` or a target
(`until_x` or `until_y`) and `max_seconds`. A target needs exactly one matching
direction: left or right for x, up or down for y. Extra fields are rejected rather
than ignored. `{"hold": ["move_right"], "until_hazard": x, "gap": 62,
"max_seconds": 12}` targets the patrolling pile authored at `x`. It waits on
floor that no pile can reach, backs away from the target pile, or moves out of
a trailing pile's range, until a run to `gap` pixels before the pile and a
full jump are predicted to clear every nearby pile. Then it runs to the gap
and hands off to the next step, which is the jump. The prediction uses the
deterministic patrol state and the motor's jump constants; drones are passed
by sliding, not jumping.

Holding slide produces one press, including across adjacent hold steps. Release
slide with a wait or a step without slide before triggering it again. A route
slide press made in the air waits for floor contact, as a player would. The
motor buffers a slide press for 0.1 s, so a press just before a slide ends
starts the next slide with no gap. Every route must finish with no damage.

Cable hazards use double pixel scale so the wires are visible before contact.
The damage rectangle matches the combined opaque frame bounds: 64 by 16 world
pixels for stationary cables and 64 by 22 for moving cables.
Every cable pile moves. A stationary pile (`s`) patrols at 40 px/s and reverses
at walls, floor edges, and 48 px from its authored cell; its body stays on
supported floor. The level validator rejects a pile with less than 32 px to
patrol. A moving pile (`m`) keeps its 96 px range at 60 px/s. Drones, moving
piles, and stationary piles share `game/hazards/patrol.gd`.

A drone draws a translucent scanner beam from 36 to 200 px above the floor.
The drawn beam and the damage rectangle come from one function. A slide body
(24 px) passes under it; a standing hero (64 px), a jump apex (feet about
104 px), and a wall jump meet it. `tests/drone_clearance_test.gd` checks jump
and wall jump hits and keyboard, gamepad, and touch slides for both heroes.

A checkpoint restart restores task progress and effects, then resets every
hazard and lift to its authored safe state in every level. A hazard that saved
progress disabled stays disabled. The route gate holds the hero still for 2 s
after each checkpoint restore and requires zero hits.

New content can use `~` for electrified liquid. Each liquid cell requires a
solid floor cell directly below it. Contact sets health to zero immediately,
even during damage invulnerability. The hero shows a death reaction for
0.5 seconds, then restores the checkpoint once. Ordinary damage is unchanged.
Draining liquid disables its damage without removing the floor.
The five existing levels do not use this hazard.

Run the focused fatal contact and real physics checks:

```sh
tools/godot_test.sh tests/fatal_liquid_test.gd FATAL_LIQUID_TEST
tools/godot_test.sh tests/liquid_physics_test.gd LIQUID_PHYSICS_TEST
```

## Level layouts

`tools/levels/level1.py` to `level5.py` build each level grid and its route
together with the helpers in `tools/levels/layout.py`. Run one from the
repository root to rewrite its files, then run the route test:

    python3 -m tools.levels.level3
    tools/godot_test.sh tests/route_test.gd ROUTE_TEST

Each level has 3 checkpoints and 3 to 6 work orders. Par and SLA are authored
human difficulty targets. Their current values remain unchanged:

| Level | Route time | Par | SLA |
|---|---|---|---|
| 1 Cold Aisle Onboarding | 93.2 s | 120 s | 195 s |
| 2 Hot Aisle | 95.7 s | 120 s | 195 s |
| 3 Cable Jungle | 96.2 s | 125 s | 200 s |
| 4 Power Room | 109.2 s | 125 s | 200 s |
| 5 Outage Night | 108.9 s | 125 s | 170 s |
| 6 Cooling Gallery | 41.8 s | 210 s | 420 s |
| 7 Operations Suite | 64.2 s | 210 s | 420 s |
| 8 Fiber Exchange | 56.9 s | 210 s | 420 s |
| 9 Loading Yard | 61.3 s | 240 s | 480 s |
| 10 Fire Response Hall | 83.2 s | 240 s | 480 s |
| 11 Pump Station | 40.4 s | 240 s | 480 s |
| 12 Rooftop Air Handlers | 58.1 s | 270 s | 540 s |
| 13 Generator Courtyard | 63.8 s | 270 s | 540 s |
| 14 Facility Approach | 34.7 s | 270 s | 540 s |
| 15 Expansion Site | 104.2 s | 360 s | 720 s |

`python3 -m tools.levels.expansion` reproduces all shipped expansion levels and
their routes. The independent budgets are 110 seconds for 01 through 05, 180
seconds for 06 through 08,
200 seconds for 09 and 11, 220 seconds for 10 and 12 through 14, and 300
seconds for 15.
The expansion route check runs
both heroes through the full level and again from every saved checkpoint.
CI covers levels 01 through 10.
These automated timings do not establish human difficulty.
`tests/expansion_capture.gd` saves rendered route captures. Set
`CAPTURE_FIXTURE` to a level path and `CAPTURE_MODE=death` to capture the first
fatal frame for both heroes instead. For example, run
`CAPTURE_DIR=docs/evidence/liquid CAPTURE_FIXTURE=res://tests/fixtures/liquid.level CAPTURE_MODE=death godot --fixed-fps 60 --path . --script tests/expansion_capture.gd`.
The capture needs a rendered window and rejects headless runs.
The [Cooling Gallery evidence](docs/evidence/campaign-expansion/06-receipt.json)
records native and browser results, capture paths, and validation limits.
The [07 through 09 evidence](docs/evidence/campaign-expansion/07-09-receipt.json)
records the next three environments and the Loading Yard recovery regression.
The [10 through 12 evidence](docs/evidence/campaign-expansion/10-12-receipt.json)
records fire suppression, pump drainage, and rooftop traversal. Fire artwork
and its damage bounds shrink with suppression progress and restore together.
The [final campaign evidence](docs/evidence/campaign-expansion/13-15-receipt.json)
records Generator Courtyard, Facility Approach, Expansion Site, and the final
completion screen. All ten expansion levels pass both hero checkpoint replays.

`tests/test_level_layouts.py` checks that the scripts reproduce the shipped
files exactly. Change par or SLA only after collecting player observations.
Changing these targets does not recalculate earned stars.

Automated route timing is separate. `tests/route_budgets.json` assigns each
route a 110 second completion budget. The baseline routes take 93.17 to
99.87 seconds, leaving at least 10 seconds of timing margin.
These budgets are not player targets or device performance measurements.
Review a budget change when intended geometry or task changes alter a route.

Both the Godot route test and CI require completion within the independent
budget and before the authored SLA, with no hits, respawns, or runtime errors.
The smoke checker accepts all three star ratings. Star boundary tests remain
separate in `tests/sla_timer_test.gd`.
`tools/check_route_result.py <level-id> <smoke-log>` applies the CI check.
To verify that par no longer determines route acceptance without changing any
level file, run:

```sh
ROUTE_ONLY=03 ROUTE_PAR_SECONDS=1 tools/godot_test.sh tests/route_test.gd ROUTE_TEST
```

## Core platformer

The gray box level tests movement, health, the SLA timer, repair tasks,
checkpoints, and the exit. It uses flat colors. Generated art comes in M1.

    godot --path . res://game/level.tscn

Controls: A and D or the arrow keys to run, Space to jump, hold E to repair.
A gamepad uses the left stick or D pad, A to jump, and X to repair.

Run one core test:

    tools/godot_test.sh tests/level_test.gd LEVEL_TEST

Level files are in `levels/`. `levels/LEGEND.md` describes the format.

## Game art pipeline

All game art is generated with MockUI and normalized to binary alpha pixel
frames. Each asset group (technician animations, tiles, hazards, props, ui)
shares one palette of at most 96 opaque colors.
The sprite normalizer rejects blank frames both before and after resizing,
including sparse artwork that disappears when its alpha is thresholded.
It validates the entire sequence before replacing previously normalized frames.

Technician clips: idle, walk, run, jump, slide, primary, secondary, reaction,
signal, and climb for the man and the woman. Climb is drawn from behind with
alternating hands and feet; it plays while the technician moves on a ladder and
holds its pose while the technician stops on one.
One alternating hand cycle covers the two rungs in a 32 pixel ladder tile.
Playback follows movement speed and reverses during descent. At the unchanged
90 pixels per second climbing speed, a full cycle takes about 0.356 seconds.
Changing direction or stopping does not restart the pose.
Climb normalization aligns the blue hard hat with the ladder axis in every
frame. It preserves the shared scale and boot baseline, and rejects artwork
that has no alignment anchor or would be clipped.

The walk clip has eight poses. Its opposite halves exchange the near and far
legs without mirroring the torso or equipment:

| Pair | First half | Opposite half |
|---|---|---|
| 1 / 5 | Near heel contacts | Far heel contacts |
| 2 / 6 | Near leg supports; far foot lifts | Far leg supports; near foot lifts |
| 3 / 7 | Near leg supports; far knee passes | Far leg supports; near knee passes |
| 4 / 8 | Near toe pushes off; far foot reaches | Far toe pushes off; near foot reaches |

The near leg is the leg closest to the camera. Passing poses have one grounded
foot. Different frame hashes alone do not prove that the legs alternate.
Rendered cycles are recorded for the [man](docs/evidence/animation-cadence/walk-man.png)
and [woman](docs/evidence/animation-cadence/walk-woman.png).
The walking update keeps eight frames, 10 fps, the existing palette, and the
same movement rules. Its source colors stay within the previous walking ramps:
39 colors for the man and 37 for the woman. The leg-depth value check covers
all four pairs, but it supplements visual occlusion review rather than replacing
it. Running remains a separate clip.

The run clip also has eight poses at 14 fps. Frames 5 to 8 repeat the poses of
frames 1 to 4 with the legs exchanged: the lighter near leg is forward in the
first half and the darker far leg is forward in the second. Only leg shading
was reworked, using the existing jeans colors. The head, torso, arms, tool
belt, frame size and helmet column stay as authored, and the source sheets in
`generated/` are unchanged. `tests/test_asset_pipeline.py` checks that all four
opposite pairs exchange leg depth, using the same value measure as the walk
check, so it also supplements visual review.

Held repairs loop on the sprite's render clock. They do not wait for a physics
tick to restart. The player keeps a private animation configuration, so this
does not change the shared clips used by the art viewer and help.
Repair normalization registers the planted boot span on the sprite pivot.
It translates each frame by whole pixels without resizing, recoloring, moving
the floor baseline, or clipping the reaching tool. Torso and tool motion remain
part of the authored poses. This corrects sideways stance drift, not every
possible pose discontinuity.
The lower band must contain only the planted boots. The woman's individual
boots still vary by up to 3 texture pixels within that centered stance.
Idle and diagnosis now use the same planted boot registration as repair, and
the run cycle holds its helmet at texture column 116. Run
`python3 -m tools.animation_assets register` to reapply these integer
translations to published frames. Preview sheets now match the published frames;
older previews used a different palette.

To reproduce walking, running, repair, ascent, descent, a climb stop and
reversal, and idle, run, and diagnosis transitions for both heroes, then
capture both repair help demonstrations:

```sh
mkdir -p docs/evidence/animation-anchors/local
godot --path . --script tests/animation_probe.gd -- --output=docs/evidence/animation-anchors/local
python3 -m tools.animation_anchors docs/evidence/animation-anchors/local/native-trace.json docs/evidence/animation-anchors/local/report.json
```

The probe uses repeatable input and writes frame, facing, physics, camera center,
camera limits, viewport size, and timing samples to `native-trace.json`. It also
writes two help screenshots. `--actions=run,idle-run` limits the cases and
`--skip-help` skips the help screenshots; unknown selectors fail during argument
parsing. The anchor report lists every cause of each frame change: source
registration, authored pose, playback timing, or camera and render timing.
Playback timing starts at each phase's first sample and uses recorded animation
playback speed and frame progress, so climb pauses, reversals, velocity scaling,
and normal fractional progress are not flagged as nominal-fps drift. Camera
checks compare both axes against the movement expected after the level camera
limits clamp the view. Pass `--art <animation art directory>` to measure a trace
against older frames. Add `--fixed-fps 60` before `--` to remove host render
rate effects. Use a separate run with
`--write-movie docs/evidence/animation-anchors/local/actions.avi --fixed-fps 60`
before `--` to record the action cases and the help demonstrations.
Movie mode fixes the simulation rate; do not use its timing as a device
performance measurement. The probe does not change saved progress.

To regenerate the square app icon from the title without changing its pixels:

```sh
python3 - <<'PY'
from PIL import Image
with Image.open("art/cel-shift/ui/frames/title/00.png") as title:
    icon = Image.new("RGBA", (480, 480))
    icon.paste(title.convert("RGBA"), (0, 180))
    icon.save("art/cel-shift/ui/icon.png")
PY
```

    python3 tools/animation_assets.py render --variant woman-midcreek --clip jump
    python3 tools/animation_assets.py normalize --variant woman-midcreek --clip jump
    python3 tools/sprite_assets.py palette --group animations
    python3 tools/animation_assets.py manifest

Tiles, hazards, props, and UI come from `art/cel-shift/catalog.json`. Each entry
has a cell size, a frame count, a `fit` mode, and a prompt.

    python3 tools/sprite_assets.py render --name rack-fault
    python3 tools/sprite_assets.py normalize --name rack-fault
    python3 tools/sprite_assets.py palette --group tiles
    python3 tools/sprite_assets.py manifest --group tiles

`fit` modes: `fill` stretches the drawn object to the cell, `top`, `bottom`, and
`center` keep its aspect ratio, and `canvas` scales the whole render.
