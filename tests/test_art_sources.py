"""The art tools read their sources from a folder outside this repository."""

import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

from tools import animation_assets, art_sources, check_art_sources, environment_assets, sprite_assets


class ArtSourcesTests(unittest.TestCase):
    def test_a_missing_folder_stops_with_a_message_that_says_how_to_get_it(self):
        with tempfile.TemporaryDirectory() as directory:
            missing = Path(directory) / "nothing-here"
            with patch.dict("os.environ", {}, clear=True):
                for argument in (None, missing):
                    with self.subTest(argument=argument), self.assertRaises(SystemExit) as stopped:
                        art_sources.sources_root(argument)
                    message = str(stopped.exception)
                    self.assertIn("midcreek-hero.wiki.git", message)
                    self.assertIn("--sources", message)

    def test_the_folder_comes_from_the_environment_or_a_wiki_clone(self):
        with tempfile.TemporaryDirectory() as directory:
            clone = Path(directory)
            (clone / "sources/animations").mkdir(parents=True)
            with patch.dict("os.environ", {art_sources.ENV_VAR: str(clone)}, clear=True):
                self.assertEqual(art_sources.sources_root(), (clone / "sources").resolve())
            self.assertEqual(art_sources.sources_root(clone / "sources"), (clone / "sources").resolve())

    def test_relative_sources_paths_are_resolved_from_the_working_directory(self):
        with tempfile.TemporaryDirectory() as directory:
            original = Path.cwd()
            try:
                os.chdir(directory)
                relative = Path("wiki/sources")
                (relative / "animations").mkdir(parents=True)
                self.assertEqual(art_sources.sources_root(relative), relative.resolve())
            finally:
                os.chdir(original)

    def test_every_tool_stops_before_writing_when_the_sources_are_missing(self):
        with tempfile.TemporaryDirectory() as directory, patch.dict("os.environ", {}, clear=True):
            art = Path(directory)
            with patch.object(animation_assets, "SOURCES", None), self.assertRaises(SystemExit):
                animation_assets.normalize("man-midcreek", "idle")
            with self.assertRaises(SystemExit):
                environment_assets.normalize("far", art)
            with self.assertRaises(SystemExit):
                sprite_assets.normalize("floor", art)
            with self.assertRaises(SystemExit):
                check_art_sources.main([])
            self.assertEqual(list(art.iterdir()), [])

    def test_a_reference_under_generated_is_read_from_the_sources(self):
        sources = Path("/wiki/sources")
        inside = {"reference": "art/cel-shift/tiles/generated/switch-off.png"}
        self.assertEqual(sprite_assets.reference_path(inside, sources), sources / "tiles/generated/switch-off.png")
        self.assertEqual(
            sprite_assets.reference_path({}, sources),
            sprite_assets.ROOT / "art/cel-shift/environment/layers/equipment.png",
        )

    def test_a_source_file_keeps_its_catalog_name_in_metadata(self):
        with tempfile.TemporaryDirectory() as directory:
            sources = Path(directory)
            path = sources / "tiles/generated/switch-off.png"
            self.assertEqual(art_sources.repo_path(path, sources), "art/cel-shift/tiles/generated/switch-off.png")
            shipped = sprite_assets.ROOT / "art/cel-shift/catalog.json"
            self.assertEqual(art_sources.repo_path(shipped, sources), "art/cel-shift/catalog.json")

    def test_sources_inside_the_repository_keep_their_catalog_names(self):
        with tempfile.TemporaryDirectory() as directory:
            repo = Path(directory)
            sources = repo / "midcreek-hero.wiki/sources"
            path = sources / "tiles/generated/switch-off.png"
            with patch.object(art_sources, "REPO_ROOT", repo):
                self.assertEqual(
                    art_sources.repo_path(path, sources),
                    "art/cel-shift/tiles/generated/switch-off.png",
                )

    def test_the_check_notices_art_that_no_longer_matches(self):
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            Image.new("RGBA", (2, 2), (1, 2, 3, 255)).save(folder / "made.png")
            Image.new("RGBA", (2, 2), (1, 2, 3, 255)).save(folder / "same.png")
            Image.new("RGBA", (2, 2), (9, 2, 3, 255)).save(folder / "other.png")
            self.assertFalse(check_art_sources.differs(folder / "made.png", folder / "same.png"))
            self.assertTrue(check_art_sources.differs(folder / "made.png", folder / "other.png"))
            self.assertTrue(check_art_sources.differs(folder / "made.png", folder / "absent.png"))


if __name__ == "__main__":
    unittest.main()
