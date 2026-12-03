// Compile exactly the lesson files the watch page displays into a single Wasm library.
import { execFileSync, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdtempSync,
  readFileSync,
  writeFileSync,
  cpSync,
  readdirSync,
  rmSync,
  mkdirSync,
  renameSync,
} from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";

const release = "v2026.4-7";
const bundle = `goose-to-wasm-${release}-linux-x64`;
const cache = path.resolve("node_modules/.cache/goose");
const installed = path.join(cache, bundle, "bin/goosew");
// Modules every lesson can import. They are not lessons themselves.
const shared = new Set(["stage.goose", "kit.goose"]);
const temp = mkdtempSync(path.join(tmpdir(), "goose-lessons-"));

async function compiler() {
  if (
    spawnSync("goosew", ["--version"], { encoding: "utf8" }).stdout?.startsWith(`goose-to-wasm ${release} `)
  )
    return "goosew";
  if (process.platform !== "linux" || process.arch !== "x64")
    throw new Error(`Install goosew ${release} on PATH to build the lessons.`);
  if (existsSync(installed)) return installed;
  const url = `https://github.com/mewhhaha/goose-to-wasm/releases/download/${release}/${bundle}.tar.gz`;
  const response = await fetch(url);
  if (!response.ok) throw new Error(`Downloading goosew failed (HTTP ${response.status}).`);
  const archive = Buffer.from(await response.arrayBuffer());
  if (
    createHash("sha256").update(archive).digest("hex") !==
    "e2a73298af8c0d7ae522625d5db578f7faa328fd6c4480f48c27e715c43fb573"
  )
    throw new Error("Unexpected goosew archive checksum");
  const file = path.join(temp, "compiler.tgz");
  writeFileSync(file, archive);
  mkdirSync(cache, { recursive: true });
  execFileSync("tar", ["-xzf", file, "-C", cache]);
  return installed;
}

try {
  const dir = path.join(temp, "demos");
  cpSync("src/demos", dir, { recursive: true });
  const lessons = readdirSync(dir)
    .filter((file) => !shared.has(file) && file.endsWith(".goose"))
    .sort();
  const entry = path.join(dir, "lessons.goose");
  writeFileSync(entry, lessons.map((file) => `import ${file.slice(0, -6)};`).join("\n"));
  const output = path.join(dir, "lessons.wasm");
  execFileSync(await compiler(), [entry, "--library", "--target", "wasm-direct", "--wasm-max-pages", "512", "-O2", "-o", output], {
    stdio: "inherit",
  });
  const bytes = readFileSync(output);
  const exports = new Set(
    WebAssembly.Module.exports(new WebAssembly.Module(bytes)).map((entry) => entry.name),
  );
  for (const file of lessons) {
    const id = file.slice(0, -6).replaceAll("_", "-");
    if (!exports.has(id)) throw new Error(`${file} must export a frame function named ${id}`);
  }
  const dest = "src/engine/lessons.wasm";
  if (!existsSync(dest) || !bytes.equals(readFileSync(dest))) {
    const pending = dest + "." + process.pid;
    writeFileSync(pending, bytes);
    renameSync(pending, dest);
  }
  console.log(`Compiled ${lessons.length} Goose lessons.`);
} finally {
  rmSync(temp, { recursive: true, force: true });
}
