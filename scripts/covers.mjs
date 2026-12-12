// Capture lesson covers from the running dev server: node scripts/covers.mjs [origin] [id ...]
// Opens each watch page in headless Chrome, lets the demo run, and saves its canvas as public/covers/<id>.webp.
// Pass --out DIR to write somewhere else (handy for looking at demos without touching the covers),
// --at SECONDS to wait longer before the capture, and --press to hold keys on a playable lesson:
//   --press "ArrowRight@0:2,Space@0.8:1.1"  holds → from 0 s to 2 s and Space from 0.8 s to 1.1 s.
// --gallery captures the curated moments in cover-times.json on a Vite dev server.
import times from "./cover-times.json" with { type: "json" };
import { spawn } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";

const args = process.argv.slice(2);
const curated = args.includes("--gallery");
if (curated) args.splice(args.indexOf("--gallery"), 1);
const outAt = args.indexOf("--out");
const out = outAt >= 0 ? args.splice(outAt, 2)[1] : "public/covers";
const timeAt = args.indexOf("--at");
const at = timeAt >= 0 ? Number(args.splice(timeAt, 2)[1]) : 2.5;
const pressAt = args.indexOf("--press");
const presses = (pressAt >= 0 ? args.splice(pressAt, 2)[1] : "")
  .split(",")
  .filter(Boolean)
  .map((p) => {
    const [key, span] = p.split("@");
    const [from, to] = span.split(":").map(Number);
    return { key, from, to };
  });
if (curated && (timeAt >= 0 || pressAt >= 0))
  throw new Error("Use --gallery separately from --at or --press.");
const origin = args[0]?.startsWith("http") ? args.shift() : "http://localhost:5173";
let ids = args;
if (!ids.length) {
  const { TERMS } = await import("../src/data/terms.ts");
  ids = TERMS.map((t) => t.id);
}
mkdirSync(out, { recursive: true });

const port = 9300 + Math.floor(Math.random() * 600);
const profile = mkdtempSync(path.join(tmpdir(), "cover-chrome-"));
const chrome = spawn(
  process.env.CHROME ?? "google-chrome-stable",
  [
    "--headless=new",
    // Lessons that draw with the GPU need WebGL. Headless Chrome only offers it in software by
    // default, which works anywhere but is slow enough that heavy lessons fall behind their clock.
    // COVER_GL=gpu uses the machine's real graphics card through EGL instead.
    ...(process.env.COVER_GL === "gpu"
      ? ["--enable-gpu", "--use-gl=angle", "--use-angle=gl-egl"]
      : ["--enable-unsafe-swiftshader", "--disable-gpu"]),
    `--remote-debugging-port=${port}`,
    "--window-size=1400,1000",
    "--no-first-run",
    "--user-data-dir=" + profile,
    "about:blank",
  ],
  { stdio: "ignore" },
);
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
let target;
for (let i = 0; i < 50 && !target; i++) {
  await wait(200);
  try {
    target = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === "page");
  } catch {}
}
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((r) => ws.addEventListener("open", r, { once: true }));
let seq = 0;
const pending = new Map();
ws.addEventListener("message", (e) => {
  const msg = JSON.parse(e.data);
  if (msg.id && pending.has(msg.id)) {
    pending.get(msg.id)(msg);
    pending.delete(msg.id);
  }
});
const send = (method, params = {}) =>
  new Promise((resolve) => {
    const id = ++seq;
    pending.set(id, resolve);
    ws.send(JSON.stringify({ id, method, params }));
  });
const evaluate = async (expression) => {
  const { result, error } = await send("Runtime.evaluate", {
    expression,
    awaitPromise: true,
    returnByValue: true,
  });
  if (error) throw new Error(error.message);
  if (result.exceptionDetails)
    throw new Error(result.exceptionDetails.exception?.description ?? result.exceptionDetails.text);
  return result.result.value;
};

// Run inside Chrome. Use the same Wasm, art and controls as the interactive player.
// A single page keeps the sprite sheets warm between captures.
async function gallery() {
  const { gooseDemo, loadEngine, mount } = await import("/src/demos.ts");
  const { byId, demoOf } = await import("/src/data/terms.ts");
  await loadEngine();
  window.capture = async (id, time) => {
    const term = byId[id];
    const canvas = document.createElement("canvas");
    const values = Object.fromEntries((term.controls ?? []).map((c) => [c.key, c.def]));
    if ("subtitles" in values) values.subtitles = false;
    if (id === "river-life") values.splashAt = 3.4;
    const wait = () => new Promise(requestAnimationFrame);
    const errors = [];
    const previous = console.error;
    console.error = (...args) => errors.push(args.join(" "));
    let handle;
    try {
      // Paint accumulates between frames, and the paper turn advances on a delta clock.
      const simulate = id === "ink-paint" || id === "paper-flip";
      handle = mount(canvas, gooseDemo(demoOf(term)), { playing: false, values, start: simulate ? 0 : time });
      const timeout = performance.now() + 30000;
      while (canvas.hasAttribute("data-loading")) {
        if (performance.now() > timeout) throw new Error("Artwork timeout");
        await wait();
      }
      if (simulate) {
        handle.setPlaying(true);
        handle.setVisible(true);
        while (handle.time < time) {
          if (performance.now() > timeout) throw new Error("Replay timeout");
          await wait();
        }
        handle.setPlaying(false);
      } else {
        handle.seek(time);
      }
      if (errors.length) throw new Error(errors.join("\n"));
      return canvas.toDataURL("image/webp", 0.93);
    } finally {
      console.error = previous;
      handle?.destroy();
    }
  };
}

try {
  if (curated) {
    await send("Page.navigate", { url: origin + "/src/demos.ts" });
    for (let i = 0; i < 100; i++) {
      await wait(100);
      if (await evaluate('location.pathname === "/src/demos.ts" && document.readyState === "complete"'))
        break;
    }
    await evaluate(`(${gallery.toString()})()`);
  }
  for (const id of ids) {
    if (curated) {
      const data = await evaluate(`capture(${JSON.stringify(id)}, ${times[id] ?? 2.5})`);
      writeFileSync(path.join(out, `${id}.webp`), Buffer.from(data.split(",")[1], "base64"));
      console.log(id);
      continue;
    }
    await send("Page.navigate", { url: `${origin}/watch/${id}` });
    let ok = false;
    for (let i = 0; i < 60 && !ok; i++) {
      await wait(150);
      ok = await evaluate(`!!document.querySelector(".player canvas.demo:not([data-loading])")`);
    }
    if (!ok) {
      console.error(`${id}: no canvas`);
      continue;
    }
    // Hold the scripted keys, then let the demo settle into an interesting moment.
    const t0 = Date.now();
    const events = presses
      .flatMap(({ key, from, to }) => [
        { at: from, type: "keyDown", key },
        { at: to, type: "keyUp", key },
      ])
      .sort((a, b) => a.at - b.at);
    for (const e of events) {
      const delay = t0 + e.at * 1000 - Date.now();
      if (delay > 0) await wait(delay);
      const code = e.key.length === 1 ? `Key${e.key.toUpperCase()}` : e.key === "Shift" ? "ShiftLeft" : e.key;
      await send("Input.dispatchKeyEvent", { type: e.type, key: e.key === "Space" ? " " : e.key, code });
    }
    const rest = t0 + at * 1000 - Date.now();
    if (rest > 0) await wait(rest);
    const data = await evaluate(
      `document.querySelector(".player canvas.demo:not([data-loading])").toDataURL("image/webp", 0.86)`,
    );
    if (!data) {
      console.error(`${id}: capture failed`);
      continue;
    }
    writeFileSync(path.join(out, `${id}.webp`), Buffer.from(data.split(",")[1], "base64"));
    console.log(`${id}`);
  }
} finally {
  ws.close();
  chrome.kill();
  setTimeout(() => rmSync(profile, { recursive: true, force: true }), 500);
}
