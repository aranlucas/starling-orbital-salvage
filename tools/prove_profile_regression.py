"""Run the current profile test against the historical, defective loader."""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


PRE_FIX = "738f4f0a6fdf1621f31a25a8e673e345b781cb33"
ROOT = Path(__file__).resolve().parents[1]


def prove(logs: Path) -> None:
    godot = os.environ.get("GODOT_BIN") or shutil.which("Godot") or shutil.which("godot")
    if not godot:
        raise SystemExit("Set GODOT_BIN or put Godot on PATH.")
    logs.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="profile-baseline-") as temporary:
        project = Path(temporary)
        # FlightProfile depends only on engine types. Register its actual class
        # in a fresh project so the current checkout's class cache cannot leak in.
        (project / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Starling profile proof"\n')
        (project / "scripts").mkdir()
        loader = subprocess.check_output(["git", "show", f"{PRE_FIX}:scripts/profile.gd"], cwd=ROOT)
        (project / "scripts/profile.gd").write_bytes(loader)
        (project / "tests").mkdir()
        script = "tests/profile_reliability_test.gd"
        shutil.copyfile(ROOT / script, project / script)
        command = [godot, "--headless", "--path", str(project)]
        with (logs / "profile-import.log").open("w") as output:
            subprocess.run([*command, "--import"], stdout=output, stderr=subprocess.STDOUT, check=True)
        log = logs / "profile-baseline.log"
        with log.open("w") as output:
            # The script runs on its first deferred call. A loader exception
            # aborts it before quit(), so let the engine exit after two frames.
            subprocess.run([*command, "--quit-after", "2", "--script", script],
                           stdout=output, stderr=subprocess.STDOUT, timeout=30, check=True)
        output = log.read_text()
        print(output, end="")
        if not re.search(r"SCRIPT ERROR: Trying to assign value of type 'int' to a variable of type 'Dictionary'\.\s+"
                         r"at: FlightProfile\.load_profile \(res://scripts/profile\.gd:68\)", output):
            raise SystemExit("Expected the pre-fix route dictionary assignment to fail in FlightProfile.load_profile")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", type=Path, help="directory for Godot logs")
    prove(parser.parse_args().logs)
