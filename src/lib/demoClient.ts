export type DemoRuntime = typeof import("../demos");

let runtime: DemoRuntime | undefined;
let loading: Promise<DemoRuntime> | undefined;

export function getDemoRuntime(): DemoRuntime | undefined {
  return runtime;
}

export function loadDemoRuntime(): Promise<DemoRuntime> {
  if (import.meta.env.SSR) return Promise.reject(new Error("Demos run in the browser."));
  if (runtime) return Promise.resolve(runtime);
  return (loading ??= import("../demos").then(async (demos) => {
    await demos.loadEngine();
    runtime = demos;
    return demos;
  }));
}
