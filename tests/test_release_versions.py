"""Guard release-please annotations that Godot drops when saving settings."""

from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]


class ReleaseVersionsTest(unittest.TestCase):
    def test_game_and_export_versions_match_and_have_release_markers(self):
        versions = {}
        for filename, keys in [
            ("project.godot", ["config/version"]),
            ("export_presets.cfg", ["application/short_version", "application/version"]),
        ]:
            settings = (ROOT / filename).read_text()
            for key in keys:
                field = f"{filename} {key}"
                matches = re.findall(rf'^{re.escape(key)}[ \t]*=[ \t]*"([^"\n]+)"(.*)$',
                                     settings, re.MULTILINE)
                self.assertEqual(len(matches), 1, f"Expected one quoted version for {field}")
                version, comment = matches[0]
                self.assertRegex(comment, r"^\s*;\s*x-release-please-version\s*$",
                                 f"Restore '; x-release-please-version' on the {field} line")
                versions[field] = version
        self.assertEqual(len(set(versions.values())), 1, f"Game and export versions differ: {versions}")
