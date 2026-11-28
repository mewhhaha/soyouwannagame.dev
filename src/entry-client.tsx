import { hydrate } from "@solidjs/web";
import App from "./App";
import Document from "./Document";
import { loadDemoRuntime } from "./lib/demoClient";

// Warm the Wasm demo engine and sprite sheets right away without blocking hydration.
// DemoCanvas mounts its <canvas> over the SSR cover poster as soon as the runtime is ready.
void loadDemoRuntime().catch(() => {});

hydrate(
  () => (
    <Document>
      <App />
    </Document>
  ),
  document,
);
