import { createSignal, For, Show } from "solid-js";
import type { Control } from "../data/terms";
import { CloseIcon, GearIcon } from "./Icons";

type Toggle = Extract<Control, { type: "toggle" }>;
type Range = Extract<Control, { type: "range" }>;

const SPEEDS = [0.25, 0.5, 1, 1.5, 2];

/**
 * One button that holds everything you can change about a demo. The panel opens clear of
 * the picture: beside it on wide screens, under it on phones. It stays open while you use the
 * demo, so you can watch each change land.
 */
export function SettingsMenu(props: {
  controls: Control[];
  flag: (c: Toggle) => boolean;
  amount: (c: Range) => number;
  speed: number;
  onToggle: (c: Toggle, on: boolean) => void;
  onAmount: (c: Range, amount: number) => void;
  onSpeed: (speed: number) => void;
  onReset: () => void;
}) {
  const [open, setOpen] = createSignal(false);
  let button: HTMLButtonElement | undefined;
  let panel: HTMLDivElement | undefined;

  const close = () => {
    panel?.hidePopover();
    button?.focus({ preventScroll: true });
  };

  const onEscape = (e: KeyboardEvent) => {
    if (e.key === "Escape" && open()) (e.stopPropagation(), close());
  };

  return (
    <>
      <button
        type="button"
        class="settings-button"
        aria-expanded={open() ? "true" : "false"}
        aria-controls="demo-settings"
        ref={(el) => (button = el)}
        onKeyDown={onEscape}
        onClick={() => {
          panel?.togglePopover();
          // The phone panel sits under the demo, so bring the demo to the top of the page.
          if (panel?.matches(":popover-open") && matchMedia("(max-width: 63.4375rem)").matches)
            button?.closest(".player")?.scrollIntoView({ block: "start" });
        }}
      >
        <GearIcon />
        Settings
        <Show when={props.speed !== 1}>
          <span class="speed-badge">{props.speed}×</span>
        </Show>
      </button>
      <div
        id="demo-settings"
        class="settings"
        popover="manual"
        role="dialog"
        aria-labelledby="demo-settings-title"
        ref={(el) => (panel = el)}
        onToggle={(e) => setOpen(e.newState === "open")}
        onKeyDown={onEscape}
      >
        <header class="settings-head">
          <h2 id="demo-settings-title">Settings</h2>
          <button type="button" class="settings-reset" onClick={() => props.onReset()}>
            Reset
          </button>
          <button type="button" class="icon-button" aria-label="Close settings" onClick={close}>
            <CloseIcon />
          </button>
        </header>
        <div class="settings-list">
          <For each={props.controls}>
            {(c) =>
              c.type === "toggle" ? (
                <button
                  type="button"
                  class="setting switch"
                  role="switch"
                  aria-checked={props.flag(c) ? "true" : "false"}
                  onClick={() => props.onToggle(c, !props.flag(c))}
                >
                  <span>{c.label}</span>
                  <span class="switch-track" aria-hidden="true" />
                </button>
              ) : (
                <Slider
                  control={c}
                  amount={props.amount(c)}
                  onAmount={(amount) => props.onAmount(c, amount)}
                />
              )
            }
          </For>
          <div class="setting" role="group" aria-labelledby="speed-title">
            <span id="speed-title">Playback speed</span>
            <div class="speeds">
              <For each={SPEEDS}>
                {(s) => (
                  <button
                    type="button"
                    aria-pressed={props.speed === s ? "true" : "false"}
                    onClick={() => props.onSpeed(s)}
                  >
                    {s}×
                  </button>
                )}
              </For>
            </div>
          </div>
        </div>
      </div>
    </>
  );
}

function Slider(props: { control: Range; amount: number; onAmount: (amount: number) => void }) {
  let input: HTMLInputElement | undefined;
  const filled = () => {
    const { min, max } = props.control;
    return Math.min(1, Math.max(0, (props.amount - min) / (max - min)));
  };
  const nudge = (by: 1 | -1) => {
    if (!input) return;
    if (by > 0) input.stepUp();
    else input.stepDown();
    props.onAmount(Number(input.value));
  };
  return (
    <div class="setting">
      <div class="setting-name">
        <span aria-hidden="true">{props.control.label}</span>
        <output aria-hidden="true">{props.amount}</output>
      </div>
      <div class="slider">
        <button type="button" aria-label={`Lower ${props.control.label}`} onClick={() => nudge(-1)}>
          −
        </button>
        <input
          ref={(el) => (input = el)}
          type="range"
          aria-label={props.control.label}
          min={props.control.min}
          max={props.control.max}
          step={props.control.step}
          value={props.amount}
          style={{ "--fill": String(filled()) }}
          onInput={(e) => props.onAmount(Number(e.currentTarget.value))}
          // Hand the arrow keys back to playable demos after a drag.
          onPointerUp={(e) => e.currentTarget.blur()}
        />
        <button type="button" aria-label={`Raise ${props.control.label}`} onClick={() => nudge(1)}>
          +
        </button>
      </div>
    </div>
  );
}
