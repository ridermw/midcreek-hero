"""Exercise the test proof against small throwaway repositories."""

import pathlib
import subprocess
import sys
import tempfile
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parents[1] / "tools" / "prove_tests.py"
READS_CODE = 'const {test}=require("node:test");test("value",()=>require("node:assert").equal(require("../web/app.js"),%s));'


class ProveTestsTest(unittest.TestCase):
    def prove(self, change: dict[str, str]) -> int:
        with tempfile.TemporaryDirectory() as temp:
            def git(*args):
                subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com", *args],
                               cwd=temp, check=True, capture_output=True)

            def write(files):
                for name, text in files.items():
                    path = pathlib.Path(temp, name)
                    path.parent.mkdir(exist_ok=True)
                    path.write_text(text)
                git("add", "-A")
                git("commit", "-m", "step")

            git("init")
            write({"web/app.js": "module.exports = 1;", "tests/app_test.cjs": READS_CODE % 1, "README.md": "a"})
            write(change)
            return subprocess.run([sys.executable, str(SCRIPT), "HEAD^1"], cwd=temp, capture_output=True).returncode

    def test_accepts_a_test_that_fails_without_the_change(self):
        self.assertEqual(self.prove({"web/app.js": "module.exports = 2;", "tests/app_test.cjs": READS_CODE % 2}), 0)

    def test_rejects_code_without_a_test(self):
        self.assertEqual(self.prove({"web/app.js": "module.exports = 2;"}), 1)

    def test_rejects_a_test_that_already_passed(self):
        always = 'require("node:test").test("always", () => {});'
        self.assertEqual(self.prove({"web/app.js": "module.exports = 2;", "tests/new_test.cjs": always}), 1)

    def test_rejects_a_python_test_that_only_fails_to_import_its_neighbor(self):
        neighbor = "import unittest\nimport helper\n\nclass T(unittest.TestCase):\n    def test_it(self):\n        self.assertTrue(helper.OK)\n"
        self.assertEqual(self.prove({"web/app.js": "module.exports = 2;", "tests/helper.py": "OK = True\n", "tests/test_new.py": neighbor}), 1)

    def test_ignores_changes_outside_game_and_web(self):
        self.assertEqual(self.prove({"README.md": "b"}), 0)


if __name__ == "__main__":
    unittest.main()
