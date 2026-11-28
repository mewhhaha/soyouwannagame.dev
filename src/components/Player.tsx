import { Link, useNavigate } from "@tanstack/solid-router";
import { createSignal, For, onSettled, Show } from "solid-js";
import { demoOf, type Term } from "../data/terms";
import type { DemoHandle, Value } from "../engine/runner";
import { reducedMotion } from "../lib/site";
import { setTheater, theater } from "../lib/ui";
import { DemoCanvas } from "./DemoCanvas";
import {
  DefaultViewIcon,
  ExitFullscreenIcon,
  FullscreenIcon,
  GearIcon,
  NextIcon,
  PauseIcon,
  PlayIcon,
  TheaterIcon,
} from "./Icons";

/** The timeline loops every LOOP seconds; the demo itself runs forever. */
const LOOP = 30;
const SPEEDS = [0.25, 0.5, 1, 1.5, 2];
const FRAME = 1 / 30;
const clock = (t: number) => `${Math.floor(t / 60)}:${String(Math.floor(t % 60)).padStart(2, "0")}`;

/** The watch-page player: the demo with video-player controls that really drive it. */
export function Player(props: { term: Term; next?: Term; playlist?: string }) {
  const navigate = useNavigate();
  const [playing, setPlaying] = createSignal(!reducedMotion());
  const [values, setValues] = createSignal<Record<string, Value>>({});
  const [speed, setSpeed] = createSignal(1);
  const [now, setNow] = createSignal("0:01");
  const [fullscreen, setFullscreen] = createSignal(false);
  const [idle, setIdle] = createSignal(false);
  let handle: DemoHandle | undefined;
  let root: HTMLDivElement | undefined;
  let scrub: HTMLInputElement | undefined;
  let scrubbing = false;
  let idleTimer = 0;

  const initial = () => Object.fromEntries((props.term.controls ?? []).map((c) => [c.key, c.def]));
  const value = (key: string, def: Value) => values()[key] ?? def;
  const set = (key: string, v: Value) => {
    setValues((all) => ({ ...all, [key]: v }));
    handle?.set(key, v);
  };
  const togglePlay = () => {
    const next = !playing();
    setPlaying(next);
    handle?.setPlaying(next);
  };
  const seek = (t: number) => {
    handle?.seek(((t % LOOP) + LOOP) % LOOP);
    if (handle) onFrame(handle.time);
  };
  const onFrame = (t: number) => {
    const p = t % LOOP;
    if (scrub && !scrubbing) {
      scrub.value = String(p);
      scrub.style.setProperty("--progress", String(p / LOOP));
    }
    const label = clock(p);
    if (label !== now()) setNow(label);
  };
  const toggleFullscreen = () =>
    document.fullscreenElement ? document.exitFullscreen() : root?.requestFullscreen();
  const wake = () => {
    setIdle(false);
    clearTimeout(idleTimer);
    idleTimer = window.setTimeout(() => setIdle(true), 2500);
  };

  onSettled(() => {
    // Stop drawing while the player is scrolled away.
    const io = new IntersectionObserver(([e]) => handle?.setVisible(e.isIntersecting));
    if (root) io.observe(root);
    const onFs = () => setFullscreen(document.fullscreenElement === root);
    document.addEventListener("fullscreenchange", onFs);

    // Video-site keyboard shortcuts, anywhere on the watch page except while typing.
    const onKey = (e: KeyboardEvent) => {
      const t = e.target as HTMLElement;
      if (e.metaKey || e.ctrlKey || e.altKey || t.closest("input, textarea, select, [contenteditable]"))
        return;
      const key = e.key.toLowerCase();
      if (key === " " && t.closest("button, a, summary")) return;
      const step = (by: number) => (e.preventDefault(), seek((handle?.time ?? 0) + by));
      if (key === "k" || key === " ") (e.preventDefault(), togglePlay());
      else if (key === "j" || e.key === "ArrowLeft") step(-5);
      else if (key === "l" || e.key === "ArrowRight") step(5);
      else if (e.key === "," && !playing()) step(-FRAME);
      else if (e.key === "." && !playing()) step(FRAME);
      else if (key === "f") (e.preventDefault(), toggleFullscreen());
      else if (key === "t" && !fullscreen()) (e.preventDefault(), setTheater(!theater()));
      else if (e.key === "N" && e.shiftKey && props.next)
        navigate({ to: "/watch/$id", params: { id: props.next.id }, search: { playlist: props.playlist } });
      else return;
      wake();
    };
    document.addEventListener("keydown", onKey);
    return () => {
      io.disconnect();
      clearTimeout(idleTimer);
      document.removeEventListener("fullscreenchange", onFs);
      document.removeEventListener("keydown", onKey);
    };
  });

  return (
    <div
      class={["player", { paused: !playing(), idle: idle(), fullscreen: fullscreen() }]}
      ref={(el) => (root = el)}
      onPointerMove={wake}
      onPointerLeave={() => setIdle(true)}
    >
      <div class="screen" onDblClick={toggleFullscreen}>
        <DemoCanvas
          demo={demoOf(props.term)}
          active
          values={initial()}
          transitionName={`demo-${props.term.id}`}
          label={`Animated demo of ${props.term.name}. ${props.term.short}`}
          onFrame={onFrame}
          onHandle={(h) => {
            handle = h;
            h.setPlaying(playing());
          }}
        />
        <Show when={props.term.hint}>{(hint) => <p class="player-hint">{hint()}</p>}</Show>
      </div>

      <div class="chrome">
        <input
          ref={(el) => (scrub = el)}
          class="scrubber"
          type="range"
          min="0"
          max={LOOP}
          step="any"
          value="0"
          aria-label="Seek"
          aria-valuetext={`${now()} of ${clock(LOOP)}`}
          onPointerDown={() => (scrubbing = true)}
          onPointerUp={() => (scrubbing = false)}
          onInput={(e) => {
            const t = Number(e.currentTarget.value);
            e.currentTarget.style.setProperty("--progress", String(t / LOOP));
            handle?.seek(t);
          }}
        />
        <div class="chrome-row">
          <button
            type="button"
            class="chrome-button"
            aria-label={playing() ? "Pause (k)" : "Play (k)"}
            onClick={togglePlay}
          >
            {playing() ? <PauseIcon /> : <PlayIcon />}
          </button>
          <Show when={props.next}>
            {(next) => (
              <Link
                to="/watch/$id"
                params={{ id: next().id }}
                search={{ playlist: props.playlist }}
                class="chrome-button"
                aria-label={`Next: ${next().name} (Shift+N)`}
              >
                <NextIcon />
              </Link>
            )}
          </Show>
          <span class="time">
            {now()} / {clock(LOOP)}
          </span>

          <span class="chrome-spacer" />

          <For each={props.term.controls ?? []}>
            {(c) =>
              c.type === "toggle" ? (
                <button
                  type="button"
                  class="chrome-toggle"
                  aria-pressed={value(c.key, c.def) ? "true" : "false"}
                  onClick={() => set(c.key, !value(c.key, c.def))}
                >
                  {c.label}
                </button>
              ) : (
                <label class="chrome-range">
                  <span>{c.label}</span>
                  <input
                    type="range"
                    aria-label={c.label}
                    min={c.min}
                    max={c.max}
                    step={c.step}
                    value={c.def}
                    onInput={(e) => set(c.key, Number(e.currentTarget.value))}
                  />
                  <output>{String(value(c.key, c.def))}</output>
                </label>
              )
            }
          </For>

          <button type="button" class="chrome-button" aria-label="Playback speed" popovertarget="speed-menu">
            <GearIcon />
            <Show when={speed() !== 1}>
              <span class="speed-badge">{speed()}×</span>
            </Show>
          </button>
          <div id="speed-menu" class="speed-menu" popover>
            <fieldset>
              <legend>Playback speed</legend>
              <For each={SPEEDS}>
                {(s) => (
                  <label>
                    <input
                      type="radio"
                      name="speed"
                      value={s}
                      checked={s === 1}
                      onChange={() => (setSpeed(s), handle?.setSpeed(s))}
                    />
                    {s === 1 ? "Normal" : `${s}×`}
                  </label>
                )}
              </For>
            </fieldset>
          </div>
          <Show when={!fullscreen()}>
            <button
              type="button"
              class="chrome-button theater-button"
              aria-label={theater() ? "Default view (t)" : "Theater mode (t)"}
              onClick={() => setTheater(!theater())}
            >
              {theater() ? <DefaultViewIcon /> : <TheaterIcon />}
            </button>
          </Show>
          <button
            type="button"
            class="chrome-button"
            aria-label={fullscreen() ? "Exit full screen (f)" : "Full screen (f)"}
            onClick={toggleFullscreen}
          >
            {fullscreen() ? <ExitFullscreenIcon /> : <FullscreenIcon />}
          </button>
        </div>
      </div>
    </div>
  );
}
