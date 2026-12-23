"""Check that a pull request's tests fail without its game or web change.

Puts the head's tests on top of the base code, then runs the test files the
change adds or edits. At least one must fail there. The normal build proves
that the same tests pass with the change.
"""

import argparse
import pathlib
import subprocess
import sys
import tempfile

# CI runs these separately because they need an exported pack or route groups.
SEPARATE = {"tests/export_test.gd", "tests/expansion_route_test.gd"}


def needs_proof(path: str) -> bool:
    return (path.startswith("game/") and path.endswith(".gd")) or (
        path.startswith("web/") and path.endswith((".js", ".css", ".html"))
    )


def test_command(path: str) -> list[str] | None:
    name = pathlib.PurePosixPath(path)
    if str(name.parent) != "tests" or path in SEPARATE:
        return None
    if path.endswith("_test.gd"):
        return ["tools/godot_test.sh", path, name.stem.upper()]
    if path.endswith("_test.cjs"):
        return ["node", "--test", path]
    if name.name.startswith("test_") and path.endswith(".py"):
        return [sys.executable, "-m", "unittest", "discover", "-s", "tests", "-p", name.name]
    return None


def git(*args: str, cwd: str | None = None) -> str:
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout


def fails_on_base(base: str, head: str, commands: list[list[str]]) -> bool:
    with tempfile.TemporaryDirectory() as temp:
        tree = str(pathlib.Path(temp, "base"))
        git("worktree", "add", "--detach", tree, base)
        try:
            git("checkout", head, "--", "tests", cwd=tree)
            if any(command[0] == "tools/godot_test.sh" for command in commands):
                subprocess.run(
                    ["godot", "--headless", "--editor", "--path", ".", "--import"],
                    cwd=tree, check=True, capture_output=True, timeout=300,
                )
            failed = False
            for command in commands:
                result = subprocess.run(command, cwd=tree, capture_output=True, text=True, timeout=180)
                print(f"{'FAILS' if result.returncode else 'passes'} on base: {' '.join(command)}")
                if result.returncode:
                    print("\n".join((result.stdout + result.stderr).splitlines()[-12:]))
                    failed = True
            return failed
        finally:
            git("worktree", "remove", "--force", tree)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base")
    parser.add_argument("head", nargs="?", default="HEAD")
    args = parser.parse_args()
    # Resolve now: inside the base worktree, HEAD would mean the base itself.
    base, head = (git("rev-parse", "--verify", f"{rev}^{{commit}}").strip() for rev in (args.base, args.head))
    changed = git("diff", "--name-only", "--diff-filter=d", base, head).splitlines()
    removed = git("diff", "--name-only", "--diff-filter=D", base, head).splitlines()
    if not any(needs_proof(path) for path in changed + removed):
        print("prove_tests: no game or web code changed, so no proof is needed.")
        return 0
    commands = [command for path in changed if (command := test_command(path))]
    if not commands:
        print("prove_tests: game or web code changed without a new or edited test.", file=sys.stderr)
        return 1
    if not fails_on_base(base, head, commands):
        print("prove_tests: every changed test also passes without the change, so none proves it.", file=sys.stderr)
        return 1
    print("prove_tests: a changed test fails without the change.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
