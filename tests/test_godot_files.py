"""Keep an import from leaving a clean checkout dirty."""

from pathlib import Path
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[1]


class GodotFilesTest(unittest.TestCase):
    def test_every_script_has_its_tracked_uid(self):
        # Godot writes a missing .uid with a random ID, so each machine would get its own.
        listing = subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, check=True,
                                 capture_output=True, text=True).stdout
        tracked = set(listing.split("\0"))
        scripts = [name for name in tracked if name.endswith((".gd", ".gdshader"))]
        self.assertTrue(scripts)
        self.assertEqual([], sorted(name for name in scripts if f"{name}.uid" not in tracked))


if __name__ == "__main__":
    unittest.main()
