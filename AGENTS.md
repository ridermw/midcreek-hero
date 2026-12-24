# Working on Midcreek Hero

Midcreek Hero is a Godot side scroller. Read a
[wiki](https://github.com/ridermw/midcreek-hero/wiki) page for background only
when the task needs it; the code and tests win if they differ.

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
  `python3 -m unittest discover -s tests -p 'test_*.py'`. Audio tests also
  need `ffmpeg`.
- Source art (prompts, generated sheets, previews) and old captures are not in
  this repository: sources are in the wiki's `sources/` folder, captures on the
  `evidence` branch under `archive/`. Art tools take `--sources <wiki clone>/sources`
  (or `MIDCREEK_SOURCES`). After art or art tool changes run
  `python3 tools/check_art_sources.py --sources <wiki clone>/sources`; `build`
  does not run it.
- Run only related tests, then push. The `build` check runs
  the rest, replays levels 01 to 10 and exports the game.

## How a change moves

1. **Show the problem.** The issue needs one screenshot, or a short video for
   motion or touch, with the level, screen size and input. If it has none, take
   one. If you cannot see the problem, post what you did see on the issue,
   ask for a capture and stop. Do not guess at a fix.
2. **Fix it quickly.** Write one test that fails for the reason in the issue,
   make the smallest change that passes it, run the related tests and push.
3. **Show the result.** After the merge is live, capture the same view from the
   live game and post it on the closed issue beside the first picture. Say what
   to try. If it is still wrong, open a new issue with that
   capture as its first picture.

Match the effort to the change: a small review fix needs a quick test and a
push, no captures or browser runs. Repeat an input many times only when a
problem comes and goes.

When game or web code changes, the `build` check requires a new or edited test
that fails on the old code. Only the owner may add the `no-test-proof` label.

## Captures and input

- Capture the running game, never a mockup. Use 1280 x 720 for desktop and
  844 x 390 for a landscape phone, and say that phone captures are emulated.
- Play like a person: tap where a control is drawn, or press and release a key.
  For touch, also try off center taps and two thumbs. Calling game code directly
  suits a unit test, not a capture.
- For browser captures of a branch, run `tools/install_godot.sh --web` and export
  as the README does. `tests/mobile_browser_test.mjs` shows how to send touches.
  The live game needs no export.
- Push captures to the `evidence` branch under `issue-N/` and link to that exact
  commit. Do not add them to `main`.

## Pull requests

- Copilot reviews every push, and the `copilot-review` check waits for its review
  of the latest commit. Nothing merges before that. Ask for a review only if none
  started within 5 minutes of a push, and never just before pushing.
- One issue per pull request, with `Closes #N`. Keep it small. When a change is
  live, update the wiki page it affects as part of showing the result. Fix any
  page that is wrong.
- Say plainly what changed and what is not proven.
- Never weaken a test, route budget or check to get a pass.
- Do not hide a change behind a flag. Merging to `main` publishes the live game
  at https://ridermw.github.io/midcreek-hero/, so leave it playable.

## Limits

- This repository is public. Never put secrets, private links or details of
  internal tools in code, issues, pull requests or comments.
- Do not change `.github/`, `tools/prove_tests.py`, repository settings, saved
  progress formats or licensed audio unless the issue asks for it.
- Do not generate new art. If an issue needs it, say so on the issue.
- Leave issues labeled `hold` alone.

