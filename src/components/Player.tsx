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

const SPEEDS = [0.25, 0.5, 1, 1.5, 2];
const clock = (t: number) => `${Math.floor(t / 60)}:${String(Math.floor(t % 60)).padStart(2, "0")}`;
const wrapAngle = (angle: number) => ((((Math.round(angle) + 180) % 360) + 360) % 360) - 180;

/** The watch-page player: the demo with video-player controls that really drive it. */
export function Player(props: { term: Term; next?: Term; playlist?: string }) {
  // An authored loop starts on its first exposure. Keep free-running demos
  // on the usual timeline, with the opening instant already in motion.
  const loop = props.term.timeline?.seconds ?? 30;
  const start = props.term.timeline ? 0 : 1.3;
  const frame = 1 / (props.term.timeline?.fps ?? 30);
  const orders = props.term.id === "regiment-formation";
  const navigate = useNavigate();
  const router = useRouter();
  const { theater, setTheater } = usePrefs();
  const [playing, setPlaying] = createSignal(true);
  const [values, setValues] = createSignal<Record<string, Value>>({});
  const [speed, setSpeed] = createSignal(1);
  const [now, setNow] = createSignal(clock(start));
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
  const set = (changes: Record<string, Value>) => {
    setValues((all) => ({ ...all, ...changes }));
    handle?.setMany(changes);
  };
  // The model viewer turns once per loop. When a drag takes over,
  // start at the displayed angle so it doesn't snap to the front.
  const inspecting = () => !!value("inspect", false);
  const [heading, setHeading] = createSignal(0);
  const degrees = (t: number) => ((t % loop) / loop) * 360;
  const toggle = (key: string, on: boolean) => {
    if (key === "spin" || (key === "inspect" && value("spin", true))) {
      const yaw = on ? Number(value("yaw", 0)) : heading();
      const origin = degrees(handle?.time ?? pendingSeek ?? start);
      setHeading(yaw);
      set({ [key]: on, yaw, origin });
    } else set({ [key]: on });
  };
  const display = (key: string, def: number) =>
    key === "yaw" && inspecting() && value("spin", true) ? heading() : Number(value(key, def));
  let drag: { x: number; y: number; yaw: number; tilt: number } | undefined;
  const grab = (e: PointerEvent & { currentTarget: HTMLDivElement }) => {
    if (!e.isPrimary || e.button !== 0) return;
    e.currentTarget.setPointerCapture(e.pointerId);
    const yaw = display("yaw", 0);
    drag = { x: e.clientX, y: e.clientY, yaw, tilt: Number(value("elevation", 0)) };
    if (value("spin", true)) set({ spin: false, yaw });
  };
  const turn = (e: PointerEvent & { currentTarget: HTMLDivElement }) => {
    if (!drag || !e.isPrimary || !e.currentTarget.hasPointerCapture(e.pointerId)) return;
    const yaw = wrapAngle(drag.yaw + (270 * (drag.x - e.clientX)) / e.currentTarget.clientWidth);
    const tilt = Math.round(drag.tilt + (105 * (e.clientY - drag.y)) / e.currentTarget.clientHeight);
    const elevation = Math.min(40, Math.max(-35, tilt));
    if (yaw !== value("yaw", 0) || elevation !== value("elevation", 0)) set({ yaw, elevation });
  };
  const togglePlay = () => {
    const next = !playing();
    setPlaying(next);
    handle?.setPlaying(next);
  };
  const seek = (t: number) => {
    // Adding the duration to a positive fraction loses enough precision
    // for a single step back to land just before zero.
    const position = t - Math.floor(t / loop) * loop;
    const wrapped = loop - position < 1e-9 ? 0 : position;
    if (handle) {
      handle.seek(wrapped);
      onFrame(handle.time);
    } else {
      pendingSeek = wrapped;
      onFrame(wrapped);
    }
  };
  const onFrame = (t: number) => {
    const p = t % loop;
    if (inspecting() && value("spin", true))
      setHeading(wrapAngle(Number(value("yaw", 0)) + degrees(t) - Number(value("origin", 0))));
    if (scrub && !scrubbing) {
      scrub.value = String(p);
      scrub.style.setProperty("--progress", String(p / loop));
    }
    setNow(clock(p));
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
      const step = (by: number) => (e.preventDefault(), seek((handle?.time ?? pendingSeek ?? start) + by));
      if (key === "k" || key === " ") (e.preventDefault(), togglePlay());
      else if (key === "j" || e.key === "ArrowLeft") step(-5);
      else if (key === "l" || e.key === "ArrowRight") step(5);
      else if (e.key === "," && !playing()) step(-frame);
      else if (e.key === "." && !playing()) step(frame);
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
        onDblClick={orders ? undefined : toggleFullscreen}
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
          start={start}
          authoredLoop={!!props.term.timeline}
          values={initial()}
          label={`Animated demo of ${props.term.name}. ${props.term.short}`}
          keyboard={!!props.term.play}
          capturePointer={orders}
          onFrame={onFrame}
          onHandle={(h) => {
            handle = h;
            if (Object.keys(values()).length) h.setMany(values());
            h.setSpeed(speed());
            if (pendingSeek !== undefined) {
              h.seek(pendingSeek);
              onFrame(h.time);
              pendingSeek = undefined;
            }
            h.setPlaying(playing() && !reducedMotion());
          }}
        />
        <Show when={inspecting()}>
          <div
            class="model-orbit"
            aria-hidden="true"
            onPointerDown={grab}
            onPointerMove={turn}
            onLostPointerCapture={() => (drag = undefined)}
          />
        </Show>
      </div>

      <div class="chrome">
        <Show when={props.term.play ?? props.term.hint}>
          {(hint) => (
            <p class={["player-hint", { playable: !!props.term.play }]}>
              <Show when={props.term.play}>
                <span class="play-badge">Playable</span>
              </Show>
              {inspecting() ? "Drag to turn the model. Zoom out to see her full stance." : hint()}
            </p>
          )}
        </Show>
        <input
          ref={(el) => (scrub = el)}
          class="scrubber"
          type="range"
          min="0"
          max={loop}
          step="any"
          defaultValue={String(start)}
          style={{ "--progress": String(start / loop) }}
          aria-label="Seek"
          aria-valuetext={`${now()} of ${clock(loop)}`}
          onPointerDown={() => (scrubbing = true)}
          onPointerUp={() => (scrubbing = false)}
          onInput={(e) => {
            const t = Number(e.currentTarget.value);
            e.currentTarget.style.setProperty("--progress", String(t / loop));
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
              {now()} / {clock(loop)}
            </span>
          </div>

          <Show when={props.term.controls?.length}>
            <div class="chrome-controls">
              <For each={props.term.controls ?? []}>
                {(c) => (
                  <Show when={!c.view || c.view === (inspecting() ? "model" : "scene")}>
                    {c.type === "toggle" ? (
                      <button
                        type="button"
                        class="chrome-toggle"
                        aria-pressed={value(c.key, c.def) ? "true" : "false"}
                        onClick={() => toggle(c.key, !value(c.key, c.def))}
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
                          value={display(c.key, c.def)}
                          onInput={(e) => {
                            const change = { [c.key]: Number(e.currentTarget.value) };
                            set(c.disables ? { [c.disables]: false, ...change } : change);
                          }}
                        />
                        <output>{display(c.key, c.def)}</output>
                      </label>
                    )}
                  </Show>
                )}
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
