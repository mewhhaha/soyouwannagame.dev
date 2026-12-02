import { getRouteApi, Link } from "@tanstack/solid-router";
import { createMemo, For, Show } from "solid-js";
import { VideoCard } from "../components/VideoCard";
import { search, searchPlaylists } from "../data/search";
import { ASKS } from "../data/terms";
import { usePageHead } from "../lib/site";
import { PlaylistCards } from "./Playlists";

const route = getRouteApi("/results");

export function Results() {
  const params = route.useSearch();
  const q = () => params().q ?? "";
  const results = createMemo(() => search(q()));
  const playlists = createMemo(() => searchPlaylists(q()));

  usePageHead(() => ({
    title: q() ? `“${q()}”` : "Search",
    description: "Search game dev lessons.",
  }));

  return (
    <div class="results">
      <h1 class="results-title">
        <Show when={q()} fallback="Search">
          Results for “{q()}”
        </Show>
      </h1>
      <Show when={playlists().length}>
        <section>
          <h2>Playlists</h2>
          <PlaylistCards lists={playlists()} eager />
        </section>
      </Show>
      <Show when={results().length}>
        <h2>Lessons</h2>
      </Show>
      <Show
        when={results().length || playlists().length}
        fallback={
          <div class="empty">
            <p>No lesson matches that yet. Try a game or a plainer word, or one of these:</p>
            <ul class="asks">
              <For each={ASKS}>
                {([label, query]) => (
                  <li>
                    <Link to="/results" search={{ q: query }}>
                      {label}
                    </Link>
                  </li>
                )}
              </For>
            </ul>
          </div>
        }
      >
        <ul class="list">
          <For each={results()}>
            {(t, i) => (
              <li>
                <VideoCard term={t} layout="row" eager={i() < 6} />
              </li>
            )}
          </For>
        </ul>
      </Show>
    </div>
  );
}
