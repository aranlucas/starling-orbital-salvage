// Install the official Linux or macOS editor and, on macOS, the export template for CI.
//   node tools/install_godot.mjs --version 4.8 --destination DIR --cache DIR
import { createHash } from "node:crypto";
import { spawnSync } from "node:child_process";
import { appendFileSync, chmodSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { parseArgs } from "node:util";

function sh(command, { capture = false } = {}) {
  const r = spawnSync(command[0], command.slice(1), { stdio: capture ? ["ignore", "pipe", "inherit"] : "inherit", maxBuffer: 1 << 29 });
  if (r.status !== 0) throw new Error(`Command failed: ${command.join(" ")}`);
  return r.stdout;
}

export function install(version, destination, cache) {
  const linux = process.platform === "linux" && process.arch === "x64";
  if (!linux && process.platform !== "darwin") throw new Error("Expected Linux x86_64 or macOS.");
  if (!/^\d+\.\d+(\.\d+)?$/.test(version)) throw new Error("Expected a stable Godot version such as 4.8.");
  mkdirSync(cache, { recursive: true });
  mkdirSync(destination, { recursive: true });
  const base = `https://github.com/godotengine/godot-builds/releases/download/${version}-stable`;
  const [major, minor] = version.split(".").map(Number);
  const arch = major > 4 || (major === 4 && minor >= 8) ? (process.arch === "arm64" ? "arm64" : "x86_64") : "universal";
  const names = linux
    ? [`Godot_v${version}-stable_linux.x86_64.zip`]
    : [`Godot_v${version}-stable_macos.${arch}.zip`, `Godot_v${version}-stable_export_templates.tpz`];
  const sums = path.join(cache, "SHA512-SUMS.txt");
  sh(["curl", "-fsSL", "--retry", "3", `${base}/SHA512-SUMS.txt`, "-o", sums]);
  const expected = {};
  for (const line of readFileSync(sums, "utf8").split("\n")) {
    const m = line.trim().match(/^(\S+)\s+(.+)$/);
    if (m) expected[m[2].replace(/^\*/, "")] = m[1];
  }
  for (const name of names) {
    if (!expected[name]) throw new Error(`No official SHA-512 checksum for ${name}.`);
    const file = path.join(cache, name);
    if (!existsSync(file)) sh(["curl", "-fL", "--retry", "3", `${base}/${name}`, "-o", file]);
    if (createHash("sha512").update(readFileSync(file)).digest("hex") !== expected[name]) {
      throw new Error(`Official SHA-512 checksum failed for ${name}; remove the cached archive before retrying.`);
    }
    console.log(`Verified official checksum: ${name}`);
  }
  let binary;
  if (linux) {
    binary = path.join(destination, "godot");
    const inner = names[0].replace(/\.zip$/, "");
    writeFileSync(binary, sh(["unzip", "-p", path.join(cache, names[0]), inner], { capture: true }));
    chmodSync(binary, 0o755);
  } else {
    // ditto preserves executable bits and app bundle metadata.
    sh(["ditto", "-xk", path.join(cache, names[0]), destination]);
    const templates = path.join(os.homedir(), "Library/Application Support/Godot/export_templates", `${version}.stable`);
    mkdirSync(templates, { recursive: true });
    writeFileSync(path.join(templates, "macos.zip"),
      sh(["unzip", "-p", path.join(cache, names[1]), "templates/macos.zip"], { capture: true }));
    binary = path.join(destination, "Godot.app/Contents/MacOS/Godot");
  }
  sh([binary, "--version"]);
  if (process.env.GITHUB_PATH) appendFileSync(process.env.GITHUB_PATH, `${path.dirname(binary)}\n`);
  console.log(`Godot installed at ${binary}`);
  return binary;
}

const { values } = parseArgs({ options: { version: { type: "string" }, destination: { type: "string" }, cache: { type: "string" } } });
if (!values.version || !values.destination || !values.cache) {
  console.error("Usage: install_godot.mjs --version V --destination DIR --cache DIR");
  process.exit(2);
}
try { install(values.version, path.resolve(values.destination), path.resolve(values.cache)); }
catch (e) { console.error(e.message); process.exit(1); }
