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
  /** values from the demo's controls */
  v: Record<string, Value>;
  /** scratch memory that survives between frames */
  m: Record<string, any>;
};
export type Demo = (c: Ctx, s: DemoState) => void;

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
  const dt = clamp((now - last) / 1000 || 0, 0, 0.05);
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
  /** jump to a time, in seconds */
  seek(t: number): void;
  /** playback speed; 1 is normal, 0.25 is slow motion */
  setSpeed(v: number): void;
  /** hold the pointer at a spot on the stage, as if someone were pointing there; no arguments lets go */
  point(x?: number, y?: number): void;
  /** forget what the demo remembered between frames and start again from a time, in seconds */
  restart(t?: number): void;
  readonly time: number;
  destroy(): void;
};

/** Attach a demo to a canvas. All mounted demos share one requestAnimationFrame loop. */
type MountOptions = {
  values?: Record<string, Value>;
  start?: number;
  playing?: boolean;
  /** called after every drawn frame with the demo's time */
  onFrame?: (t: number) => void;
  /** called before every frame with the real seconds since the last one; a script can steer the demo from here */
  onTick?: (dt: number) => void;
  /** the colour behind the demo, where it doesn't paint its own; the stage's near-black unless said */
  backdrop?: string;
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
    v: { ...opts.values },
    m: {},
  };
  let visible = false;
  let playing = opts.playing ?? true;
  let dead = false;
  let failed = false;
  let speed = 1;
  let ticking = false;

  const inst: Instance = {
    draw(dt) {
      if (opts.onTick && !ticking) {
        ticking = true;
        opts.onTick(dt);
        ticking = false;
      }
      dt *= speed;
      state.t += dt;
      state.dt = dt;
      if (!state.hover) {
        state.px = W / 2 + Math.cos(state.t * 0.7) * 52;
        state.py = H / 2 + Math.sin(state.t * 1.1) * 26;
      }
      ctx.setTransform(SCALE, 0, 0, SCALE, 0, 0);
      ctx.globalAlpha = 1;
      ctx.globalCompositeOperation = "source-over";
      ctx.imageSmoothingEnabled = false;
      rect(ctx, 0, 0, W, H, opts.backdrop ?? C.bg);
      try {
        demo(ctx, state);
      } catch (e) {
        if (!failed) console.error(e);
        failed = true;
        ctx.setTransform(SCALE, 0, 0, SCALE, 0, 0);
        rect(ctx, 0, 0, W, 2, C.red);
      }
      opts.onFrame?.(state.t);
    },
  };
  const sync = () => {
    if (!dead && visible && playing) {
      live.add(inst);
      kick();
    } else live.delete(inst);
  };
  const point = (e: PointerEvent) => {
    const r = canvas.getBoundingClientRect();
    state.px = clamp((e.clientX - r.left) / r.width) * W;
    state.py = clamp((e.clientY - r.top) / r.height) * H;
    state.hover = true;
    if (!playing) inst.draw(0);
  };
  const leave = () => (state.hover = false);
  canvas.addEventListener("pointermove", point);
  canvas.addEventListener("pointerdown", point);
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
    restart(t = opts.start ?? 0) {
      state.m = {};
      state.t = Math.max(0, t);
      if (!ticking) inst.draw(0);
    },
    get time() {
      return state.t;
    },
    destroy() {
      dead = true;
      sync();
      canvas.removeEventListener("pointermove", point);
      canvas.removeEventListener("pointerdown", point);
      canvas.removeEventListener("pointerleave", leave);
    },
  };
}
