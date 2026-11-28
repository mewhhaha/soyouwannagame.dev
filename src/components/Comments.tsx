import { createSignal, For, onSettled, Show } from "solid-js";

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
  const [draft, setDraft] = createSignal("");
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
    void run(load);
  });
  async function post() {
    const comment = await api<Comment>(url, {
      method: "POST",
      headers: { "Content-Type": "text/plain" },
      body: draft(),
    });
    setThread((t) => t && { ...t, comments: [comment, ...t.comments] });
    setDraft("");
  }
  async function older() {
    const before = thread()!.comments.at(-1)!.id;
    const page = await api<Thread>(url + "?before=" + before);
    setThread((t) => t && { ...page, comments: [...t.comments, ...page.comments] });
  }
  async function logout() {
    await api("/api/auth/logout", { method: "POST" });
    setDraft("");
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
            <Show
              when={data().login}
              fallback={
                <Show
                  when={data().signInAvailable}
                  fallback={<p>GitHub sign-in is currently unavailable.</p>}
                >
                  <a class="pill-button" href={"/api/auth/login?video=" + encodeURIComponent(props.video)}>
                    Sign in with GitHub to comment
                  </a>
                </Show>
              }
            >
              {(login) => (
                <form
                  onSubmit={(e) => {
                    e.preventDefault();
                    void run(post);
                  }}
                >
                  <label for="comment-body">Comment as @{login()}</label>
                  <textarea
                    id="comment-body"
                    rows={3}
                    maxlength={2000}
                    required
                    value={draft()}
                    onInput={(e) => setDraft(e.currentTarget.value)}
                  />
                  <button class="pill-button dark" type="submit" disabled={busy() || !draft().trim()}>
                    Post comment
                  </button>
                  <button
                    class="text-button"
                    type="button"
                    disabled={busy()}
                    onClick={() => void run(logout)}
                  >
                    Sign out
                  </button>
                </form>
              )}
            </Show>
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
