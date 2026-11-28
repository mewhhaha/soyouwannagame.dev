import type { StartRequestEvent } from "@solidjs/vite-plugin";
import { createMemoryHistory } from "@tanstack/solid-router";
import type { Env } from "../worker/auth";
import { loadCommentsOnServer } from "../worker/comments";
import { parsePrefsCookie } from "./lib/prefs";
import { createAppRouter } from "./router";

export default async function setup(event: StartRequestEvent & { env?: Env }) {
  const url = new URL(event.request.url);
  const env = event.env!;
  const initialPrefs = parsePrefsCookie(event.request.headers.get("Cookie"));
  const router = createAppRouter({
    history: createMemoryHistory({ initialEntries: [url.pathname + url.search + url.hash] }),
    context: {
      loadComments: (video) => loadCommentsOnServer(video, event.request, env),
    },
  });
  await router.load();
  const result = (
    router as {
      _serverResult?: { type: string; status?: number; redirect?: Response };
    }
  )._serverResult;
  if (result?.type === "redirect" && result.redirect) {
    event.response.status = result.redirect.status || 307;
    const location = result.redirect.headers.get("Location");
    if (location) event.response.headers.set("Location", location);
  } else if (result?.type === "render" && result.status && result.status !== 200) {
    event.response.status = result.status;
  }
  event.locals.router = router;
  event.locals.initialPrefs = initialPrefs;
}
