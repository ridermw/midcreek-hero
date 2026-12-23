"""Find the folder that holds the art sources.

The source sheets, prompts and previews live in the wiki repository, in its
`sources/` folder, not in this repository. Clone it and point the art tools at
it with `--sources` or the MIDCREEK_SOURCES environment variable.
"""

import os
from pathlib import Path

ENV_VAR = "MIDCREEK_SOURCES"
WIKI_URL = "https://github.com/ridermw/midcreek-hero.wiki.git"
GROUPS = ("animations", "environment", "hazards", "props", "sprites", "tiles", "ui", "work")
REPO_ROOT = Path(__file__).resolve().parents[1]
ART_PREFIX = "art/cel-shift/"


def how_to_get():
    return (
        f"Get the sources with `git clone {WIKI_URL}`, then pass --sources <clone>/sources "
        f"or set {ENV_VAR} to that folder."
    )


def sources_root(explicit=None):
    """Return the sources folder, or stop with a message that says how to get it."""
    value = explicit or os.environ.get(ENV_VAR)
    if not value:
        raise SystemExit(f"The art sources folder is not set. {how_to_get()}")
    path = Path(value).expanduser()
    if not path.is_dir():
        raise SystemExit(f"The art sources folder does not exist: {path}. {how_to_get()}")
    # A clone of the wiki is accepted as well as its sources/ folder.
    if not any((path / group).is_dir() for group in GROUPS) and (path / "sources").is_dir():
        path = path / "sources"
    return path.resolve()


def repo_path(path, sources):
    """Name a file the way the catalog does: art/cel-shift/<group>/... for a source file."""
    path = Path(path).resolve()
    for base, prefix in ((Path(sources).resolve(), ART_PREFIX), (REPO_ROOT, "")):
        try:
            return prefix + path.relative_to(base).as_posix()
        except ValueError:
            continue
    raise ValueError(f"{path} is outside the repository and the art sources")
