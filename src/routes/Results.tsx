import { getRouteApi, Link } from "@tanstack/solid-router";
import { createMemo, For, Show } from "solid-js";
import { VideoCard } from "../components/VideoCard";
import { search, searchPlaylists } from "../data/search";
import { ASKS } from "../data/terms";
import { useTitle } from "../lib/site";

import { PlaylistCards } from "./Playlists";

const route = getRouteApi("/results");

export function Results() {
  const params = route.useSearch();
  const q = () => params().q ?? "";
  const results = createMemo(() => search(q()));
  const playlists = createMemo(() => searchPlaylists(q()));
  useTitle(() => (q() ? `“${q()}”` : "Search"));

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
          <PlaylistCards lists={playlists()} />
        </section>
      </Show>
      <Show when={results().length}>
        <h2>Lessons</h2>
      </Show>
      <Show
        when={results().length || playlists().length}
        fallback={
          <div class="empty">
            <p>No word matches that yet. Try a plainer word, or one of these:</p>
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
            {(t) => (
              <li>
                <VideoCard term={t} layout="row" />
              </li>
            )}
          </For>
        </ul>
      </Show>
    </div>
  );
}
