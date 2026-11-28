import { isServer } from "@solidjs/web";
import { createEffect, onSettled, untrack } from "solid-js";
import type { DemoHandle, Value } from "../engine/runner";
import { getDemoRuntime, loadDemoRuntime, type DemoRuntime } from "../lib/demoClient";
import { reducedMotion } from "../lib/site";

type Props = {
  demo: string;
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
  let dead = false;
  let activeState = untrack(() => props.active);

  const attach = (el: HTMLCanvasElement, rt: DemoRuntime) => {
    if (dead) return;
    handle = rt.mount(el, rt.DEMOS[props.demo], {
      values: props.values,
      start: 1.3,
      playing: !reducedMotion(),
      onFrame: (t) => props.onFrame?.(t),
    });
    handle.setVisible(activeState);
    props.onHandle?.(handle);
  };

  onSettled(() => () => {
    dead = true;
    handle?.destroy();
  });

  createEffect(
    () => props.active,
    (active) => {
      activeState = active;
      handle?.setVisible(active);
    },
  );

  return (
    <canvas
      class="demo"
      role={props.label ? "img" : undefined}
      aria-label={props.label}
      aria-hidden={props.label ? undefined : "true"}
      ref={(el) => {
        if (isServer) return;
        const rt = getDemoRuntime();
        if (rt) attach(el, rt);
        else void loadDemoRuntime().then((loaded) => attach(el, loaded));
      }}
    />
  );
}
