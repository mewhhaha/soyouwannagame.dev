import "../thumbs/thumbs.css";
import { createEffect, createMemo, createSignal, For, Show } from "solid-js";
import type { Term } from "../data/terms";
import { reducedMotion } from "../lib/site";
import { Preview } from "../thumbs/Preview";
import { paint, whenNear, type Hook } from "../thumbs/still";
import { stillOf } from "../thumbs/stills";

export type ThumbnailProps = { term: Term; playing: boolean; captions: boolean; size: "large" | "small" };

const SIDE = { left: "0", centre: "-50%", right: "-100%" };
/** how long a card must be wanted before its preview starts, in milliseconds */
const HOLD = 120;

function HookText(props: { hook: Hook }) {
  const lines = () => props.hook.t.split("\n");
  return (
    <span
      class="tn-hook"
      style={{
        left: `${props.hook.x}%`,
        top: `${props.hook.y}%`,
        "font-size": `${props.hook.s ?? 13}cqi`,
        "text-align": props.hook.at === "centre" ? "center" : (props.hook.at ?? "left"),
        translate: `${SIDE[props.hook.at ?? "left"]} 0`,
        rotate: `${props.hook.r ?? 0}deg`,
      }}
    >
      <For each={lines()} keyed={false}>
        {(line, i) => (
          <>
            {i ? "\n" : ""}
            <For each={line().split("^")} keyed={false}>
              {(part, k) => (
                <Show when={k % 2} fallback={part()}>
                  <b>{part()}</b>
                </Show>
              )}
            </For>
          </>
        )}
      </For>
    </span>
  );
}

/**
 * A word's thumbnail. Still, it is a drawn poster: painted once, then left alone.
 * Playing, it is a short captioned trailer of the real demo.
 */
export function Thumbnail(props: ThumbnailProps) {
  const still = createMemo(() => stillOf(props.term));
  const wanted = createMemo(() => props.playing && !reducedMotion());
  const [live, setLive] = createSignal(false, { ownedWrite: true });
  let canvas: HTMLCanvasElement | undefined;

  createEffect(
    () => [still(), props.size] as const,
    ([s, size]) => {
      const el = canvas;
      if (el) return whenNear(el, () => paint(el, s, size));
    },
  );
  // A pointer sweeping across the feed shouldn't start a demo on every card it crosses.
  createEffect(wanted, (on) => {
    if (!on) {
      setLive(false);
      return;
    }
    const timer = setTimeout(() => setLive(true), HOLD);
    return () => clearTimeout(timer);
  });

  return (
    <span class={["tn", `tn-${props.size}`]} aria-hidden="true">
      <canvas class="tn-art" ref={(el) => (canvas = el)} />
      <For each={still().hooks}>{(h) => <HookText hook={h} />}</For>
      <Show when={live()}>
        <Preview term={props.term} captions={props.captions} />
      </Show>
    </span>
  );
}
