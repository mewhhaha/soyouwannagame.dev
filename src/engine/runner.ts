import { waitingForArt } from "./art";
import { C, H, SCALE, W, clamp, ctxOf, rect, type Ctx } from "./engine";

export type Value = number | boolean;
/** What every demo receives each frame. */
export type DemoState = {
  /** Repaint after an external image finishes loading, even while paused. */
  redraw(): void;
  /** seconds since the demo started */
  t: number;
  /** seconds since the last frame (0 when redrawn while paused) */
  dt: number;
  /** pointer position in stage pixels; follows a gentle path when there is no pointer */
  px: number;
  py: number;
  hover: boolean;
  down: boolean;
  /** A tap can end between frames. Preserve the press position until the next draw. */
  press?: { x: number; y: number };
  /** values from the demo's controls */
  v: Record<string, Value>;
  /** keyboard input on playable demos; `live` while someone has pressed a game key recently */
  pad: Pad;
  /** scratch memory that survives between frames */
  m: Record<string, any>;
};
export type Demo = (c: Ctx, s: DemoState) => void;
export type Pad = { x: number; y: number; jump: boolean; action: boolean; live: boolean };

/** Seconds without a game key before a playable demo hands control back to its replay. */
const LIVE_FOR = 6;
export type PadKey = "left" | "right" | "up" | "down" | "jump" | "action";
export const PAD_KEYS: Record<string, PadKey> = {
  ArrowLeft: "left",
  KeyA: "left",
  ArrowRight: "right",
  KeyD: "right",
  ArrowUp: "up",
  KeyW: "up",
  ArrowDown: "down",
  KeyS: "down",
  Space: "jump",
  KeyZ: "jump",
  KeyC: "jump",
  KeyX: "action",
  ShiftLeft: "action",
  ShiftRight: "action",
};

/** Arrow keys or WASD to move, Space/Z/C to jump, X/Shift for the action button. */
function keyboard(state: DemoState) {
  const held = new Set<string>();
  // A tap shorter than a frame still counts as one held frame.
  const tapped = new Set<string>();
  let lastKey = -Infinity;
  const editable = (e: KeyboardEvent) =>
    (e.target as HTMLElement | null)?.closest?.("input, textarea, select, [contenteditable]");
  const down = (e: KeyboardEvent) => {
    const k = PAD_KEYS[e.code];
    if (!k || e.metaKey || e.ctrlKey || e.altKey || editable(e)) return;
    // Someone tabbing through the page presses Space to use a button, not to jump.
    if (k === "jump" && (e.target as HTMLElement | null)?.matches?.(":is(button, a, summary):focus-visible"))
      return;
    e.preventDefault();
    held.add(k);
    tapped.add(k);
    lastKey = performance.now();
  };
  const up = (e: KeyboardEvent) => {
    const k = PAD_KEYS[e.code];
    if (!k) return;
    held.delete(k);
    lastKey = performance.now();
  };
  let touching = false;
  const blur = () => held.clear();
  window.addEventListener("keydown", down);
  window.addEventListener("keyup", up);
  window.addEventListener("blur", blur);
  const on = (k: string) => held.has(k) || tapped.has(k);
  return {
    /** On-screen controls keep the game live until they are put away. */
    touch(on: boolean) {
      touching = on;
      held.clear();
      if (!on) lastKey = -Infinity;
    },
    press(k: PadKey, on: boolean) {
      if (on) (held.add(k), tapped.add(k));
      else held.delete(k);
    },
    sample() {
      state.pad = {
        x: +on("right") - +on("left"),
        y: +on("down") - +on("up"),
        jump: on("jump"),
        action: on("action"),
        live: touching || held.size > 0 || performance.now() - lastKey < LIVE_FOR * 1000,
      };
      tapped.clear();
    },
    destroy() {
      window.removeEventListener("keydown", down);
      window.removeEventListener("keyup", up);
      window.removeEventListener("blur", blur);
    },
  };
}

export const num = (s: DemoState, key: string, fallback: number) => {
  const v = s.v[key];
  return typeof v === "number" ? v : fallback;
};
export const flag = (s: DemoState, key: string, fallback = true) => {
  const v = s.v[key];
  return typeof v === "boolean" ? v : fallback;
};

type Instance = { draw(dt: number): void };
const live = new Set<Instance>();
let raf = 0;
let last = 0;

function frame(now: number) {
  raf = 0;
  // the first frame after a start can carry a timestamp from just before it: never run time backwards
  const dt = clamp((now - last) / 1000 || 0, 0, 0.5);
  last = now;
  for (const inst of live) inst.draw(dt);
  if (live.size) raf = requestAnimationFrame(frame);
}
function kick() {
  if (raf || !live.size) return;
  last = performance.now();
  raf = requestAnimationFrame(frame);
}

export type DemoHandle = {
  setVisible(v: boolean): void;
  setPlaying(v: boolean): void;
  set(key: string, v: Value): void;
  /** Apply a linked set of controls in a single draw, even while paused. */
  setMany(values: Record<string, Value>): void;
  /** jump to a time, in seconds */
  seek(t: number): void;
  /** playback speed; 1 is normal, 0.25 is slow motion */
  setSpeed(v: number): void;
  /** hold the pointer at a spot on the stage, as if someone were pointing there; no arguments lets go */
  point(x?: number, y?: number): void;
  /** hand a playable demo to on-screen controls, or back to its replay */
  touch(on: boolean): void;
  /** hold or let go of a game control, as the keyboard would */
  press(key: PadKey, down: boolean): void;
  /** forget what the demo remembered between frames and start again from a time, in seconds */
  restart(t?: number): void;
  readonly time: number;
  destroy(): void;
};

/** Attach a demo to a canvas. All mounted demos share one requestAnimationFrame loop. */
type MountOptions = {
  values?: Record<string, Value>;
  start?: number;
  /** Wait for the opening pose, then sample the animation by elapsed time. */
  authoredLoop?: boolean;
  playing?: boolean;
  /** called after every drawn frame with the demo's time */
  onFrame?: (t: number) => void;
  /** called before every frame with the real seconds since the last one; a script can steer the demo from here */
  onTick?: (dt: number) => void;
  /** the colour behind the demo, where it doesn't paint its own; the stage's near-black unless said */
  backdrop?: string;
  /** let the arrow keys, Space, Z, X and Shift steer the demo */
  keyboard?: boolean;
  /** Deliver both ends of a primary drag, even between frames or outside the canvas. */
  capturePointer?: boolean;
};

export function mount(canvas: HTMLCanvasElement, demo: Demo, opts: MountOptions = {}): DemoHandle {
  canvas.width = W * SCALE;
  canvas.height = H * SCALE;
  const ctx = ctxOf(canvas);
  const state: DemoState = {
    redraw: () => {
      if (!dead) inst.draw(0);
    },
    t: opts.start ?? 0,
    dt: 0,
    px: W / 2,
    py: H / 2,
    hover: false,
    down: false,
    v: { ...opts.values },
    m: {},
    pad: { x: 0, y: 0, jump: false, action: false, live: false },
  };
  const keys = opts.keyboard ? keyboard(state) : undefined;
  let visible = false;
  let playing = opts.playing ?? true;
  let dead = false;
  let failed = false;
  let speed = 1;
  let ticking = false;
  let ready = false;
  canvas.dataset.loading = "";

  const inst: Instance = {
    draw(dt) {
      if (opts.authoredLoop) {
        if (dt && !ready) return;
      } else {
        // Live simulations still need a small step for stable physics.
        dt = Math.min(dt, 0.05);
      }
      if (opts.onTick && !ticking) {
        ticking = true;
        opts.onTick(dt);
        ticking = false;
      }
      if (dt) keys?.sample();
      dt *= speed;
      state.t += dt;
      state.dt = dt;
      if (!state.hover) {
        state.px = W / 2 + Math.cos(state.t * 0.7) * 52;
        state.py = H / 2 + Math.sin(state.t * 1.1) * 26;
      }
      ctx.setTransform(canvas.width / W, 0, 0, canvas.height / H, 0, 0);
      ctx.globalAlpha = 1;
      ctx.globalCompositeOperation = "source-over";
      ctx.imageSmoothingEnabled = false;
      rect(ctx, 0, 0, W, H, opts.backdrop ?? C.bg);
      try {
        demo(ctx, state);
      } catch (e) {
        if (!failed) console.error(e);
        failed = true;
        ctx.setTransform(canvas.width / W, 0, 0, canvas.height / H, 0, 0);
        rect(ctx, 0, 0, W, 2, C.red);
      }
      if (!ready && !waitingForArt(state.redraw)) {
        ready = true;
        delete canvas.dataset.loading;
      }
      if (ready) state.press = undefined;
      opts.onFrame?.(state.t);
    },
  };
  const sync = () => {
    if (!dead && visible && playing) {
      live.add(inst);
      kick();
    } else live.delete(inst);
  };
  let captured: number | undefined;
  const point = (e: PointerEvent) => {
    if (captured !== undefined && captured !== e.pointerId) return;
    const r = canvas.getBoundingClientRect();
    state.px = clamp((e.clientX - r.left) / r.width) * W;
    state.py = clamp((e.clientY - r.top) / r.height) * H;
    state.hover = true;
    if (e.type === "pointerdown" && e.button === 0 && e.isPrimary) {
      state.press = { x: state.px, y: state.py };
    }
    if (!playing || (opts.capturePointer && e.type !== "pointermove")) inst.draw(0);
  };
  const down = (e: PointerEvent) => {
    if (opts.capturePointer) {
      if (!e.isPrimary || e.button !== 0 || captured !== undefined) return;
      captured = e.pointerId;
      canvas.setPointerCapture(captured);
    }
    state.down = true;
    point(e);
  };
  const up = (e: PointerEvent) => {
    if (opts.capturePointer && captured !== e.pointerId) return;
    state.down = false;
    if (opts.capturePointer) {
      captured = undefined;
      if (e.type === "pointerup") point(e);
      else {
        state.hover = false;
        state.press = undefined;
        inst.draw(0);
      }
    }
  };
  const leave = () => {
    if (captured !== undefined) return;
    state.hover = false;
    state.down = false;
  };
  canvas.addEventListener("pointermove", point);
  canvas.addEventListener("pointerdown", down);
  canvas.addEventListener("pointerup", up);
  canvas.addEventListener("pointercancel", up);
  if (opts.capturePointer) canvas.addEventListener("lostpointercapture", up);
  canvas.addEventListener("pointerleave", leave);
  inst.draw(0);

  return {
    setVisible(v) {
      visible = v;
      sync();
    },
    setPlaying(v) {
      playing = v;
      sync();
      if (!v) inst.draw(0);
    },
    set(key, v) {
      state.v[key] = v;
      if (!ticking && (!playing || !visible)) inst.draw(0);
    },
    setMany(values) {
      Object.assign(state.v, values);
      if (!ticking && (!playing || !visible)) inst.draw(0);
    },
    seek(t) {
      state.t = Math.max(0, t);
      if (!ticking) inst.draw(0);
    },
    setSpeed(v) {
      speed = v;
    },
    point(x, y) {
      state.hover = x != null && y != null;
      if (state.hover) {
        state.px = clamp(x!, 0, W);
        state.py = clamp(y!, 0, H);
      }
    },
    touch(on) {
      keys?.touch(on);
    },
    press(key, down) {
      keys?.press(key, down);
    },
    restart(t = opts.start ?? 0) {
      state.m.release?.();
      state.m = {};
      state.t = Math.max(0, t);
      if (!ticking) inst.draw(0);
    },
    get time() {
      return state.t;
    },
    destroy() {
      dead = true;
      state.m.release?.();
      sync();
      keys?.destroy();
      canvas.removeEventListener("pointermove", point);
      canvas.removeEventListener("pointerdown", down);
      canvas.removeEventListener("pointerup", up);
      canvas.removeEventListener("pointercancel", up);
      if (opts.capturePointer) canvas.removeEventListener("lostpointercapture", up);
      canvas.removeEventListener("pointerleave", leave);
    },
  };
}
