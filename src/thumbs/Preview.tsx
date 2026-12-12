import { isServer } from "@solidjs/web";
import { createEffect, createMemo, createSignal, Show } from "solid-js";
import { demoOf, type AreaId, type Term } from "../data/terms";
import type { DemoHandle } from "../engine/runner";
import { getDemoRuntime, loadDemoRuntime, type DemoRuntime } from "../lib/demoClient";
import { direct, type Tone } from "./trailer";
import { TRAILERS } from "./trailers";

/** A dark wash of each area's colour, so a preview keeps a little of its poster's mood. */
const BACKDROP: Record<AreaId, string> = {
  effects: "#2a0f3d",
  bugs: "#3a1530",
  tiles: "#0b2a17",
  light: "#0c0d28",
  camera: "#0e1c47",
  motion: "#3b0c26",
  "top-down": "#292138",
  platformer: "#0b3739",
  collision: "#3a0d0d",
  look: "#231249",
};

/** The hover preview: the word's real demo, steered by its trailer script. */
export function Preview(props: { term: Term; captions: boolean; paused?: boolean }) {
  const [tag, setTag] = createSignal("", { ownedWrite: true });
  const [tone, setTone] = createSignal<Tone>("plain", { ownedWrite: true });
  const [line, setLine] = createSignal("", { ownedWrite: true });
  let active: DemoHandle | undefined;
  let paused = false;
  createEffect(
    () => props.paused,
    (value) => {
      paused = !!value;
      active?.setPlaying(!paused);
    },
  );
  let canvas: HTMLCanvasElement | undefined;
  let cursor: HTMLElement | undefined;
  let bar: HTMLElement | undefined;

  const trailer = createMemo(() => TRAILERS[props.term.id]);

  createEffect(
    () => [props.term, trailer()] as const,
    ([term, trailer]) => {
      if (isServer || !canvas) return;
      const el = canvas;
      const observer = new IntersectionObserver(([entry]) => handle?.setVisible(entry.isIntersecting));
      let handle: DemoHandle | undefined;
      let cancelled = false;
      const start = (rt: DemoRuntime) => {
        if (cancelled) return;
        const tick = direct(trailer, () => handle, {
          canvas: el,
          cursor: trailer.cursor === false ? undefined : cursor,
          bar,
          tag(text, t) {
            setTag(text);
            setTone(t);
          },
          say: setLine,
        });
        handle = rt.mount(el, rt.gooseDemo(demoOf(term)), {
          values: Object.fromEntries((term.controls ?? []).map((c) => [c.key, c.def])),
          authoredLoop: !!term.timeline,
          onTick: tick,
          backdrop: BACKDROP[term.area],
        });
        active = handle;
        handle.setPlaying(!paused);
        tick(0);
        observer.observe(el);
      };
      const rt = getDemoRuntime();
      if (rt) start(rt);
      else void loadDemoRuntime().then(start);
      return () => {
        cancelled = true;
        observer.disconnect();
        active = undefined;
        handle?.destroy();
      };
    },
  );

  return (
    <span class="tn-preview" style={{ background: BACKDROP[props.term.area] }}>
      <canvas class="tn-stage" ref={(el) => (canvas = el)} />
      <svg class="tn-cursor" viewBox="0 0 12 18" ref={(el) => (cursor = el as unknown as HTMLElement)}>
        <path
          d="M1 1v13.5l3.4-3.2 2.3 5.4 2.2-1-2.3-5.3H11z"
          fill="#fff"
          stroke="#0e0f26"
          stroke-width="1.2"
          stroke-linejoin="round"
        />
      </svg>
      <span class="tn-notes">
        <Show when={tag()}>
          <span class={["tn-tag", tone(), trailer().tag]}>{tag()}</span>
        </Show>
        <Show when={props.captions && line()}>
          <span class={["tn-cc", trailer().captions]}>
            <span>{line()}</span>
          </span>
        </Show>
      </span>
      <span class="tn-bar" ref={(el) => (bar = el)} />
    </span>
  );
}
