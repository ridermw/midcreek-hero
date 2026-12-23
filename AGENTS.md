# Working on Midcreek Hero

Midcreek Hero is a small Godot side scroller for desktop and phone browsers.
[README.md](README.md) describes current behavior. Old plans in `docs/` can
differ from what shipped.

## Set up and test

```sh
tools/install_godot.sh
export PATH="$HOME/.local/bin:$PATH"
godot --headless --editor --path . --import
tools/godot_test.sh tests/hud_test.gd HUD_TEST
```

- `tools/godot_test.sh` takes a test file and its name in capitals. A test
  passes only when the script exits zero.
- Web tests: `node --test tests/*_test.cjs`. Python tests:
  `python3 -m pip install -r tools/requirements.txt`, then
  `python3 -m unittest discover -s tests -p 'test_*.py'`. The audio tests also
  need `ffmpeg` on the path. If you cannot install it, say which tests you skipped.
- Run the tests that cover your change before you push. The `build` check runs
  everything, replays all 15 levels and does the web export. You need the
  large export templates only for browser captures.

## Prove every step

Work in this order, and show the command and result for each step in the pull
request. "Should work" is not evidence.

1. **Reproduce first.** For a bug, show it happening on current `main` before
   you change anything. If you cannot reproduce it, say so on the issue and
   stop. For a feature, show that the behavior is missing.
2. **Write the failing test.** Run it and record the failure. It must fail for
   the reason in the issue, not because of a typo or missing file.
3. **Make the smallest change that passes it.** Then run the related tests.
4. **Check the real game.** For anything a player sees or touches, exercise the
   running game, not only its unit tests.
5. **Go through the acceptance criteria one by one.** Link evidence for each.
   List anything unproven plainly.

The `build` check runs `tools/prove_tests.py`. When `game/` or `web/` code
changes, a new or edited test must fail against the old code. Only the owner
may add the `no-test-proof` label, for changes with no behavior to test.

Before merging, wait for the Copilot review of the latest commit. Check each
finding yourself: reproduce it, then fix it with a test, or reply with evidence
that it is wrong. After merging, confirm that the deployment succeeded and the
live game loads, then comment on the issue with what to try and the live capture. If the deployment
fails, fixing that comes before any new work.

## Play like a person

Reproduce and verify behavior through the same input a player uses: tap or drag
an area of the screen, or press and release a key. In the browser, send real
touch and key events, as `tests/mobile_browser_test.mjs` does with
`Input.dispatchTouchEvent`. Find the control on the screen first, then tap where
it is drawn.

Calling a game function, emitting a signal, setting a position or forcing an
input action is fine in a unit test. It does not count as reproducing a bug or
proving that a fix works for a player.

People are not precise, so do not test only the perfect input:

- Tap off center and near the edge of a control, and let the finger drift.
- Vary the timing: a quick tap, a normal press and a long hold. Allow about a
  quarter of a second to react to something new on screen.
- Overlap inputs, such as holding movement with one thumb while tapping Jump
  with the other, then lift them in either order.
- Press early, late and twice.

Record the input with the evidence: where, how long and in what order. If a
problem appears only some of the time, give the count, such as 3 of 10 tries,
and use the same number of tries after the fix. The recorded level routes prove
that a level can be finished, not that it feels right to a person.

## Show the evidence

Anything a player can see or touch needs pictures. Motion, timing and touch
need a short video or GIF. Capture the running game, never a mockup.

- **Before:** the bug, or the missing behavior, on current `main`.
- **After:** the same level, position and screen size with the change.
- **What should not change:** one nearby case that still works.
- Capture desktop (1280 x 720) and landscape phone (844 x 390). Name the commit
  and say that phone captures are emulated.

For browser captures, run `tools/install_godot.sh --web`, export as the README
describes, and use `tests/mobile_browser_test.mjs` as the example. For native
captures, use `tests/expansion_capture.gd`. If capture tools are missing, say
exactly what you could not show.

Put the before and after side by side in the pull request. Attach the files to
it, or push them to the `evidence` branch under `issue-N/` and link to that
exact commit. Do not add them to `main`.

**When you cannot see the problem,** do not guess at a fix. Comment on the issue
with what you tried and a capture of what you saw. Ask for the missing piece:
level, device, steps, and a screenshot or video of what happened. Then move on
to other work until there is an answer. Another worker's claim needs the same
proof: ask for a capture of the unexpected behavior, or show that it does not
happen.

**After the merge,** capture the same view from the live game and post it on the
closed issue beside the before picture, with a link to the pull request. If the
live game does not match, reopen the issue.

## Pull requests

- One issue per pull request, with `Closes #N`. Keep the change small and
  update the README when behavior changes.
- Never weaken a test, route budget or check to get a pass.
- Merging to `main` publishes the live game, so leave the game playable.
- In the pull request, tell the owner in plain words what changed and what to
  try at https://ridermw.github.io/midcreek-hero/.

## Limits

- This repository is public. Never put secrets, private links or details of
  internal tools in code, issues, pull requests or comments.
- Do not change `.github/`, `tools/prove_tests.py`, repository settings, saved
  progress formats or licensed audio unless the issue asks for it.
- Do not generate new art. If an issue needs it, say so on the issue.
- Leave issues labeled `hold` alone.
