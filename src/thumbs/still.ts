// What a still thumbnail is made of, and how it gets onto a canvas.
import { ctxOf, type Ctx } from "../engine/engine";
import { TH, TW } from "./kit";

/** A few loud words laid over the art. They are real text, so they stay sharp on any screen. */
export type Hook = {
  /** the words, one row per line; a ^ switches the accent colour on, and the next ^ in that row switches it off */
  t: string;
  /** where the block is pinned, as a percentage of the poster */
  x: number;
  y: number;
  /** which side of the block sits on x */
  at?: "left" | "centre" | "right";
  /** letter height, as a percentage of the poster's width */
  s?: number;
  /** tilt, in degrees */
  r?: number;
};
export type Still = { hooks: Hook[]; art: (c: Ctx) => void };

/** Draw a still at a whole-number multiple of 320 × 180, picked for the screen and the card size. */
export function paint(canvas: HTMLCanvasElement, still: Still, size: "large" | "small") {
  const dense = devicePixelRatio > 1.5;
  const k = size === "small" ? (dense ? 2 : 1) : dense ? 3 : 2;
  canvas.width = TW * k;
  canvas.height = TH * k;
  const c = ctxOf(canvas);
  c.setTransform(k, 0, 0, k, 0, 0);
  c.imageSmoothingEnabled = false;
  still.art(c);
}

const waiting = new Map<Element, () => void>();
let watcher: IntersectionObserver | undefined;
/** Run `fn` once the element is within a screen of being seen. Returns a way to call it off. */
export function whenNear(el: Element, fn: () => void): () => void {
  watcher ??= new IntersectionObserver(
    (entries) => {
      for (const e of entries) {
        if (!e.isIntersecting) continue;
        const run = waiting.get(e.target);
        waiting.delete(e.target);
        watcher!.unobserve(e.target);
        run?.();
      }
    },
    { rootMargin: "100% 0px" },
  );
  waiting.set(el, fn);
  watcher.observe(el);
  return () => {
    waiting.delete(el);
    watcher!.unobserve(el);
  };
}
