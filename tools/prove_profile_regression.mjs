// Run the current profile test against the historical, defective loader.
//   node tools/prove_profile_regression.mjs LOGS_DIR
import { execFileSync, spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, openSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { findGodot, Failure } from "./godot.mjs";

const PRE_FIX = "738f4f0a6fdf1621f31a25a8e673e345b781cb33";
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

function logged(command, log, extra = {}) {
  const fd = openSync(log, "w");
  const r = spawnSync(command[0], command.slice(1), { stdio: ["ignore", fd, fd], ...extra });
  if (r.status !== 0) throw new Failure(`${command.join(" ")} failed (${r.status ?? r.error})`);
}

function prove(logs) {
  const godot = findGodot();
  mkdirSync(logs, { recursive: true });
  const project = mkdtempSync(path.join(os.tmpdir(), "profile-baseline-"));
  try {
    // FlightProfile depends only on engine types. Register its actual class
    // in a fresh project so the current checkout's class cache cannot leak in.
    writeFileSync(path.join(project, "project.godot"), 'config_version=5\n[application]\nconfig/name="Starling profile proof"\n');
    mkdirSync(path.join(project, "scripts"));
    writeFileSync(path.join(project, "scripts/profile.gd"),
      execFileSync("git", ["show", `${PRE_FIX}:scripts/profile.gd`], { cwd: ROOT, maxBuffer: 1 << 26 }));
    mkdirSync(path.join(project, "tests"));
    const script = "tests/profile_reliability_test.gd";
    copyFileSync(path.join(ROOT, script), path.join(project, script));
    const command = [godot, "--headless", "--path", project];
    logged([...command, "--import"], path.join(logs, "profile-import.log"));
    const log = path.join(logs, "profile-baseline.log");
    // The script runs on its first deferred call. A loader exception
    // aborts it before quit(), so let the engine exit after two frames.
    logged([...command, "--quit-after", "2", "--script", script], log, { timeout: 30_000 });
    const output = readFileSync(log, "utf8");
    process.stdout.write(output);
    if (!/SCRIPT ERROR: Trying to assign value of type 'int' to a variable of type 'Dictionary'\.\s+at: FlightProfile\.load_profile \(res:\/\/scripts\/profile\.gd:68\)/.test(output)) {
      throw new Failure("Expected the pre-fix route dictionary assignment to fail in FlightProfile.load_profile");
    }
  } finally {
    rmSync(project, { recursive: true, force: true });
  }
}

if (!process.argv[2]) { console.error("Usage: prove_profile_regression.mjs LOGS_DIR"); process.exit(2); }
try { prove(path.resolve(process.argv[2])); }
catch (e) { if (!(e instanceof Failure)) throw e; console.error(e.message); process.exit(1); }
