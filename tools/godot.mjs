// Shared helpers for the Node tooling: locate Godot and run it with log capture.
import { spawnSync } from "node:child_process";
import { existsSync, realpathSync, writeFileSync } from "node:fs";
import path from "node:path";

export class Failure extends Error {}

export function findGodot() {
  if (process.env.GODOT_BIN) return process.env.GODOT_BIN;
  for (const name of ["Godot", "godot"]) {
    for (const dir of (process.env.PATH ?? "").split(path.delimiter)) {
      const candidate = path.join(dir, name);
      if (dir && existsSync(candidate)) return candidate;
    }
  }
  throw new Failure("Set GODOT_BIN or put Godot on PATH.");
}

export const realGodot = (bin) => realpathSync(bin);

// Godot reports script and engine errors in output even when it exits 0.
export const GODOT_ERROR = /(?:SCRIPT ERROR:|^ERROR:)/m;

export function run(command, { cwd, log, timeout = 300_000 } = {}) {
  console.log("+ " + command.join(" "));
  const result = spawnSync(command[0], command.slice(1), {
    cwd, encoding: "utf8", timeout, maxBuffer: 1 << 28, stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.error) throw new Failure(`${command[0]}: ${result.error.message}`);
  const output = (result.stdout ?? "") + (result.stderr ?? "");
  process.stdout.write(output);
  if (log) writeFileSync(log, output);
  return { status: result.status, output };
}
