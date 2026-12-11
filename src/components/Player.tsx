import { isServer } from "@solidjs/web";
import { Link, useNavigate, useRouter } from "@tanstack/solid-router";
import { createEffect, createSignal, For, onSettled, Show } from "solid-js";
import { demoOf, type Term } from "../data/terms";
import { PAD_KEYS, type DemoHandle, type Value } from "../engine/runner";
import { usePrefs } from "../lib/prefs";
import { reducedMotion } from "../lib/site";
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
const START = 1.3;
const SPEEDS = [0.25, 0.5, 1, 1.5, 2];
const FRAME = 1 / 30;
const clock = (t: number) => `${Math.floor(t / 60)}:${String(Math.floor(t % 60)).padStart(2, "0")}`;

/** The watch-page player: the demo with video-player controls that really drive it. */
export function Player(props: { term: Term; next?: Term; playlist?: string }) {
  const navigate = useNavigate();
  const router = useRouter();
  const { theater, setTheater } = usePrefs();
  const [playing, setPlaying] = createSignal(true);
  const [values, setValues] = createSignal<Record<string, Value>>({});
  const [speed, setSpeed] = createSignal(1);
  const [now, setNow] = createSignal(clock(START));
  const [fullscreen, setFullscreen] = createSignal(false);
  const [idle, setIdle] = createSignal(false);
  let handle: DemoHandle | undefined;
  let root: HTMLDivElement | undefined;
  let scrub: HTMLInputElement | undefined;
  let scrubbing = false;
  let idleTimer = 0;
  let pendingSeek: number | undefined;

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
    const wrapped = ((t % LOOP) + LOOP) % LOOP;
    if (handle) {
      handle.seek(wrapped);
      onFrame(handle.time);
    } else {
      pendingSeek = wrapped;
      onFrame(wrapped);
    }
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

  createEffect(
    () => [props.next?.id, props.playlist] as const,
    ([id, playlist]) => {
      if (isServer || !id) return;
      void router.preloadRoute({ to: "/watch/$id", params: { id }, search: { playlist } }).catch(() => {});
    },
  );

  onSettled(() => {
    if (reducedMotion()) {
      setPlaying(false);
      handle?.setPlaying(false);
    }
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
      // On a playable lesson the game keys belong to the game.
      if (props.term.play && e.code in PAD_KEYS) return;
      const key = e.key.toLowerCase();
      if (key === " " && t.closest("button, a, summary")) return;
      const step = (by: number) => (e.preventDefault(), seek((handle?.time ?? pendingSeek ?? START) + by));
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
      <div
        class="screen"
        style={{ "view-transition-name": `demo-${props.term.id}` }}
        onDblClick={toggleFullscreen}
      >
        <img
          class="demo-poster"
          src={`${import.meta.env.BASE_URL}covers/${props.term.id}.webp`}
          alt=""
          aria-hidden="true"
          fetchpriority="high"
        />
        <DemoCanvas
          demo={demoOf(props.term)}
          active
          values={initial()}
          label={`Animated demo of ${props.term.name}. ${props.term.short}`}
          keyboard={!!props.term.play}
          onFrame={onFrame}
          onHandle={(h) => {
            handle = h;
            for (const [k, v] of Object.entries(values())) h.set(k, v);
            h.setSpeed(speed());
            if (pendingSeek !== undefined) {
              h.seek(pendingSeek);
              onFrame(h.time);
              pendingSeek = undefined;
            }
            h.setPlaying(playing() && !reducedMotion());
          }}
        />
      </div>

      <div class="chrome">
        <Show when={props.term.play ?? props.term.hint}>
          {(hint) => (
            <p class={["player-hint", { playable: !!props.term.play }]}>
              <Show when={props.term.play}>
                <span class="play-badge">Playable</span>
              </Show>
              {hint()}
            </p>
          )}
        </Show>
        <input
          ref={(el) => (scrub = el)}
          class="scrubber"
          type="range"
          min="0"
          max={LOOP}
          step="any"
          defaultValue={String(START)}
          style={{ "--progress": String(START / LOOP) }}
          aria-label="Seek"
          aria-valuetext={`${now()} of ${clock(LOOP)}`}
          onPointerDown={() => (scrubbing = true)}
          onPointerUp={() => (scrubbing = false)}
          onInput={(e) => {
            const t = Number(e.currentTarget.value);
            e.currentTarget.style.setProperty("--progress", String(t / LOOP));
            if (handle) handle.seek(t);
            else {
              pendingSeek = t;
              onFrame(t);
            }
          }}
        />
        <div class="chrome-row">
          <div class="chrome-start">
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
          </div>

          <Show when={props.term.controls?.length}>
            <div class="chrome-controls">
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
                        defaultValue={c.def}
                        onInput={(e) => {
                          if (c.disables) set(c.disables, false);
                          set(c.key, Number(e.currentTarget.value));
                        }}
                      />
                      <output>{String(value(c.key, c.def))}</output>
                    </label>
                  )
                }
              </For>
            </div>
          </Show>

          <div class="chrome-end">
            <button
              type="button"
              class="chrome-button"
              aria-label="Playback speed"
              popovertarget="speed-menu"
            >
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
    </div>
  );
}
