import type { StartRequestEvent, StartServerRenderContext } from "@solidjs/vite-plugin";
import { getRequestEvent, renderToStream } from "@solidjs/web";
import { createMemoryHistory } from "@tanstack/solid-router";
import manifest from "virtual:solid-manifest";
import type { Env } from "../worker/auth";
import { loadCommentsOnServer } from "../worker/comments";
import App from "./App";
import Document from "./Document";
import { parsePrefsCookie } from "./lib/prefs";
import { createAppRouter, type AppRouter } from "./router";

function serializeMatches(router: AppRouter): Record<string, unknown> {
  const data: Record<string, unknown> = {};
  for (const match of router.stores.matches.get()) {
    if (match.status === "pending") continue;
    const entry: Record<string, unknown> = {
      status: match.status,
      updatedAt: match.updatedAt,
    };
    if (match.loaderData !== undefined) entry.loaderData = match.loaderData;
    if (match.error !== undefined) entry.error = match.error;
    if ((match as { _notFound?: boolean })._notFound) entry.notFound = true;
    const beforeLoadContext = (match as { __beforeLoadContext?: unknown }).__beforeLoadContext;
    if (beforeLoadContext !== undefined) entry.beforeLoadContext = beforeLoadContext;
    if (match.ssr !== undefined) entry.ssr = match.ssr;
    data["tsr:" + match.id] = entry;
  }
  return data;
}

export async function render(request: Request, context: StartServerRenderContext) {
  const event = getRequestEvent() as (StartRequestEvent & { env?: Env }) | undefined;
  const env = event?.env!;
  const url = new URL(request.url);
  const initialPrefs = parsePrefsCookie(request.headers.get("Cookie"));
  const router = createAppRouter({
    history: createMemoryHistory({ initialEntries: [url.pathname + url.search + url.hash] }),
    context: {
      loadComments: (video) => loadCommentsOnServer(video, request, env),
    },
  });
  await router.load();
  const result = (
    router as {
      _serverResult?: { type: string; status?: number; redirect?: Response };
    }
  )._serverResult;
  if (event) {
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

  const html = await renderToStream(
    () => (
      <Document>
        <App />
      </Document>
    ),
    {
      manifest,
      noScripts: true,
      signal: request.signal,
    },
  );

  const safeJson = JSON.stringify(serializeMatches(router)).replaceAll("<", "\\u003C");
  const dataTag = `<script id="__soyw_ssr" type="application/json">${safeJson}</script>`;
  const entryTag = context.clientEntry
    ? `<script type="module" src="${context.clientEntry}" async></script>`
    : "";
  return html.replace("</head>", `${dataTag}${entryTag}</head>`);
}
