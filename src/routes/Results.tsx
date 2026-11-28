import { getRouteApi, Link } from "@tanstack/solid-router";
import { createMemo, For, Show } from "solid-js";
import { VideoCard } from "../components/VideoCard";
import { search } from "../data/search";
import { ASKS } from "../data/terms";
import { useTitle } from "../lib/site";

const route = getRouteApi("/results");

export function Results() {
  const params = route.useSearch();
  const q = () => params().q ?? "";
  const results = createMemo(() => search(q()));
  useTitle(() => (q() ? `“${q()}”` : "Search"));

  return (
    <div class="results">
      <h1 class="results-title">
        <Show when={q()} fallback="Search">
          {results().length} {results().length === 1 ? "word matches" : "words match"} “{q()}”
        </Show>
      </h1>
      <Show
        when={results().length}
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
