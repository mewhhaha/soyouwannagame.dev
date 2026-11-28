import { createSignal, For, onSettled, Show } from "solid-js";

import { GitHubIcon } from "./Icons";

interface Comment {
  id: number;
  login: string;
  body: string;
  created: number;
}

interface Thread {
  login: string | null;
  signInAvailable: boolean;
  comments: Comment[];
  more: boolean;
}

async function api<T>(url: string, init?: RequestInit): Promise<T> {
  const response = await fetch(url, init);
  const data = await response.json();
  if (!response.ok) throw new Error(data.error || "Couldn’t reach the comments service.");
  return data;
}

export function Comments(props: { video: string }) {
  const url = "/api/comments/" + encodeURIComponent(props.video);
  const [thread, setThread] = createSignal<Thread | null>(null);
  const draftKey = "comment-draft:" + props.video;
  const [draft, setDraft] = createSignal("");
  function remember(text: string) {
    setDraft(text);
    try {
      if (text) sessionStorage.setItem(draftKey, text);
      else sessionStorage.removeItem(draftKey);
    } catch {
      /* Writing still works when browser storage is unavailable. */
    }
  }
  const [busy, setBusy] = createSignal(false);
  const [error, setError] = createSignal("");

  async function run(action: () => Promise<void>) {
    if (busy()) return;
    setBusy(true);
    setError("");
    try {
      await action();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Couldn’t load comments. Try again.");
    } finally {
      setBusy(false);
    }
  }
  async function load() {
    setThread(await api<Thread>(url));
  }
  onSettled(() => {
    try {
      setDraft(sessionStorage.getItem(draftKey) ?? "");
    } catch {
      /* Storage is optional. */
    }
    void run(load);
  });
  async function post() {
    if (!thread()?.login) {
      location.assign("/api/auth/login?video=" + encodeURIComponent(props.video));
      return;
    }
    const comment = await api<Comment>(url, {
      method: "POST",
      headers: { "Content-Type": "text/plain" },
      body: draft(),
    });
    setThread((t) => t && { ...t, comments: [comment, ...t.comments] });
    remember("");
  }
  async function older() {
    const before = thread()!.comments.at(-1)!.id;
    const page = await api<Thread>(url + "?before=" + before);
    setThread((t) => t && { ...page, comments: [...t.comments, ...page.comments] });
  }
  async function logout() {
    await api("/api/auth/logout", { method: "POST" });
    remember("");
    await load();
  }
  return (
    <section class="comments" id="comments" aria-labelledby="comments-title">
      <h2 id="comments-title">Comments</h2>
      <Show
        when={thread()}
        fallback={
          <Show when={!error()}>
            <p>Loading comments…</p>
          </Show>
        }
      >
        {(data) => (
          <>
            <form
              class="comment-form"
              onSubmit={(e) => {
                e.preventDefault();
                void run(post);
              }}
            >
              <label for="comment-body" class="visually-hidden">
                Add a comment
              </label>
              <textarea
                id="comment-body"
                placeholder="Add a comment…"
                rows={2}
                maxlength={2000}
                required
                value={draft()}
                disabled={busy()}
                onInput={(e) => remember(e.currentTarget.value)}
              />
              <div class="comment-actions">
                <Show when={data().login}>
                  {(login) => (
                    <span class="comments-note">
                      @{login()} ·{" "}
                      <button
                        class="text-button"
                        type="button"
                        disabled={busy()}
                        onClick={() => void run(logout)}
                      >
                        Sign out
                      </button>
                    </span>
                  )}
                </Show>
                <button
                  class="pill-button dark"
                  type="submit"
                  disabled={busy() || !draft().trim() || (!data().login && !data().signInAvailable)}
                >
                  <Show when={!data().login} fallback="Post comment">
                    <GitHubIcon /> Sign in and post
                  </Show>
                </button>
              </div>
              <Show when={!data().login && !data().signInAvailable}>
                <p class="comments-note">GitHub sign-in is currently unavailable.</p>
              </Show>
            </form>
            <For each={data().comments} fallback={<p class="comments-note">No comments yet.</p>}>
              {(comment) => (
                <article>
                  <strong>@{comment.login}</strong>{" "}
                  <time datetime={new Date(comment.created * 1000).toISOString()}>
                    {new Date(comment.created * 1000).toLocaleDateString()}
                  </time>
                  <p>{comment.body}</p>
                </article>
              )}
            </For>
            <Show when={data().more}>
              <button class="text-button" disabled={busy()} onClick={() => void run(older)}>
                Older comments
              </button>
            </Show>
          </>
        )}
      </Show>
      <Show when={error()}>
        <p role="alert">{error()}</p>
        <Show when={!thread()}>
          <button class="text-button" onClick={() => void run(load)}>
            Retry
          </button>
        </Show>
      </Show>
    </section>
  );
}
