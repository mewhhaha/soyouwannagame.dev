import "../thumbs/thumbs.css";
import { createEffect, createMemo, createSignal, Show } from "solid-js";
import type { Term } from "../data/terms";
import { reducedMotion } from "../lib/site";
import { Preview } from "../thumbs/Preview";
import { AreaAvatar } from "./AreaAvatar";

export type ThumbnailProps = {
  term: Term;
  playing: boolean;
  captions: boolean;
  size: "large" | "small";
  eager?: boolean;
};

/** how long a card must be wanted before its preview starts, in milliseconds */
const HOLD = 120;

export function Thumbnail(props: ThumbnailProps) {
  const wanted = createMemo(() => props.playing && !reducedMotion());
  const [live, setLive] = createSignal(false, { ownedWrite: true });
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
      <img
        class="tn-art"
        src={`${import.meta.env.BASE_URL}covers/${props.term.id}.webp`}
        loading={props.eager ? "eager" : "lazy"}
        fetchpriority={props.eager ? "high" : undefined}
        decoding="async"
        alt=""
      />
      <span class="tn-author">
        <AreaAvatar area={props.term.area} size={32} />
      </span>
      <Show when={live()}>
        <Preview term={props.term} captions={props.captions} />
      </Show>
    </span>
  );
}
