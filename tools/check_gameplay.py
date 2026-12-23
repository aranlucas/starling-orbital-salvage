"""Require a passing report from every headless suite and reject Godot errors.

Used by GitHub Actions PR validation and release validation.
"""

import os
from pathlib import Path
import re
import shutil
import subprocess


def check(project: Path) -> None:
    godot = os.environ.get("GODOT_BIN") or shutil.which("Godot") or shutil.which("godot")
    if not godot:
        raise SystemExit("Set GODOT_BIN or put Godot on PATH.")
    # Accept changing check counts, but require at least one check and all passing.
    passed = r"([1-9]\d*)/\1 checks passed"
    fixed = ["--fixed-fps", "60", "--script"]
    for arguments, report in [
        (["--editor", "--quit"], None),
        (["--script", "tests/profile_reliability_test.gd"], "PROFILE AUDIT: 0 failures"),
        # Exercise the normal 60 Hz physics ticks without sleeping between frames.
        ([*fixed, "tests/smoke_test.gd"], "STARLING EXPEDITION TEST: " + passed),
        ([*fixed, "tests/flight3d_test.gd"], "STARLING FREE FLIGHT TEST: " + passed),
        ([*fixed, "tests/coop_test.gd"], "STARLING CO-OP TEST: " + passed),
    ]:
        command = [godot, "--headless", "--path", str(project), *arguments]
        print("Running: " + " ".join(command), flush=True)
        result = subprocess.run(command, text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, timeout=180)
        print(result.stdout, flush=True)
        if result.returncode or re.search(r"(?:SCRIPT ERROR:|^ERROR:)", result.stdout, re.MULTILINE):
            raise SystemExit("Gameplay validation failed.")
        if report and not re.search(f"^{report}$", result.stdout, re.MULTILINE):
            raise SystemExit(f"{arguments[-1]}: missing passing report.")


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    check(parser.parse_args().project.resolve())
