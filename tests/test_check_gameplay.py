"""Regression checks for the headless validation gate."""

from pathlib import Path
import tempfile
import unittest

from tools.check_gameplay import check


class GameplayValidationTest(unittest.TestCase):
    def test_clean_exit_before_suite_report_fails(self):
        with tempfile.TemporaryDirectory() as directory:
            project = Path(directory)
            (project / "project.godot").write_text(
                'config_version=5\n[application]\nconfig/name="Starling CI fixture"\n'
            )
            (project / "tests").mkdir()
            for script in ("profile_reliability_test", "smoke_test", "flight3d_test", "coop_test"):
                (project / "tests" / f"{script}.gd").write_text(
                    "extends SceneTree\nfunc _initialize():\n    quit()\n"
                )
            with self.assertRaisesRegex(SystemExit, "profile_reliability_test.gd.*report"):
                check(project)
