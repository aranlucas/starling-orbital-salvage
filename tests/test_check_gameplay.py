"""Regression checks for the headless validation gate.

Each fixture project prints chosen reports from stand-in suite scripts, so the
gate's handling of missing, failing, zero-check and passing reports is tested
without running the real game.
"""

from pathlib import Path
import tempfile
import unittest

from tools.check_gameplay import check

REPORTS = {
    "profile_reliability_test": 'print("PROFILE AUDIT: 0 failures")',
    "smoke_test": 'print("STARLING EXPEDITION TEST: 3/3 checks passed")',
    "flight3d_test": 'print("STARLING FREE FLIGHT TEST: 4/4 checks passed")',
    "coop_test": 'print("STARLING CO-OP TEST: 5/5 checks passed")',
}


def run_gate(**overrides):
    with tempfile.TemporaryDirectory() as directory:
        project = Path(directory)
        (project / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="Starling CI fixture"\n'
        )
        (project / "tests").mkdir()
        for script, line in {**REPORTS, **overrides}.items():
            (project / "tests" / f"{script}.gd").write_text(
                f"extends SceneTree\nfunc _initialize():\n\t{line}\n\tquit()\n"
            )
        check(project)


class GameplayValidationTest(unittest.TestCase):
    def test_all_suites_reporting_success_pass(self):
        run_gate()

    def test_clean_exit_before_suite_report_fails(self):
        with self.assertRaisesRegex(SystemExit, "profile_reliability_test.gd.*report"):
            run_gate(profile_reliability_test="pass")

    def test_zero_check_report_fails(self):
        with self.assertRaisesRegex(SystemExit, "smoke_test.gd.*report"):
            run_gate(smoke_test='print("STARLING EXPEDITION TEST: 0/0 checks passed")')

    def test_partial_pass_report_fails(self):
        with self.assertRaisesRegex(SystemExit, "coop_test.gd.*report"):
            run_gate(coop_test='print("STARLING CO-OP TEST: 4/5 checks passed")')

    def test_profile_failures_report_fails(self):
        with self.assertRaisesRegex(SystemExit, "profile_reliability_test.gd.*report"):
            run_gate(profile_reliability_test='print("PROFILE AUDIT: 2 failures")')
