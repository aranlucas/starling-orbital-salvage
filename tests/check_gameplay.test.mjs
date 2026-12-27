// Regression checks for the headless validation gate.
//
// Each fixture project prints chosen reports from stand-in suite scripts, so the
// gate's handling of missing, failing, zero-check and passing reports is tested
// without running the real game.
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { check } from "../tools/check_gameplay.mjs";

const REPORTS = {
  profile_reliability_test: 'print("PROFILE AUDIT: 0 failures")',
  smoke_test: 'print("STARLING EXPEDITION TEST: 3/3 checks passed")',
  flight3d_test: 'print("STARLING FREE FLIGHT TEST: 4/4 checks passed")',
  coop_test: 'print("STARLING CO-OP TEST: 5/5 checks passed")',
};

function runGate(overrides = {}) {
  const project = mkdtempSync(path.join(os.tmpdir(), "gate-"));
  try {
    writeFileSync(path.join(project, "project.godot"), 'config_version=5\n[application]\nconfig/name="Starling CI fixture"\n');
    mkdirSync(path.join(project, "tests"));
    for (const [script, line] of Object.entries({ ...REPORTS, ...overrides })) {
      writeFileSync(path.join(project, "tests", `${script}.gd`), `extends SceneTree\nfunc _initialize():\n\t${line}\n\tquit()\n`);
    }
    check(project);
  } finally {
    rmSync(project, { recursive: true, force: true });
  }
}

test("all suites reporting success pass", () => runGate());
test("clean exit before suite report fails", () =>
  assert.throws(() => runGate({ profile_reliability_test: "pass" }), /profile_reliability_test\.gd.*report/));
test("zero-check report fails", () =>
  assert.throws(() => runGate({ smoke_test: 'print("STARLING EXPEDITION TEST: 0/0 checks passed")' }), /smoke_test\.gd.*report/));
test("partial pass report fails", () =>
  assert.throws(() => runGate({ coop_test: 'print("STARLING CO-OP TEST: 4/5 checks passed")' }), /coop_test\.gd.*report/));
test("profile failures report fails", () =>
  assert.throws(() => runGate({ profile_reliability_test: 'print("PROFILE AUDIT: 2 failures")' }), /profile_reliability_test\.gd.*report/));
