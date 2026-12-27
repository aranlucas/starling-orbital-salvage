// Build and verify a standalone macOS release without modifying the checkout.
//   GODOT_BIN=/path/to/Godot node tools/build_macos_release.mjs v0.1.0 [--output DIR]
import { createHash } from "node:crypto";
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { Failure, GODOT_ERROR, findGodot, realGodot, run } from "./godot.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

function checked(command, opts) {
  const { status, output } = run(command, opts);
  if (status !== 0 || GODOT_ERROR.test(output)) {
    throw new Failure(`Build verification failed: ${command[0]} (exit ${status})`);
  }
  return output;
}

const plist = (file, key) => checked(["plutil", "-extract", key, "raw", "-o", "-", file]).trim();

export function build(tag, output) {
  const match = tag.match(/^v(\d+\.\d+\.\d+)(?:-[0-9A-Za-z.-]+)?$/);
  if (!match) throw new Failure("Release tag must look like v0.1.0 or v0.1.0-beta.1.");
  if (process.platform !== "darwin") throw new Failure("Building and verifying the macOS app requires macOS.");
  const godot = realGodot(findGodot());
  mkdirSync(output, { recursive: true });
  const version = tag.slice(1);
  const bundleVersion = match[1];
  const artifact = path.join(output, `Starling-${tag}-macOS-universal.zip`);
  if (existsSync(artifact)) throw new Failure(`Refusing to overwrite ${artifact}; use a clean output directory.`);
  const staging = mkdtempSync(path.join(os.tmpdir(), "starling-release-"));
  try {
    const project = path.join(staging, "project");
    mkdirSync(project);
    for (const dir of ["scenes", "scripts", "assets"]) {
      cpSync(path.join(root, dir), path.join(project, dir), {
        recursive: true, filter: (src) => !/\.blend[12]$/.test(src),
      });
    }
    for (const name of ["project.godot", "export_presets.cfg"]) cpSync(path.join(root, name), path.join(project, name));
    const settings = path.join(project, "project.godot");
    writeFileSync(settings, readFileSync(settings, "utf8").replace(/^config\/version=.*$/m, `config/version="${version}"`));
    const preset = path.join(project, "export_presets.cfg");
    writeFileSync(preset, readFileSync(preset, "utf8")
      .replace(/^(application\/(?:short_version|version))=.*$/gm, `$1="${bundleVersion}"`));
    checked([godot, "--headless", "--path", project, "--editor", "--quit"], { log: path.join(output, "import.log") });
    const app = path.join(staging, "Starling.app");
    checked([godot, "--headless", "--path", project, "--export-release", "macOS", app], { log: path.join(output, "export.log") });
    const info = path.join(app, "Contents/Info.plist");
    if (plist(info, "CFBundleShortVersionString") !== bundleVersion || plist(info, "CFBundleIdentifier") !== "com.aranlucas.starling") {
      throw new Failure("Exported app metadata does not match this release.");
    }
    const executable = plist(info, "CFBundleExecutable");
    const archs = checked(["lipo", "-archs", path.join(app, "Contents/MacOS", executable)]).trim().split(/\s+/).sort();
    if (archs.join(" ") !== "arm64 x86_64") throw new Failure(`Expected a universal Apple Silicon / Intel app, got ${archs}.`);
    checked(["codesign", "--verify", "--deep", "--strict", app]);
    const archive = path.join(staging, path.basename(artifact));
    checked(["ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", app, archive]);
    // Verify the actual downloadable ZIP, outside the source project.
    const unpacked = path.join(staging, "unpacked");
    checked(["ditto", "-xk", archive, unpacked]);
    const installed = path.join(unpacked, "Starling.app");
    checked(["codesign", "--verify", "--deep", "--strict", installed]);
    checked([path.join(installed, "Contents/MacOS", executable), "--headless", "--quit-after", "10", "--", "--unlock-all"],
      { cwd: unpacked, log: path.join(output, "standalone-smoke.log") });
    renameSync(archive, artifact);
  } finally {
    rmSync(staging, { recursive: true, force: true });
  }
  const checksum = createHash("sha256").update(readFileSync(artifact)).digest("hex");
  writeFileSync(path.join(output, "SHA256SUMS.txt"), `${checksum}  ${path.basename(artifact)}\n`);
  console.log(`Verified release: ${artifact} (${statSync(artifact).size.toLocaleString("en-US")} bytes)`);
  return artifact;
}

const { values, positionals } = parseArgs({ allowPositionals: true, options: { output: { type: "string", default: "builds/release" } } });
if (positionals.length !== 1) { console.error("Usage: build_macos_release.mjs TAG [--output DIR]"); process.exit(2); }
try { build(positionals[0], path.resolve(values.output)); }
catch (e) { if (!(e instanceof Failure)) throw e; console.error(e.message); process.exit(1); }
