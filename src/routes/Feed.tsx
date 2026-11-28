import { getRouteApi, Link } from "@tanstack/solid-router";
import { For, Show } from "solid-js";
import { FeedCard } from "../components/FeedCard";
import { saved } from "../lib/saved";
import { AREAS, areaById, TERMS } from "../data/terms";
import { useTitle } from "../lib/site";

const route = getRouteApi("/");

/** Every word as a grid of live previews, filtered by area. */
export function Feed() {
  const search = route.useSearch();
  const area = () => search().area;
  const showSaved = () => search().list === "saved";
  const terms = () =>
    showSaved()
      ? saved().flatMap((id) => TERMS.filter((t) => t.id === id))
      : area()
        ? TERMS.filter((t) => t.area === area())
        : TERMS;
  useTitle(() => (showSaved() ? "Saved" : area() ? (areaById[area()!]?.name ?? "") : ""));

  return (
    <div class="feed">
      <h1 class="visually-hidden">
        {showSaved() ? "Saved words" : area() ? areaById[area()!]?.name : "All game dev words"}
      </h1>
      <nav class="chips" aria-label="Areas">
        <Link
          to="/"
          search={{ area: undefined, list: undefined }}
          activeOptions={{ explicitUndefined: true }}
          class="chip"
        >
          All
        </Link>
        <Link to="/playlists" class="chip">
          Playlists
        </Link>
        <For each={AREAS}>
          {(a) => (
            <Link to="/" search={{ area: a.id, list: undefined }} class="chip">
              {a.name}
            </Link>
          )}
        </For>
      </nav>
      <Show
        when={terms().length}
        fallback={
          <div class="empty">
            <h2>Nothing saved yet</h2>
            <p>Press the bookmark on any word to keep it here. Saved words stay in this browser.</p>
          </div>
        }
      >
        <ul class="grid">
          <For each={terms()}>
            {(t) => (
              <li>
                <FeedCard term={t} />
              </li>
            )}
          </For>
        </ul>
      </Show>
    </div>
  );
}
