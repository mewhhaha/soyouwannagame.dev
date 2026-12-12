import { Link, useRouterState } from "@tanstack/solid-router";
import { createSignal, onSettled, Show } from "solid-js";
import { areaById, type Term } from "../data/terms";
import { usePrefs } from "../lib/prefs";
import { reducedMotion } from "../lib/site";
import { watchForTouchPreview } from "../lib/touchPreview";
import { AreaAvatar } from "./AreaAvatar";
import { Thumbnail } from "./Thumbnail";

export const isInteractive = (t: Term) => !!(t.play || t.hint || t.controls?.length);

/**
 * A word as a video. The thumbnail is the live demo: still until you point at it or focus it,
 * then it plays like a preview. On touch screens the card nearest the middle of the screen plays.
 */
export function VideoCard(props: {
  term: Term;
  playlist?: string;
  layout?: "grid" | "row" | "compact";
  eager?: boolean;
}) {
  const { captions } = usePrefs();
  const transitioning = useRouterState({
    select: (s) =>
      props.layout !== "compact" && /^\/watch\/([\w-]+)\/?$/.exec(s.location.pathname)?.[1] === props.term.id,
  });
  const [hovered, setHovered] = createSignal(false);
  const [inView, setInView] = createSignal(false);
  const playing = () => hovered() || inView();
  let el: HTMLAnchorElement | undefined;

  // Do not autoplay a second renderer beside the watch player. Compact cards still preview on hover or focus.
  onSettled(() => (el && props.layout !== "compact" ? watchForTouchPreview(el, setInView) : undefined));

  return (
    <Link
      to="/watch/$id"
      viewTransition={props.layout === "compact" ? false : undefined}
      params={{ id: props.term.id }}
      search={{ playlist: props.playlist }}
      class={[
        "video",
        `layout-${props.layout ?? "grid"}`,
        { playing: playing(), previewing: playing() && !reducedMotion() },
      ]}
      ref={(a: HTMLAnchorElement) => (el = a)}
      onPointerEnter={() => setHovered(true)}
      onPointerLeave={() => setHovered(false)}
      onFocus={() => setHovered(true)}
      onBlur={() => setHovered(false)}
    >
      <span
        class="thumb"
        style={{
          "view-transition-name": transitioning() ? `demo-${props.term.id}` : "none",
        }}
      >
        <Thumbnail
          term={props.term}
          playing={playing()}
          captions={captions()}
          size={props.layout === "compact" ? "small" : "large"}
          eager={props.eager}
        />
        <Show when={isInteractive(props.term)}>
          <span class="badge">Interactive</span>
        </Show>
      </span>
      <span class="details">
        <Show when={props.layout === "grid"}>
          <AreaAvatar area={props.term.area} />
        </Show>
        <span class="details-text">
          <span class="video-title">{props.term.problem}</span>
          <span class="video-byline video-answer">
            <strong>{props.term.name}</strong>
            <Show when={props.term.game}>{(game) => <> · {game()}</>}</Show>
          </span>
          <span class="video-byline">
            <Show when={props.layout === "row"}>
              <AreaAvatar area={props.term.area} size={24} />
            </Show>
            By {areaById[props.term.area]?.guide}
          </span>
          <Show when={props.layout === "row"}>
            <span class="video-desc">{props.term.short}</span>
          </Show>
        </span>
      </span>
    </Link>
  );
}
