import type { CommentsLoadResult, Comment, Thread } from "../src/lib/comments";
import { configured, session, type Env } from "./auth";

export async function queryComments(
  video: string,
  request: Request,
  env: Env,
  before = Number.MAX_SAFE_INTEGER,
): Promise<Thread> {
  const user = await session(request, env);
  const { results } = await env.DB.prepare(
    "SELECT id, login, body, created FROM comments WHERE video = ? AND id < ? ORDER BY id DESC LIMIT 31",
  )
    .bind(video, before)
    .all<Comment>();
  return {
    comments: results.slice(0, 30),
    more: results.length > 30,
    login: user?.login ?? null,
    signInAvailable: configured(env),
  };
}

export async function loadCommentsOnServer(
  video: string,
  request: Request,
  env: Env,
): Promise<CommentsLoadResult> {
  try {
    return { thread: await queryComments(video, request, env), error: "" };
  } catch {
    return { thread: null, error: "The comments service is temporarily unavailable." };
  }
}
