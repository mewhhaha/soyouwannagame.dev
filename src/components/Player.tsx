import { createSignal, For, onSettled, Show } from "solid-js";
import { demoOf, type Control, type Term } from "../data/terms";
import type { DemoHandle, Value } from "../engine/runner";
import { reducedMotion } from "../lib/site";
import { DemoCanvas } from "./DemoCanvas";

const PlayIcon = () => (
  <svg width="16" height="16" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">
    <path d="M4 2.5v11l9-5.5z" />
  </svg>
);
const PauseIcon = () => (
  <svg width="16" height="16" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">
    <path d="M4 2.5h3v11H4zm5 0h3v11H9z" />
  </svg>
);

/** The watch-page player: the demo, a play/pause button, and the demo's own controls. */
export function Player(props: { term: Term }) {
  const [playing, setPlaying] = createSignal(!reducedMotion());
  const [values, setValues] = createSignal<Record<string, Value>>({});
  let handle: DemoHandle | undefined;
  let frame: HTMLDivElement | undefined;

  const initial = () => Object.fromEntries((props.term.controls ?? []).map((c) => [c.key, c.def]));
  const value = (c: Control) => values()[c.key] ?? c.def;
  const set = (key: string, v: Value) => {
    setValues((all) => ({ ...all, [key]: v }));
    handle?.set(key, v);
  };
  const toggle = () => {
    const next = !playing();
    setPlaying(next);
    handle?.setPlaying(next);
  };

  // Stop drawing while the player is scrolled away.
  onSettled(() => {
    if (!frame) return;
    const io = new IntersectionObserver(([e]) => handle?.setVisible(e.isIntersecting));
    io.observe(frame);
    return () => io.disconnect();
  });

  return (
    <div
      class="player"
      ref={(el) => (frame = el)}
      onKeyDown={(e) => {
        if (e.key === "k" && !(e.target instanceof HTMLInputElement)) toggle();
      }}
    >
      <div class="screen">
        <DemoCanvas
          demo={demoOf(props.term)}
          active
          values={initial()}
          transitionName={`demo-${props.term.id}`}
          label={`Animated demo of ${props.term.name}. ${props.term.short}`}
          onHandle={(h) => {
            handle = h;
            h.setPlaying(playing());
          }}
        />
      </div>
      <div class="player-bar">
        <button
          type="button"
          class="play"
          aria-label={playing() ? "Pause" : "Play"}
          aria-keyshortcuts="k"
          onClick={toggle}
        >
          {playing() ? <PauseIcon /> : <PlayIcon />}
        </button>
        <For each={props.term.controls ?? []}>
          {(c) =>
            c.type === "toggle" ? (
              <label class="ctl">
                <input
                  type="checkbox"
                  role="switch"
                  checked={c.def}
                  onChange={(e) => set(c.key, e.currentTarget.checked)}
                />
                {c.label}
              </label>
            ) : (
              <label class="ctl">
                {c.label}
                <input
                  type="range"
                  min={c.min}
                  max={c.max}
                  step={c.step}
                  value={c.def}
                  onInput={(e) => set(c.key, Number(e.currentTarget.value))}
                />
                <output>{String(value(c))}</output>
              </label>
            )
          }
        </For>
        <Show when={props.term.hint}>{(hint) => <span class="player-hint">{hint()}</span>}</Show>
      </div>
    </div>
  );
}
