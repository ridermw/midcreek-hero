"""Check that the level layout scripts reproduce the shipped levels and routes."""

import importlib
import json
import unittest

from tools.levels import layout

LEVELS = {
    "level1": "01-cold-aisle",
    "level2": "02-hot-aisle",
    "level3": "03-cable-jungle",
    "level4": "04-power-room",
    "level5": "05-outage-night",
}


class LevelLayoutTest(unittest.TestCase):
    def test_cable_piles_wait_for_a_clear_jump_over_their_authored_x(self):
        for kind in ("snag", "mover"):
            with self.subTest(kind=kind):
                level = layout.Layout(20)
                getattr(level, kind)(10)
                self.assertEqual(level.grid[level.stand][10], "s" if kind == "snag" else "m")
                self.assertEqual(level.route[0], {"hold": ["move_right"], "until_hazard": 336, "gap": 62, "max_seconds": 12})
                self.assertEqual(level.route[1], {"hold": ["move_right", "jump"], "seconds": 0.45})

    def test_trays_and_drones_are_passed_without_slide(self):
        level = layout.Layout(30)
        level.tray(10, 14)
        level.drone(20)
        self.assertEqual({level.grid[level.stand - 2][x] for x in range(10, 15)}, {"T"})
        self.assertEqual(level.grid[level.stand][20], "d")
        self.assertEqual(level.route[1], {"hold": ["move_right"], "until_hazard": 656, "gap": 62, "max_seconds": 12})
        self.assertEqual(level.route[2], {"hold": ["move_right", "jump"], "seconds": 0.45})
        for path in sorted((layout.ROOT / "levels/routes").glob("*.route.json")):
            with self.subTest(route=path.name):
                self.assertNotIn("slide", path.read_text())

    def test_no_low_gap_looks_passable_but_is_not(self):
        for path in sorted((layout.ROOT / "levels").glob("*.level")):
            grid = path.read_text().split("\n---\n")[1].rstrip("\n").split("\n")
            for x in range(len(grid[0])):
                for row, cell in enumerate(grid[:-1]):
                    if cell[x] not in "#T":
                        continue
                    bottom = row * layout.TILE + (layout.TILE // 2 if cell[x] == "T" else layout.TILE)
                    below = next((r for r in range(row + 1, len(grid)) if grid[r][x] in "#=T"), None)
                    if below is not None:
                        gap = below * layout.TILE - bottom
                        with self.subTest(level=path.name, column=x, row=row):
                            self.assertTrue(gap == 0 or gap >= 64, f"{gap} px gap")

    def test_authored_guidance_carries_one_explicit_action(self):
        actions = {"move_left", "move_right", "move_up", "move_down", "jump", "repair", "diagnose", "pause"}
        for name in LEVELS:
            for prompt in importlib.import_module(f"tools.levels.{name}").build()[1]["prompts"]:
                with self.subTest(level=name, column=prompt["x"]):
                    self.assertIn("action", prompt)
                    self.assertIn("status", prompt)
                    if prompt["action"]:
                        self.assertIn(prompt["action"], actions)
                        self.assertIn(prompt["intent"], ["press", "hold"])
                        self.assertTrue(prompt["text"])
                        if prompt["action"] in {"repair", "diagnose"}:
                            self.assertIn(prompt.get("task"), {task["id"] for task in importlib.import_module(f"tools.levels.{name}").build()[1]["tasks"]})
                    else:
                        self.assertEqual(prompt["intent"], "")
                        self.assertTrue(prompt["status"])
                    self.assertNotRegex(prompt["text"] + prompt["status"], r"Pad:|E or X|E / X|Q / Y|C or Shift|hold E|Press Q")


    def test_lift_runtime_and_generator_rise_stay_in_sync(self):
        lift_source = (layout.ROOT / "game/entities/lift.gd").read_text()
        marker = "const RISE_TILES := "
        self.assertIn(marker, lift_source)
        runtime_rise = int(lift_source.split(marker, 1)[1].splitlines()[0])
        self.assertEqual(runtime_rise, 5)
        self.assertEqual(layout.LIFT_RISE_TILES, runtime_rise)
        self.assertEqual(layout.LIFT_RISE_TILES * layout.TILE, 160)

    def test_lift_up_builds_a_five_tile_second_story_and_route_target(self):
        level = layout.Layout(80)
        level.lift_up(20, 22, 28)
        self.assertEqual(level.grid[level.stand][20], "l")
        top_row = level.stand - layout.LIFT_RISE_TILES
        self.assertEqual(top_row, 7)
        for x in range(22, 29):
            with self.subTest(column=x):
                self.assertEqual(level.grid[top_row][x], ".")
                self.assertEqual(level.grid[top_row + 1][x], "#")
                self.assertEqual(level.grid[level.stand][x], "#")
        self.assertEqual(level.route[-2], {"hold": ["move_up"], "until_y": (level.stand + 1) * layout.TILE - 160 + 2, "max_seconds": 10})

    def test_current_authored_targets_are_preserved(self):
        for name, targets in zip(LEVELS, [(120, 195), (120, 195), (125, 200), (125, 200), (125, 170)]):
            header = importlib.import_module(f"tools.levels.{name}").build()[1]
            with self.subTest(level=name):
                self.assertEqual((header["par_seconds"], header["sla_seconds"]), targets)

    def test_each_recorded_route_has_a_positive_independent_budget(self):
        budgets = json.loads((layout.ROOT / "tests/route_budgets.json").read_text())
        self.assertEqual(set(budgets), {path.name[:2] for path in (layout.ROOT / "levels/routes").glob("*.route.json")})
        for level, seconds in budgets.items():
            with self.subTest(level=level):
                self.assertIs(type(seconds), int)
                self.assertGreater(seconds, 0)

    def test_scripts_reproduce_shipped_levels(self):
        for module_name, slug in LEVELS.items():
            with self.subTest(level=slug):
                module = importlib.import_module(f"tools.levels.{module_name}")
                grid, header = module.build()
                level, route = grid.render(header)
                self.assertEqual(level, (layout.ROOT / "levels" / f"{slug}.level").read_text())
                self.assertEqual(route, (layout.ROOT / "levels" / "routes" / f"{slug}.route.json").read_text())

    def test_training_script_reproduces_the_training_level_and_route(self):
        from tools.levels import training

        grid, header = training.build()
        level, route = grid.render(header)
        self.assertEqual(level, (layout.ROOT / "levels" / "TA-training-a.level").read_text())
        self.assertEqual(route, (layout.ROOT / "levels" / "routes" / "TA-training-a.route.json").read_text())

    def test_training_b_script_reproduces_the_training_level_and_route(self):
        from tools.levels import training_b

        grid, header = training_b.build()
        level, route = grid.render(header)
        self.assertEqual(level, (layout.ROOT / "levels" / "TB-training-b.level").read_text())
        self.assertEqual(route, (layout.ROOT / "levels" / "routes" / "TB-training-b.route.json").read_text())


if __name__ == "__main__":
    unittest.main()
