// Guard release-please annotations that Godot drops when saving settings.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const escape = (s) => s.replace(/[.*+?^${}()|[\]\\/]/g, "\\$&");

test("game and export versions match and have release markers", () => {
  const versions = {};
  for (const [filename, keys] of [
    ["project.godot", ["config/version"]],
    ["export_presets.cfg", ["application/short_version", "application/version"]],
  ]) {
    const settings = readFileSync(path.join(root, filename), "utf8");
    for (const key of keys) {
      const field = `${filename} ${key}`;
      const matches = [...settings.matchAll(new RegExp(`^${escape(key)}[ \\t]*=[ \\t]*"([^"\\n]+)"(.*)$`, "gm"))];
      assert.equal(matches.length, 1, `Expected one quoted version for ${field}`);
      assert.match(matches[0][2], /^\s*;\s*x-release-please-version\s*$/, `Restore '; x-release-please-version' on the ${field} line`);
      versions[field] = matches[0][1];
    }
  }
  assert.equal(new Set(Object.values(versions)).size, 1, `Game and export versions differ: ${JSON.stringify(versions)}`);
});
