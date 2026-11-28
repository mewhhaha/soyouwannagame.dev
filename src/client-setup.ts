import { loadDemoRuntime } from "./lib/demoClient";

// On watch pages, wait for the Wasm engine and sprite sheets before hydrating so
// frame 0 paints synchronously over the SSR cover poster and controls work immediately.
// Elsewhere, warm the engine in the background without delaying hydration.
if (location.pathname.includes("/watch/")) {
  await loadDemoRuntime().catch(() => {});
} else {
  void loadDemoRuntime().catch(() => {});
}
