// Pick a drawing size the device can keep up with. A lesson starts at full size. If its frames come
// too slowly, try a small picture. If that helped, see whether a middling one is fast enough too.
// If it didn't, the graphics card was never the problem, so go back to full size and stay there.
export type Level = "full" | "middle" | "low";

// Judge half a second of smooth play. A very slow device has shown enough after eight frames.
const FRAMES = 30;
const FEW = 8;
/** Seconds per frame. A little slower than 60 a second, so a stray late frame changes nothing. */
const SMOOTH = 1 / 48;

export function createPacer() {
  let level: Level = "full";
  let settled = false;
  let before = 0;
  let low = 0;
  let skip = 5;
  let last = 0;
  let times: number[] = [];
  function go(to: Level, done = false) {
    level = to;
    settled = done;
    skip = 5;
    times = [];
  }
  return {
    get level() {
      return level;
    },
    /** Playback stopped or jumped, so the gap to the next frame says nothing about speed. */
    pause() {
      last = 0;
    },
    /** Call once before every frame of steady playback, with the time in milliseconds. */
    frame(now: number) {
      const gap = (now - last) / 1000;
      const first = !last;
      last = now;
      if (settled || first || gap > 2) return;
      // The first frames after a change include building shaders and textures.
      if (skip-- > 0) return;
      times.push(gap);
      const enough = times.length >= FEW && times.reduce((a, b) => a + b) > 1.5;
      if (times.length < FRAMES && !enough) return;
      const typical = times.sort((a, b) => a - b)[times.length >> 1]!;
      times = [];
      if (level === "full") {
        if (typical <= SMOOTH) return;
        before = typical;
        go("low");
      } else if (level === "low") {
        low = typical;
        if (low > before * 0.85) go("full", true);
        else go("middle");
      } else if (typical <= Math.max(SMOOTH, low * 1.1)) settled = true;
      else go("low", true);
    },
  };
}
