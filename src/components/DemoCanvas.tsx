import { createEffect, onSettled } from "solid-js";
import { DEMOS } from "../demos";
import { mount, type DemoHandle, type Value } from "../engine/runner";
import { reducedMotion } from "../lib/site";

type Props = {
  demo: string;
  /** shared element name so a card's picture can morph into the stage */
  transitionName?: string;
  /** draw frames while true */
  active: boolean;
  values?: Record<string, Value>;
  label?: string;
  onHandle?: (h: DemoHandle) => void;
  onFrame?: (t: number) => void;
};

/** A live pixel demo. Frames are only drawn while `active` and motion is allowed. */
export function DemoCanvas(props: Props) {
  let handle: DemoHandle | undefined;
  onSettled(() => () => handle?.destroy());
  createEffect(
    () => props.active,
    (active) => handle?.setVisible(active),
  );
  return (
    <canvas
      class="demo"
      style={{ "view-transition-name": props.transitionName ?? "none" }}
      role={props.label ? "img" : undefined}
      aria-label={props.label}
      aria-hidden={props.label ? undefined : "true"}
      ref={(el) => {
        handle = mount(el, DEMOS[props.demo], {
          values: props.values,
          start: 1.3,
          playing: !reducedMotion(),
          onFrame: (t) => props.onFrame?.(t),
        });
        props.onHandle?.(handle);
      }}
    />
  );
}
