# Midcreek Hero

![Level 01, Cold Aisle Onboarding](https://raw.githubusercontent.com/wiki/ridermw/midcreek-hero/images/level-01.png)

A pixel art side scroller about a data center technician. Play as Max or Jo,
run and climb through 10 levels, avoid hazards and finish the work orders
before the time limit runs out. It runs in desktop and phone browsers.

**[Play in the browser](https://ridermw.github.io/midcreek-hero/)**

## Build and run

Built with Godot 4.7.2, GDScript and a single threaded Web export.
`tools/install_godot.sh` installs Godot (add `--web` for the export templates).

```sh
export PATH="$HOME/.local/bin:$PATH"
godot --headless --editor --path . --import
godot --path .                       # run in the editor window
BUILD="$(git rev-parse --short=12 HEAD)"
mkdir -p build/web
godot --headless --path . --export-release Web build/web/index.html
cp web/mobile.js web/mobile.css build/web/
cp build/web/mobile.js "build/web/mobile-${BUILD}.js"
cp build/web/mobile.css "build/web/mobile-${BUILD}.css"
cp build/web/index.pck "build/web/index-${BUILD}.pck"
sed "s/__BUILD__/${BUILD}/g" build/web/index.html > build/web/index.tmp && mv build/web/index.tmp build/web/index.html
python3 -m http.server 18765 --bind 127.0.0.1 --directory build/web
```

Open `http://127.0.0.1:18765/` and click the game once so it gets keyboard focus.

## Test

```sh
tools/godot_test.sh tests/hud_test.gd HUD_TEST   # one Godot test, name in capitals
node --test tests/*_test.cjs                     # web
python3 -m pip install -r tools/requirements.txt
python3 -m unittest discover -s tests -p 'test_*.py'
```

The `build` check on a pull request runs everything else and publishes
`main` to the link above. See [AGENTS.md](AGENTS.md) for how changes move.

## Learn more

The [wiki](https://github.com/ridermw/midcreek-hero/wiki) explains the game
and the project:

- [How it plays](https://github.com/ridermw/midcreek-hero/wiki/How-it-plays)
- [Levels](https://github.com/ridermw/midcreek-hero/wiki/Levels)
- [How the code fits together](https://github.com/ridermw/midcreek-hero/wiki/How-the-code-fits-together)
- [Testing and publishing](https://github.com/ridermw/midcreek-hero/wiki/Testing-and-publishing)

Music and sound effects are CC0; see [audio/LICENSES.md](audio/LICENSES.md).
