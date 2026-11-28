import type { D1Database } from "@cloudflare/workers-types";
import { byId } from "../src/data/terms";

export interface Env {
  DB: D1Database;
  GITHUB_CLIENT_ID?: string;
  GITHUB_CLIENT_SECRET?: string;
}

export const json = (value: unknown, status = 200) =>
  Response.json(value, { status, headers: { "Cache-Control": "private, no-store" } });

const sessionName = "__Host-session";
const flowName = "__Host-github-flow";
const sessionAge = 30 * 86400;
const base64url = (bytes: Uint8Array) =>
  btoa(String.fromCharCode(...bytes))
    .replaceAll("+", "-")
    .replaceAll("/", "_")
    .replaceAll("=", "");
const random = () => base64url(crypto.getRandomValues(new Uint8Array(32)));
const digest = async (value: string) =>
  base64url(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value))));

function cookie(request: Request, name: string) {
  return request.headers
    .get("Cookie")
    ?.split(/;\s*/)
    .find((part) => part.startsWith(name + "="))
    ?.slice(name.length + 1);
}

function setCookie(name: string, value: string, seconds: number) {
  return `${name}=${value}; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=${seconds}`;
}

export function configured(env: Env) {
  return Boolean(env.GITHUB_CLIENT_ID && env.GITHUB_CLIENT_SECRET);
}

export async function session(request: Request, env: Env) {
  const token = cookie(request, sessionName);
  if (!token) return null;
  return env.DB.prepare(
    "SELECT github_id, login FROM sessions WHERE token_hash = ? AND expires > unixepoch()",
  )
    .bind(await digest(token))
    .first<{ github_id: number; login: string }>();
}

export async function logout(request: Request, env: Env) {
  const token = cookie(request, sessionName);
  if (token)
    await env.DB.prepare("DELETE FROM sessions WHERE token_hash = ?")
      .bind(await digest(token))
      .run();
  const response = json({ ok: true });
  response.headers.append("Set-Cookie", setCookie(sessionName, "", 0));
  return response;
}

function redirect(location: string, cookies: string[]) {
  const headers = new Headers({
    Location: location,
    "Cache-Control": "private, no-store",
    "Referrer-Policy": "no-referrer",
  });
  for (const value of cookies) headers.append("Set-Cookie", value);
  return new Response(null, { status: 303, headers });
}

export async function github(request: Request, env: Env) {
  const url = new URL(request.url);
  const callback = url.origin + "/api/auth/callback";
  if (!configured(env)) return json({ error: "GitHub sign-in is awaiting configuration." }, 503);
  if (url.pathname === "/api/auth/login") {
    const video = url.searchParams.get("video") ?? "";
    if (!Object.hasOwn(byId, video)) return json({ error: "Unknown video." }, 404);
    const state = random(),
      verifier = random();
    const authorize = new URL("https://github.com/login/oauth/authorize");
    authorize.search = new URLSearchParams({
      client_id: env.GITHUB_CLIENT_ID!,
      redirect_uri: callback,
      state,
      code_challenge: await digest(verifier),
      code_challenge_method: "S256",
    }).toString();
    return redirect(authorize.href, [setCookie(flowName, [state, verifier, video].join("."), 600)]);
  }

  const [state, verifier, video] = (cookie(request, flowName) ?? "").split(".");
  if (!state || state !== url.searchParams.get("state") || !verifier || !Object.hasOwn(byId, video))
    return json({ error: "Sign-in expired. Return to the video to try again." }, 400);
  const clearFlow = setCookie(flowName, "", 0);
  const back = "/watch/" + video + "/#comments";
  if (url.searchParams.get("error") === "access_denied") return redirect(back, [clearFlow]);
  const code = url.searchParams.get("code");
  if (!code) return json({ error: "Missing GitHub authorization code." }, 400);
  const tokenResponse = await fetch("https://github.com/login/oauth/access_token", {
    method: "POST",
    headers: { Accept: "application/json" },
    body: new URLSearchParams({
      client_id: env.GITHUB_CLIENT_ID!,
      client_secret: env.GITHUB_CLIENT_SECRET!,
      redirect_uri: callback,
      code,
      code_verifier: verifier,
    }),
  });
  const token = (await tokenResponse.json()) as { access_token?: string };
  if (!tokenResponse.ok || !token.access_token)
    return json({ error: "GitHub could not complete sign-in. Return to the video and retry." }, 401);
  const profile = await fetch("https://api.github.com/user", {
    headers: {
      Authorization: "Bearer " + token.access_token,
      "User-Agent": "soyouwannagame",
      Accept: "application/vnd.github+json",
    },
  });
  if (!profile.ok) return json({ error: "GitHub profile unavailable. Try again." }, 502);
  const user = (await profile.json()) as { id: number; login: string };
  if (!Number.isSafeInteger(user.id) || typeof user.login !== "string" || !user.login)
    return json({ error: "Invalid GitHub profile." }, 502);
  const value = random();
  await env.DB.batch([
    env.DB.prepare("DELETE FROM sessions WHERE expires <= unixepoch()"),
    env.DB.prepare("INSERT INTO sessions VALUES (?, ?, ?, unixepoch() + ?)").bind(
      await digest(value),
      user.id,
      user.login,
      sessionAge,
    ),
  ]);
  return redirect(back, [clearFlow, setCookie(sessionName, value, sessionAge)]);
}
