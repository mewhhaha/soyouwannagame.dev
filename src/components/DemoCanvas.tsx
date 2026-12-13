import { isServer } from "@solidjs/web";
import { createEffect, createSignal, onSettled, Show, untrack } from "solid-js";
import type { DemoHandle, Value } from "../engine/runner";
import { getDemoRuntime, loadDemoRuntime, type DemoRuntime } from "../lib/demoClient";
import { reducedMotion } from "../lib/site";

type Props = {
  demo: string;
  start: number;
  authoredLoop: boolean;
  /** draw frames while true */
  active: boolean;
  values?: Record<string, Value>;
  label?: string;
  /** let the keyboard play the demo */
  keyboard?: boolean;
  capturePointer?: boolean;
  onHandle?: (h: DemoHandle) => void;
  onFrame?: (t: number) => void;
};

const isHydrated = () => !isServer && Boolean((globalThis as { _$HY?: { done?: boolean } })._$HY?.done);

/** A live pixel demo. Frames are only drawn while `active` and motion is allowed. */
export function DemoCanvas(props: Props) {
  let handle: DemoHandle | undefined;
  let dead = false;
  let activeState = untrack(() => props.active);
  const [runtime, setRuntime] = createSignal<DemoRuntime | undefined>(
    isHydrated() ? getDemoRuntime() : undefined,
  );

  const attach = (el: HTMLCanvasElement, rt: DemoRuntime) =>
    untrack(() => {
      if (dead) return;
      handle = rt.mount(el, rt.gooseDemo(props.demo), {
        values: props.values,
        start: props.start,
        authoredLoop: props.authoredLoop,
        playing: !reducedMotion(),
        keyboard: props.keyboard,
        capturePointer: props.capturePointer,
        onFrame: (t) => props.onFrame?.(t),
      });
      handle.setVisible(activeState);
      props.onHandle?.(handle);
    });

  onSettled(() => {
    if (!untrack(runtime)) {
      const ready = getDemoRuntime();
      if (ready) setRuntime(ready);
      else
        void loadDemoRuntime()
          .then((rt) => {
            if (!dead) setRuntime(rt);
          })
          .catch(() => {});
    }
    return () => {
      dead = true;
      handle?.destroy();
    };
  });

  createEffect(
    () => props.active,
    (active) => {
      activeState = active;
      handle?.setVisible(active);
    },
  );

  return (
    <Show when={runtime()}>
      {(rt) => (
        <canvas
          class="demo"
          style={props.capturePointer ? { "touch-action": "none", cursor: "crosshair" } : undefined}
          role={props.label ? "img" : undefined}
          aria-label={props.label}
          aria-hidden={props.label ? undefined : "true"}
          ref={(el) => attach(el, rt())}
        />
      )}
    </Show>
  );
}
