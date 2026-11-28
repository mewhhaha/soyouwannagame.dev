import { Left, Right } from "@mewhhaha/typeclasses/either";
import { byId } from "../src/data/terms";
import { configured, github, json, logout, session, type Env } from "./auth";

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

async function handle(request: Request, env: Env) {
  const url = new URL(request.url);
  const post = request.method === "POST";
  if (post && request.headers.get("Origin") !== url.origin)
    return json({ error: "Invalid request origin." }, 403);
  if (post && url.pathname === "/api/auth/logout") return logout(request, env);
  if (request.method === "GET" && ["/api/auth/login", "/api/auth/callback"].includes(url.pathname))
    return github(request, env);
  const video = /^\/api\/comments\/([\w-]+)$/.exec(url.pathname)?.[1];
  if (!video || !Object.hasOwn(byId, video)) return json({ error: "Unknown video or endpoint." }, 404);
  const user = await session(request, env);
  if (request.method === "GET") {
    const before = Number(url.searchParams.get("before") ?? Number.MAX_SAFE_INTEGER);
    if (!Number.isSafeInteger(before) || before < 1) return json({ error: "Invalid comment cursor." }, 400);
    const { results } = await env.DB.prepare(
      "SELECT id, login, body, created FROM comments WHERE video = ? AND id < ? ORDER BY id DESC LIMIT 31",
    )
      .bind(video, before)
      .all<{ id: number; login: string; body: string; created: number }>();
    return json({
      comments: results.slice(0, 30),
      more: results.length > 30,
      login: user?.login ?? null,
      signInAvailable: configured(env),
    });
  }
  if (!post) return json({ error: "Unsupported method." }, 405);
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

export default {
  async fetch(request: Request, env: Env) {
    try {
      return await handle(request, env);
    } catch {
      return json({ error: "The comments service is temporarily unavailable." }, 503);
    }
  },
};
