import { Link } from "@tanstack/solid-router";
import { createSignal, onSettled, Show } from "solid-js";
import { areaById, demoOf, type Term } from "../data/terms";
import { AreaAvatar } from "./AreaAvatar";
import { DemoCanvas } from "./DemoCanvas";

const interactive = (t: Term) => !!(t.hint || t.controls?.length);

/**
 * A word as a video: the thumbnail is the live demo, still until you point at it or focus it.
 * On touch screens it plays while it's fully on screen.
 */
export function VideoCard(props: { term: Term; layout?: "grid" | "row" | "compact" }) {
  const [hovered, setHovered] = createSignal(false);
  const [inView, setInView] = createSignal(false);
  let el: HTMLAnchorElement | undefined;

  onSettled(() => {
    if (!el || matchMedia("(hover: hover)").matches) return;
    const io = new IntersectionObserver(([e]) => setInView(e.intersectionRatio > 0.9), {
      threshold: [0, 0.9],
    });
    io.observe(el);
    return () => io.disconnect();
  });

  return (
    <Link
      to="/watch/$id"
      params={{ id: props.term.id }}
      class={["video", props.layout ?? "grid"]}
      ref={(a: HTMLAnchorElement) => (el = a)}
      onPointerEnter={() => setHovered(true)}
      onPointerLeave={() => setHovered(false)}
      onFocus={() => setHovered(true)}
      onBlur={() => setHovered(false)}
    >
      <span class="thumb">
        <DemoCanvas
          demo={demoOf(props.term)}
          active={hovered() || inView()}
          transitionName={hovered() ? `demo-${props.term.id}` : undefined}
        />
        <Show when={interactive(props.term)}>
          <span class="badge">Interactive</span>
        </Show>
      </span>
      <span class="meta">
        <Show when={props.layout !== "compact"}>
          <AreaAvatar area={props.term.area} />
        </Show>
        <span class="meta-text">
          <span class="video-title">{props.term.name}</span>
          <span class="video-channel">{areaById[props.term.area]?.name}</span>
          <Show when={props.layout !== "compact"}>
            <span class="video-short">{props.term.short}</span>
          </Show>
        </span>
      </span>
    </Link>
  );
}
