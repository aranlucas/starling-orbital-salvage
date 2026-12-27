// Require a passing report from every headless suite and reject Godot errors.
// Used by GitHub Actions PR validation and release validation.
//   node tools/check_gameplay.mjs [--project DIR]
import path from "node:path";
import { fileURLToPath } from "node:url";
import { Failure, GODOT_ERROR, findGodot, run } from "./godot.mjs";

export function check(project) {
  const godot = findGodot();
  // Accept changing check counts, but require at least one check and all passing.
  const passed = String.raw`([1-9]\d*)/\1 checks passed`;
  const fixed = ["--fixed-fps", "60", "--script"];
  const suites = [
    [["--editor", "--quit"], null],
    [["--script", "tests/profile_reliability_test.gd"], "PROFILE AUDIT: 0 failures"],
    // Exercise the normal 60 Hz physics ticks without sleeping between frames.
    [[...fixed, "tests/smoke_test.gd"], "STARLING EXPEDITION TEST: " + passed],
    [[...fixed, "tests/flight3d_test.gd"], "STARLING FREE FLIGHT TEST: " + passed],
    [[...fixed, "tests/coop_test.gd"], "STARLING CO-OP TEST: " + passed],
  ];
  for (const [args, report] of suites) {
    const { status, output } = run([godot, "--headless", "--path", project, ...args], { timeout: 180_000 });
    if (status !== 0 || GODOT_ERROR.test(output)) throw new Failure("Gameplay validation failed.");
    if (report && !new RegExp(`^${report}$`, "m").test(output)) {
      throw new Failure(`${args.at(-1)}: missing passing report.`);
    }
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const i = process.argv.indexOf("--project");
  const project = path.resolve(i > 0 ? process.argv[i + 1] : path.join(path.dirname(fileURLToPath(import.meta.url)), ".."));
  try { check(project); } catch (e) {
    if (!(e instanceof Failure)) throw e;
    console.error(e.message); process.exit(1);
  }
}
