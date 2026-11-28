import { Left, Right } from "@mewhhaha/typeclasses/either";
import { handleRequest } from "virtual:solid-ssr-handler";
import { PLAYLISTS } from "../src/data/playlists";
import { byId, TERMS } from "../src/data/terms";
import { ORIGIN } from "../src/lib/site";
import { github, json, logout, session, type Env } from "./auth";
import { queryComments } from "./comments";

const base64url = (bytes: Uint8Array) =>
  btoa(String.fromCharCode(...bytes))
    .replaceAll("+", "-")
    .replaceAll("/", "_")
    .replaceAll("=", "");

const createNonce = () => base64url(crypto.getRandomValues(new Uint8Array(16)));

function contentSecurityPolicy(https: boolean, nonce?: string) {
  if (import.meta.env.DEV && nonce) {
    return `default-src 'self'; script-src 'self' 'nonce-${nonce}' 'wasm-unsafe-eval'; frame-src 'none'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; connect-src 'self' ws: wss:; base-uri 'none'; form-action 'self'`;
  }
  const upgrade = https ? "; upgrade-insecure-requests" : "";
  return `default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; frame-src 'none'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'; object-src 'none'${upgrade}`;
}

function sitemapResponse() {
  const routes = [
    "/",
    "/playlists/",
    ...PLAYLISTS.map((p) => `/playlist/${p.id}/`),
    ...TERMS.map((t) => `/watch/${t.id}/`),
  ];
  const xml =
    `<?xml version="1.0" encoding="UTF-8"?>\n` +
    `<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n` +
    routes.map((r) => `  <url><loc>${ORIGIN}${r}</loc></url>`).join("\n") +
    `\n</urlset>\n`;
  return new Response(xml, {
    headers: {
      "Content-Type": "application/xml; charset=utf-8",
      "Cache-Control": "public, max-age=3600",
    },
  });
}

async function readComment(request: Request) {
  if (request.headers.get("Content-Type")?.split(";")[0] !== "text/plain")
    return Left("Send the comment as plain text.");
  const reader = request.body?.getReader();
  if (!reader) return Left("Write a comment first.");
  const decoder = new TextDecoder();
  let text = "",
    bytes = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    bytes += value.length;
    if (bytes > 8000) {
      await reader.cancel();
      return Left("Comments can have up to 2,000 characters.");
    }
    text += decoder.decode(value, { stream: true });
  }
  text = (text + decoder.decode()).trim();
  return text && text.length <= 2000 ? Right(text) : Left("Write between 1 and 2,000 characters.");
}

async function handleApi(request: Request, env: Env, url: URL) {
  const post = request.method === "POST";
  if (post && request.headers.get("Origin") !== url.origin)
    return json({ error: "Invalid request origin." }, 403);
  if (post && url.pathname === "/api/auth/logout") return logout(request, env);
  if (request.method === "GET" && ["/api/auth/login", "/api/auth/callback"].includes(url.pathname))
    return github(request, env);
  const video = /^\/api\/comments\/([\w-]+)$/.exec(url.pathname)?.[1];
  if (!video || !Object.hasOwn(byId, video)) return json({ error: "Unknown video or endpoint." }, 404);
  if (request.method === "GET") {
    const before = Number(url.searchParams.get("before") ?? Number.MAX_SAFE_INTEGER);
    if (!Number.isSafeInteger(before) || before < 1) return json({ error: "Invalid comment cursor." }, 400);
    return json(await queryComments(video, request, env, before));
  }
  if (!post) return json({ error: "Unsupported method." }, 405);
  const user = await session(request, env);
  if (!user) return json({ error: "Sign in with GitHub to comment." }, 401);
  const [tag, body] = (await readComment(request)).value();
  if (tag === "Left") return json({ error: body }, 400);
  const comment = await env.DB.prepare(
    `INSERT INTO comments (video, github_id, login, body, created)
    SELECT ?, ?, ?, ?, unixepoch() WHERE NOT EXISTS
    (SELECT 1 FROM comments WHERE github_id = ? AND created > unixepoch() - 10)
    RETURNING id, login, body, created`,
  )
    .bind(video, user.github_id, user.login, body, user.github_id)
    .first();
  return comment ? json(comment, 201) : json({ error: "Wait a few seconds before posting again." }, 429);
}

async function handlePage(request: Request, env: Env) {
  if (request.method !== "GET" && request.method !== "HEAD")
    return new Response("Method Not Allowed", { status: 405, headers: { Allow: "GET, HEAD" } });
  const nonce = import.meta.env.DEV ? createNonce() : undefined;
  const response = await handleRequest(request, {
    ...(nonce ? { nonce: { script: nonce, style: false } } : {}),
    renderMode: "async",
    event: { env },
  });
  const headers = new Headers(response.headers);
  headers.set("Content-Security-Policy", contentSecurityPolicy(request.url.startsWith("https://"), nonce));
  if (!headers.has("Cache-Control")) headers.set("Cache-Control", "private, no-store");
  return new Response(request.method === "HEAD" ? null : response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}

export default {
  async fetch(request: Request, env: Env) {
    const url = new URL(request.url);
    if (url.pathname.startsWith("/api/")) {
      try {
        return await handleApi(request, env, url);
      } catch {
        return json({ error: "The comments service is temporarily unavailable." }, 503);
      }
    }
    if (url.pathname === "/sitemap.xml" && (request.method === "GET" || request.method === "HEAD")) {
      return sitemapResponse();
    }
    return handlePage(request, env);
  },
};
