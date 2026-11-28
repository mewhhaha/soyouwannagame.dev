// A trailer is a short looping script that steers a demo: it flips the controls, moves the pointer,
// frames the shot and says what you are looking at.
import { clamp, ease, lerp, type Pt } from "../engine/engine";
import type { DemoHandle, Value } from "../engine/runner";

/** Where the trailer camera looks: a point on the 160 × 100 stage, and a zoom. */
export type Cam = readonly [x: number, y: number, zoom: number];
export type Tone = "on" | "off" | "plain";
export type Shot = {
  /** how long the shot lasts, in seconds */
  d: number;
  /** control values to switch to as the shot starts */
  set?: Record<string, Value>;
  /** control values that change through the shot; u runs from 0 to 1 */
  vary?: (u: number) => Record<string, Value>;
  /** restart the demo at this time as the shot starts */
  at?: number;
  /** demo speed during the shot; 1 unless said */
  speed?: number;
  /** the corner tag naming what is on screen; carried over from the shot before unless given */
  tag?: string | ((u: number, p: Pt) => string);
  tone?: Tone;
  /** the caption, or several cues sharing the shot equally; carried over from the shot before unless given */
  say?: string | string[];
  /** where the scripted pointer is at u from 0 to 1 */
  point?: (u: number) => Pt;
  /** where the camera settles; carried over from the shot before unless given */
  cam?: Cam;
};
export type Trailer = {
  shots: Shot[];
  /** show a pointer where the script points; true unless said */
  cursor?: boolean;
  /** which top corner the tag sits in, for demos that keep something in the left one */
  tag?: "right";
  /** where captions go, for demos whose point is along the bottom edge */
  captions?: "top";
};

export const FULL: Cam = [80, 50, 1];

/** A smooth pointer path through some points. */
export function path(...pts: Pt[]): (u: number) => Pt {
  const n = pts.length - 1;
  const at = (i: number) => pts[clamp(i, 0, n)];
  return (u) => {
    const f = clamp(ease.inOut(u)) * n,
      i = Math.min(n - 1, Math.floor(f)),
      t = f - i;
    const [a, b, c, d] = [at(i - 1), at(i), at(i + 1), at(i + 2)];
    // Catmull-Rom: passes through every point without sharp corners
    const axis = (k: 0 | 1) =>
      0.5 *
      (2 * b[k] +
        (c[k] - a[k]) * t +
        (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * t * t +
        (3 * b[k] - a[k] - 3 * c[k] + d[k]) * t * t * t);
    return [axis(0), axis(1)];
  };
}
/** A pointer circling a spot. */
export const orbit =
  (cx: number, cy: number, rx: number, ry: number, turns = 1, from = 0) =>
  (u: number): Pt => [
    cx + Math.cos((from + u * turns) * Math.PI * 2) * rx,
    cy + Math.sin((from + u * turns) * Math.PI * 2) * ry,
  ];

export type Stage = {
  canvas: HTMLCanvasElement;
  cursor?: HTMLElement;
  bar?: HTMLElement;
  tag(text: string, tone: Tone): void;
  say(text: string): void;
};

/** Play a trailer on a mounted demo. Returns the function to call before every frame. */
export function direct(trailer: Trailer, handle: () => DemoHandle | undefined, stage: Stage) {
  // fill in what each shot inherits from the one before
  let carry: Shot = { d: 0, tag: "", tone: "plain", say: "", cam: FULL };
  const shots = trailer.shots.map((s, i) => {
    carry = {
      ...carry,
      ...s,
      at: i ? s.at : (s.at ?? 0),
      set: s.set,
      vary: s.vary,
      point: s.point,
      tone: s.tag === undefined ? carry.tone : (s.tone ?? "plain"),
      // a shot that says nothing new keeps the last cue of the one before on screen
      say: s.say ?? (typeof carry.say === "string" ? carry.say : carry.say?.at(-1)),
    };
    return { ...carry, speed: s.speed ?? 1, cam: carry.cam ?? FULL };
  });
  const starts: number[] = [];
  let total = 0;
  for (const s of shots) {
    starts.push(total);
    total += s.d;
  }

  let T = 0,
    cur = -1,
    cam: Cam = shots[0].cam,
    camFrom: Cam = cam;
  const enter = (h: DemoHandle, i: number) => {
    const s = shots[i];
    if (s.set) for (const [k, v] of Object.entries(s.set)) h.set(k, v);
    if (s.at != null) h.restart(s.at);
    h.setSpeed(s.speed);
    // a loop back to the first shot is a cut, not a pan
    camFrom = i ? cam : s.cam;
    cur = i;
  };

  let busy = false;
  return (dt: number) => {
    const h = handle();
    if (!h || busy) return;
    busy = true;
    T += dt;
    if (T >= total) T %= total;
    let i = shots.length - 1;
    while (i > 0 && T < starts[i]) i--;
    if (i !== cur) enter(h, i);
    const s = shots[i],
      u = clamp((T - starts[i]) / s.d);

    if (s.vary) for (const [k, v] of Object.entries(s.vary(u))) h.set(k, v);
    const p: Pt | undefined = s.point?.(u);
    if (p) h.point(p[0], p[1]);
    else h.point();

    const k = ease.inOut(clamp((T - starts[i]) / Math.min(0.9, s.d)));
    cam = [lerp(camFrom[0], s.cam[0], k), lerp(camFrom[1], s.cam[1], k), lerp(camFrom[2], s.cam[2], k)];
    // the stage is 100cqi × 62.5cqi; the card shows a 100cqi × 56.25cqi window onto it
    const z = cam[2],
      unit = z * 0.625,
      tx = z < 1 ? (100 - 100 * z) / 2 : clamp(50 - cam[0] * unit, 100 - 100 * z, 0),
      ty = 62.5 * z < 56.25 ? (56.25 - 62.5 * z) / 2 : clamp(28.125 - cam[1] * unit, 56.25 - 62.5 * z, 0);
    stage.canvas.style.transform = `translate(${tx.toFixed(3)}cqi,${ty.toFixed(3)}cqi) scale(${z.toFixed(4)})`;
    if (stage.cursor) {
      stage.cursor.style.visibility = p ? "visible" : "hidden";
      if (p)
        stage.cursor.style.transform = `translate(${(tx + p[0] * unit).toFixed(3)}cqi,${(ty + p[1] * unit).toFixed(3)}cqi)`;
    }
    if (stage.bar) stage.bar.style.transform = `scaleX(${(T / total).toFixed(4)})`;
    stage.tag(typeof s.tag === "function" ? s.tag(u, p ?? [0, 0]) : (s.tag ?? ""), s.tone ?? "plain");
    const cues = typeof s.say === "string" ? [s.say] : (s.say ?? [""]);
    stage.say(cues[Math.min(cues.length - 1, Math.floor(u * cues.length))]);
    busy = false;
  };
}
