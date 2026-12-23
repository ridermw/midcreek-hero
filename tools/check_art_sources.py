"""Check that the art shipped in the game is what its sources make.

The sources live in the wiki's sources/ folder, so this cannot run in the
repository alone. Run it whenever shipped art or the art tools change:

    python3 tools/check_art_sources.py --sources <wiki clone>/sources

Each check remakes the art from its source in a temporary folder and compares it,
pixel for pixel, with the file in the repository. It exits 1 if anything differs.
"""

import argparse
import json
import shutil
import sys
import tempfile
from pathlib import Path
from unittest.mock import patch

from PIL import Image

if __package__:
    from . import animation_assets, art_sources, environment_assets, sprite_assets
else:
    import animation_assets
    import art_sources
    import environment_assets
    import sprite_assets

# Only walk and the tiles and UI groups are known to remake identically. The other
# clips and groups were retouched after their sheets were made; they are not checked.
ANIMATION_CLIPS = ("walk",)
SPRITE_GROUPS = ("tiles", "ui")


def pixels(path):
    with Image.open(path) as image:
        return image.size, image.convert("RGBA").tobytes()


def differs(made, shipped):
    return not shipped.is_file() or pixels(made) != pixels(shipped)


def check_environment_layers(sources, temp):
    failures = []
    art = temp / "environment-layers"
    for layer in environment_assets.LAYERS:
        environment_assets.normalize(layer, art, None, sources)
        if differs(art / "layers" / f"{layer}.png", environment_assets.ART / "layers" / f"{layer}.png"):
            failures.append(f"environment layers/{layer}.png differs from its source")
    return failures


def check_environment_sets(sources, temp):
    failures = []
    art = temp / "environment-sets"
    for name in sorted(environment_assets.campaign_background_heights()):
        if name in environment_assets.EXPANSION_SETS:
            environment_assets.normalize_set(name, art, sources)
        else:
            for layer in ("far", "equipment"):
                environment_assets.normalize(layer, art, name, sources)
            environment_assets.write_manifest(name, art)
        for layer in ("far", "equipment"):
            if differs(art / name / f"{layer}.png", environment_assets.ART / name / f"{layer}.png"):
                failures.append(f"environment {name}/{layer}.png differs from its source")
        made = json.loads((art / name / "manifest.json").read_text())
        shipped = json.loads((environment_assets.ART / name / "manifest.json").read_text())
        if made != shipped:
            failures.append(f"environment {name}/manifest.json differs from a fresh build")
    return failures


def check_sprites(sources, temp):
    failures = []
    art = temp / "sprites"
    (art / "work").mkdir(parents=True)
    shipped_art = sprite_assets.ART
    shutil.copy(shipped_art / "catalog.json", art / "catalog.json")
    shutil.copy(shipped_art / "work/catalog.json", art / "work/catalog.json")
    assets = sprite_assets.load_catalog(shipped_art)["assets"]
    for group in SPRITE_GROUPS:
        members = [asset for asset in assets if asset["group"] == group]
        for asset in members:
            sprite_assets.normalize(asset["name"], art, sources)
        sprite_assets.apply_group_palette(group, art)
        sprite_assets.write_manifest(group, art)
        for asset in members:
            for index in range(asset["frames"]):
                path = f"{group}/frames/{asset['name']}/{index:02d}.png"
                if differs(art / path, shipped_art / path):
                    failures.append(f"{group}/{asset['name']} frame {index} differs from its source")
        if differs(art / group / "palette.png", shipped_art / group / "palette.png"):
            failures.append(f"{group}/palette.png differs from a fresh build")
        if (art / group / "manifest.json").read_text() != (shipped_art / group / "manifest.json").read_text():
            failures.append(f"{group}/manifest.json differs from a fresh build")
    return failures


def check_animations(sources, temp):
    failures = []
    art = temp / "animations"
    art.mkdir()
    shutil.copy(animation_assets.ART / "palette.png", art / "palette.png")
    # Previews are written next to the sources; keep the real ones untouched.
    scratch = temp / "animation-sources"
    (scratch / "animations").mkdir(parents=True)
    (scratch / "animations/generated").symlink_to(sources / "animations/generated")
    with patch.object(animation_assets, "ART", art), patch.object(animation_assets, "SOURCES", scratch):
        for variant in animation_assets.VARIANTS:
            for clip in ANIMATION_CLIPS:
                animation_assets.normalize(variant, clip)
                count = animation_assets.configuration(variant, clip)[0]
                for index in range(count):
                    path = f"frames/{variant}/{clip}/{index:02d}.png"
                    if differs(art / path, shipped_animation(path)):
                        failures.append(f"animations {variant}/{clip} frame {index} differs from its source")
    return failures


def shipped_animation(path):
    return Path(__file__).resolve().parents[1] / "art/cel-shift/animations" / path


def check_metadata(sources, temp):
    failures = []
    for path in sorted(sources.rglob("*.metadata.json")):
        if "account" in json.loads(path.read_text()):
            failures.append(f"{path.relative_to(sources)} records an account name")
    return failures


def check_prompts(sources, temp):
    failures = []
    for clip in ("idle", "walk"):
        path = sources / "animations/prompts/man-midcreek" / f"{clip}.mock.md"
        if not path.is_file() or path.read_text() != animation_assets.prompt_text("man-midcreek", clip):
            failures.append(f"animations prompts man-midcreek/{clip}.mock.md differs from the tool's prompt")
    return failures


CHECKS = {
    "environment-layers": check_environment_layers,
    "environment-sets": check_environment_sets,
    "sprites": check_sprites,
    "animations": check_animations,
    "metadata": check_metadata,
    "prompts": check_prompts,
}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--sources", type=Path, help="folder with the art sources (the wiki's sources/ folder)")
    parser.add_argument("--only", choices=CHECKS, action="append", help="run only this check (repeatable)")
    args = parser.parse_args(argv)
    sources = art_sources.sources_root(args.sources)
    failures = []
    with tempfile.TemporaryDirectory() as directory:
        for name in args.only or CHECKS:
            found = CHECKS[name](sources, Path(directory))
            print(f"{'FAIL' if found else 'ok  '} {name}")
            failures.extend(found)
    for line in failures:
        print(f"  {line}")
    print(f"{len(failures)} differences")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
