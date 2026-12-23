import { createSignal, For, untrack } from "solid-js";
import type { Control } from "../data/terms";
import { reducedMotion } from "../lib/site";

type Toggle = Extract<Control, { type: "toggle" }>;
type Range = Extract<Control, { type: "range" }>;

/** Where the deck is one swipeable row. Keep in step with the same query in styles.css. */
const ONE_ROW = "(max-width: 40rem), (pointer: coarse) and (min-height: 30.0625rem)";
const SLIDE = 260;

/**
 * A lesson's options. Tap a switch to flip it, drag across a dial to change it.
 * On phones the deck stays one row tall however many options there are: dials rest
 * as small keys, and tapping one stretches it open in place.
 */
export function OptionDeck(props: {
  controls: Control[];
  flag: (c: Toggle) => boolean;
  amount: (c: Range) => number;
  onToggle: (c: Toggle, on: boolean) => void;
  onAmount: (c: Range, amount: number) => void;
}) {
  // With one or two options there is room to start with a dial already open.
  const [open, setOpen] = createSignal(
    untrack(() =>
      props.controls.length <= 2 ? props.controls.find((c) => c.type === "range")?.key : undefined,
    ),
  );
  let deck: HTMLDivElement | undefined;
  let sliding = 0;

  /** Keep the picked key in the middle of the row while its neighbours change width. */
  const centre = (key: HTMLElement) => {
    if (!deck) return;
    const row = deck;
    const from = row.scrollLeft;
    const began = performance.now();
    cancelAnimationFrame(sliding);
    const step = (now: number) => {
      const p = reducedMotion() ? 1 : Math.min(1, Math.max(0, (now - began) / SLIDE));
      const target = key.offsetLeft - (row.clientWidth - key.offsetWidth) / 2;
      const end = row.scrollWidth - row.clientWidth;
      row.scrollLeft = from + (Math.min(end, Math.max(0, target)) - from) * (1 - (1 - p) ** 3);
      if (p < 1) sliding = requestAnimationFrame(step);
    };
    sliding = requestAnimationFrame(step);
  };

  return (
    <div class="deck" role="group" aria-label="Demo options" ref={(el) => (deck = el)}>
      <For each={props.controls}>
        {(c) =>
          c.type === "toggle" ? (
            <button
              type="button"
              class="key"
              style={{ "--letters": String(c.label.length) }}
              aria-pressed={props.flag(c) ? "true" : "false"}
              onClick={(e) => {
                props.onToggle(c, !props.flag(c));
                centre(e.currentTarget);
              }}
            >
              <span class="key-lamp" />
              <span class="key-label">{c.label}</span>
            </button>
          ) : (
            <Dial
              control={c}
              amount={props.amount(c)}
              open={open() === c.key}
              onOpen={(el) => {
                setOpen(c.key);
                centre(el);
              }}
              onAmount={(amount) => props.onAmount(c, amount)}
            />
          )
        }
      </For>
    </div>
  );
}

/** A slider you drag anywhere on. The native range underneath serves keyboards and screen readers. */
function Dial(props: {
  control: Range;
  amount: number;
  open: boolean;
  onOpen: (el: HTMLElement) => void;
  onAmount: (amount: number) => void;
}) {
  const c = untrack(() => props.control);
  let root: HTMLDivElement | undefined;
  let input: HTMLInputElement | undefined;
  let press: { id: number; x: number; moved: boolean } | undefined;

  const moveTo = (clientX: number) => {
    if (!root || !input) return;
    const box = root.getBoundingClientRect();
    const p = Math.min(1, Math.max(0, (clientX - box.left) / box.width));
    // The range input snaps the value to its step.
    input.value = String(c.min + p * (c.max - c.min));
    props.onAmount(Number(input.value));
  };

  return (
    <div
      class={["key dial", { open: props.open }]}
      style={{
        "--letters": String(c.label.length),
        "--fill": String(Math.min(1, Math.max(0, (props.amount - c.min) / (c.max - c.min)))),
      }}
      ref={(el) => (root = el)}
      onPointerDown={(e) => {
        if (!e.isPrimary || e.button !== 0) return;
        if (!props.open && matchMedia(ONE_ROW).matches) return;
        press = { id: e.pointerId, x: e.clientX, moved: e.pointerType === "mouse" };
        e.currentTarget.setPointerCapture(e.pointerId);
        // A finger may be starting to scroll the page, so wait for it to move sideways or lift.
        if (press.moved) moveTo(e.clientX);
      }}
      onPointerMove={(e) => {
        if (press?.id !== e.pointerId) return;
        press.moved ||= Math.abs(e.clientX - press.x) > 4;
        if (press.moved) moveTo(e.clientX);
      }}
      onPointerUp={(e) => {
        if (press?.id !== e.pointerId) return;
        if (!press.moved) moveTo(e.clientX);
        press = undefined;
      }}
      onPointerCancel={() => (press = undefined)}
      onClick={(e) => {
        if (!props.open) props.onOpen(e.currentTarget);
      }}
    >
      <input
        ref={(el) => (input = el)}
        type="range"
        aria-label={c.label}
        min={c.min}
        max={c.max}
        step={c.step}
        value={props.amount}
        onFocus={() => {
          if (!props.open && root) props.onOpen(root);
        }}
        onInput={(e) => props.onAmount(Number(e.currentTarget.value))}
      />
      <span class="key-label" aria-hidden="true">
        {c.label}
      </span>
      <output aria-hidden="true">{props.amount}</output>
    </div>
  );
}
