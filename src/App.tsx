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

// Created at module scope on the client so TanStack Router's hydration-claiming boot
// (`primeRouterFromRegistry`) commits SSR match data BEFORE `hydrate()` starts.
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
