// On touch screens there is no hover, so the feed previews one card at a time: the fully
// visible card nearest the middle of the screen, once scrolling has paused for a moment.
const DWELL = 900;

type Entry = { el: Element; set: (on: boolean) => void; visible: boolean };
const entries = new Map<Element, Entry>();
let active: Entry | undefined;
let timer = 0;
let io: IntersectionObserver | undefined;

function choose() {
  const mid = innerHeight / 2;
  let best: Entry | undefined;
  let bestDistance = Infinity;
  for (const e of entries.values()) {
    if (!e.visible) continue;
    const r = e.el.getBoundingClientRect();
    const d = Math.abs(r.top + r.height / 2 - mid);
    if (d < bestDistance) ((best = e), (bestDistance = d));
  }
  if (best === active) return;
  active?.set(false);
  active = best;
  active?.set(true);
}
function schedule() {
  clearTimeout(timer);
  timer = window.setTimeout(choose, DWELL);
}
function onScroll() {
  active?.set(false);
  active = undefined;
  schedule();
}

/** Let a card take part. Returns a function that removes it. */
export function watchForTouchPreview(el: Element, set: (on: boolean) => void): () => void {
  if (matchMedia("(hover: hover)").matches) return () => {};
  if (!io) {
    io = new IntersectionObserver(
      (list) => {
        for (const e of list) {
          const entry = entries.get(e.target);
          if (entry) entry.visible = e.intersectionRatio > 0.85;
        }
        schedule();
      },
      { threshold: [0, 0.85] },
    );
    addEventListener("scroll", onScroll, { passive: true });
  }
  entries.set(el, { el, set, visible: false });
  io.observe(el);
  return () => {
    const entry = entries.get(el);
    io?.unobserve(el);
    entries.delete(el);
    if (entry === active) active = undefined;
  };
}
