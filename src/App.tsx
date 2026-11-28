import { getRequestEvent, isServer } from "@solidjs/web";
import { RouterProvider } from "@tanstack/solid-router";
import { fetchComments } from "./lib/comments";
import { parsePrefsCookie, PrefsProvider, type InitialPrefs } from "./lib/prefs";
import { createAppRouter, type AppRouter } from "./router";

declare module "@solidjs/web" {
  interface RequestEventLocals {
    router?: AppRouter;
    initialPrefs?: InitialPrefs;
  }
}

function initClientHydration() {
  const g = globalThis as { _$HY?: unknown };
  if (g._$HY) return;
  const el = document.getElementById("__soyw_ssr");
  let r: Record<string, unknown> = {};
  if (el?.textContent) {
    try {
      r = JSON.parse(el.textContent) as Record<string, unknown>;
    } catch {
      r = {};
    }
  }
  g._$HY = {
    events: [],
    completed: new WeakSet(),
    r,
    s: {},
    fe() {},
  };
}

// Initialized at module scope on the client so Solid's hydration registry is populated
// from the JSON data tag and TanStack Router's `primeRouterFromRegistry` commits SSR
// match state BEFORE `hydrate()` starts — with zero inline executable scripts.
if (!isServer) initClientHydration();
const clientRouter = isServer ? undefined : createAppRouter({ context: { loadComments: fetchComments } });
const clientPrefs = isServer ? undefined : parsePrefsCookie(document.cookie);

export default function App() {
  const locals = isServer ? getRequestEvent()?.locals : undefined;
  const router = locals?.router ?? clientRouter!;
  const initialPrefs = locals?.initialPrefs ?? clientPrefs!;
  return (
    <PrefsProvider initial={initialPrefs}>
      <RouterProvider router={router} />
    </PrefsProvider>
  );
}
