import type { Demo } from "../engine/runner";

export interface DemoRuntime {
  DEMOS: Record<string, Demo>;
  mount: typeof import("../engine/runner").mount;
}

let runtime: DemoRuntime | undefined;
let loading: Promise<DemoRuntime> | undefined;

export function getDemoRuntime(): DemoRuntime | undefined {
  return runtime;
}

export function loadDemoRuntime(): Promise<DemoRuntime> {
  if (import.meta.env.SSR) return Promise.reject(new Error("Demos run in the browser."));
  if (runtime) return Promise.resolve(runtime);
  return (loading ??= Promise.all([import("../demos"), import("../engine/runner")]).then(
    async ([demos, runner]) => {
      await demos.loadEngine();
      return (runtime = { DEMOS: demos.DEMOS, mount: runner.mount });
    },
  ));
}
