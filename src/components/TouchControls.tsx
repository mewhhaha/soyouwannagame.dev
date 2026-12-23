import { For, onSettled, Show } from "solid-js";
import type { TouchPad } from "../data/touchPads";
import type { PadKey } from "../engine/runner";
import { CloseIcon } from "./Icons";

type Press = (key: PadKey, down: boolean) => void;
const ARROWS = [
  ["left", "Left"],
  ["down", "Down"],
  ["up", "Up"],
  ["right", "Right"],
] as const;

/** Thumb controls for a playable lesson: movement on the left, named actions on the right. */
export function TouchControls(props: { pad: TouchPad; press: Press; onClose: () => void }) {
  let panel: HTMLDivElement | undefined;
  onSettled(() => {
    panel?.showPopover();
  });
  return (
    <div
      class="touch"
      popover="manual"
      role="group"
      aria-label="Game controls"
      ref={(el) => (panel = el)}
      onContextMenu={(e) => e.preventDefault()}
    >
      <Show when={props.pad.tip}>{(tip) => <p class="touch-tip">{tip()}</p>}</Show>
      <div class={["touch-row", { solo: !props.pad.move }]}>
        <Show when={props.pad.move === "lanes"}>
          <For each={ARROWS}>
            {([key, name]) => (
              <Button key={key} label={name} press={props.press}>
                <Arrow to={key} />
              </Button>
            )}
          </For>
        </Show>
        <Show when={props.pad.move !== "lanes" && props.pad.move}>
          {(move) => <Stick move={move() as "x" | "y" | "xy"} press={props.press} />}
        </Show>
        <Show when={props.pad.buttons.length}>
          <div class="touch-buttons">
            <For each={props.pad.buttons}>
              {([key, label]) => (
                <Button key={key} label={label} press={props.press}>
                  {label}
                </Button>
              )}
            </For>
          </div>
        </Show>
      </div>
      <button type="button" class="touch-close" aria-label="Stop playing" onClick={() => props.onClose()}>
        <CloseIcon />
      </button>
    </div>
  );
}

const Arrow = (props: { to: string }) => (
  <svg class={`arrow ${props.to}`} viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
    <path d="M12 5 21 18H3z" />
  </svg>
);

function Button(props: { key: PadKey; label: string; press: Press; children: any }) {
  const release = (e: PointerEvent & { currentTarget: HTMLButtonElement }) => {
    delete e.currentTarget.dataset.held;
    props.press(props.key, false);
  };
  return (
    <button
      type="button"
      class="touch-button"
      aria-label={props.label}
      onPointerDown={(e) => {
        e.currentTarget.setPointerCapture(e.pointerId);
        e.currentTarget.dataset.held = "";
        props.press(props.key, true);
      }}
      onLostPointerCapture={release}
      onClick={(e) => {
        // A screen reader's activation arrives without a pointer.
        if (e.detail === 0) (props.press(props.key, true), props.press(props.key, false));
      }}
    >
      {props.children}
    </button>
  );
}

/** One surface for all directions, so a thumb can roll from one to the next without lifting. */
function Stick(props: { move: "x" | "y" | "xy"; press: Press }) {
  const held = new Set<PadKey>();
  let finger: number | undefined;

  const hold = (el: HTMLElement, keys: PadKey[]) => {
    for (const key of [...held]) if (!keys.includes(key)) (held.delete(key), props.press(key, false));
    for (const key of keys) if (!held.has(key)) (held.add(key), props.press(key, true));
    el.dataset.held = keys.join(" ");
  };
  const steer = (e: PointerEvent & { currentTarget: HTMLElement }) => {
    const box = e.currentTarget.getBoundingClientRect();
    const x = e.clientX - box.left - box.width / 2;
    const y = e.clientY - box.top - box.height / 2;
    const keys: PadKey[] = [];
    // With both axes, each direction covers 135° so its neighbours overlap into diagonals.
    const far = Math.hypot(x, y) * Math.sin(Math.PI / 8);
    const rest = props.move === "xy" ? 10 : 0;
    if (props.move !== "y" && Math.abs(x) > Math.max(rest, props.move === "xy" ? far : 0))
      keys.push(x < 0 ? "left" : "right");
    if (props.move !== "x" && Math.abs(y) > Math.max(rest, props.move === "xy" ? far : 0))
      keys.push(y < 0 ? "up" : "down");
    hold(e.currentTarget, keys);
  };
  return (
    <div
      class={`touch-stick move-${props.move}`}
      role="img"
      aria-label="Direction pad"
      data-held=""
      onPointerDown={(e) => {
        if (finger !== undefined) return;
        finger = e.pointerId;
        e.currentTarget.setPointerCapture(finger);
        steer(e);
      }}
      onPointerMove={(e) => {
        if (e.pointerId === finger) steer(e);
      }}
      onLostPointerCapture={(e) => {
        if (e.pointerId !== finger) return;
        finger = undefined;
        hold(e.currentTarget, []);
      }}
    >
      <For
        each={ARROWS.filter(([key]) => props.move.includes(key === "left" || key === "right" ? "x" : "y"))}
      >
        {([key]) => <Arrow to={key} />}
      </For>
    </div>
  );
}
