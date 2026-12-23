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
  `python3 -m unittest discover -s tests -p 'test_*.py'`.
- Run the tests that cover your change before you push. The `build` check runs
  everything, replays all 15 levels and does the web export, so do not
  download the export templates.

## Pull requests

- One issue per pull request, with `Closes #N`. Keep the change small and
  update the README when behavior changes.
- For a bug or new behavior, add a test that fails without the change.
- Never weaken a test, route budget or check to get a pass.
- Merging to `main` publishes the live game, so leave the game playable.
- For visual or touch changes, include desktop (1280 x 720) and landscape phone
  (844 x 390) screenshots. State that phone results are emulated.
- In the pull request, tell the owner in plain words what changed and what to
  try at https://ridermw.github.io/midcreek-hero/.

## Limits

- This repository is public. Never put secrets, private links or details of
  internal tools in code, issues, pull requests or comments.
- Do not change `.github/`, repository settings, saved progress formats or
  licensed audio unless the issue asks for it.
- Do not generate new art. If an issue needs it, say so on the issue.
- Leave issues labeled `hold` alone.
