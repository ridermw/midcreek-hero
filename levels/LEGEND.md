# Level legend

A level file has a JSON header, a line that contains only `---`, then the tile grid.
Each grid cell is 32x32 pixels. All rows have the same width.

| Symbol | Meaning |
|---|---|
| `.` | Empty |
| `#` | Floor (solid) |
| `=` | Platform (solid from above only) |
| `T` | Cable tray (solid bar) |
| `\|` | Ladder |
| `l` | Lift |
| `P` | Player start (exactly 1) |
| `E` | Exit door (exactly 1) |
| `C` | Checkpoint (the validator requires exactly 3, or 1 to 12 in a training level; they activate from left to right) |
| `h` | Coolant pickup |
| `s` | Cable snag, static |
| `m` | Cable snag, moving |
| `v` | Heat vent |
| `k` | Spark arc |
| `d` | Patrol drone |
| `f` | Fire |
| `~` | Electrified liquid (needs a floor cell `#` directly below) |
| `A` to `Z` except `C`, `E`, `P`, `T` | Anchor that a header task references |

Put an anchor, `P`, `E`, `C`, and `h` in the cell where the player stands,
directly above a solid cell. A rack drawn at an anchor stands behind the player.

Header keys: `name`, `music`, `background` (non-empty strings); `sla_seconds`,
`par_seconds` (numbers, `0 < par < sla`); `tasks` (array of 3 to 6 tasks, at least
one required). Task keys: `id`, `type`, `required`, `at` (array of anchors),
optional `label`, and `part_at` and `part` (`psu` or `dimm`) for `fetch`. An anchor
can be used by one task only. The task types are listed in `game/task_system.gd`;
`run_cable`, `assemble_rack`, `extinguish_fire`, `restore_cooling`,
`contain_leak` and `restore_power` use `sites` and `resources` in place of `at`
(see `game/tasks/work_schema.gd`).
Each task `id` must be a unique string that is not empty. A supplied `label`
must be a string; an omitted or empty label uses the default task label.

Optional header key `darkness`: a boolean, default `false`. Set it to `true`
to darken the level, add a flashlight around the player, and briefly dim the
ambient light during periodic flickers. The HUD stays readable.

Optional header key `validate_background_size`: a boolean, default `false`.

Optional header key `prompts`: an array of objects with an integer column `x`
inside the grid and the strings `action`, `intent` (`press` or `hold`), `text`
and `status`, plus an optional `task` id. The HUD shows the prompt while the
player is within 3 columns of `x`, until the linked task is done.

Optional header key `visual_cues`: a boolean, default `false`. When `true` the
level draws no hint words on the phone or the desktop HUD: no status line, no
Hold label and no key label. Pictures explain the level instead (halos, the ring
on B, the part in the hero's hands, a lit machine with the part's picture and
colour, and a shut exit that opens). Work sites and switches draw pips that count
their place instead of a label, and a work site's supplies wear the colour of their
work order, with a circling arrow for a refill. The `prompts` stay in the header and
are still announced to screen readers.

Optional header key `training`: a boolean, default `false`. A training level
has no clock, no stars and no score. A hit sends the player back to the last
checkpoint, coolant works at full health, and reaching the exit or pressing
Skip returns to the level list without saving anything.

Optional header key `gates`: an array of `{"x": column, "task": id}`. A gate is
a closed barrier on the floor at that column that opens once the task is done.
Gates need `training: true`.
