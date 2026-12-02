import { getRouteApi, Link } from "@tanstack/solid-router";
import { For, Show } from "solid-js";
import { FeedCard } from "../components/FeedCard";
import { AREAS, areaById, TERMS } from "../data/terms";
import { usePrefs } from "../lib/prefs";
import { usePageHead } from "../lib/site";

const route = getRouteApi("/");

/** Every lesson as a grid of live previews, filtered by area. */
export function Feed() {
  const { saved } = usePrefs();
  const search = route.useSearch();
  const area = () => search().area;
  const showSaved = () => search().list === "saved";
  const terms = () =>
    showSaved()
      ? saved().flatMap((id) => TERMS.filter((t) => t.id === id))
      : area()
        ? TERMS.filter((t) => t.area === area())
        : TERMS;

  usePageHead(() => {
    if (showSaved()) return { title: "Saved" };
    const currentArea = area();
    if (currentArea) {
      const info = areaById[currentArea];
      return { title: info?.name ?? "" };
    }
    return {
      ogDescription: "Why does my game feel wrong? Live, playable answers from the games that solved it.",
      canonical: "/",
    };
  });

  return (
    <div class="feed">
      <h1 class="visually-hidden">
        {showSaved() ? "Saved lessons" : area() ? areaById[area()!]?.name : "All lessons"}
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
            <p>Press the bookmark on any lesson to keep it here. Saved lessons stay in this browser.</p>
          </div>
        }
      >
        <ul class="grid">
          <For each={terms()}>
            {(t, i) => (
              <li>
                <FeedCard term={t} eager={i() < 12} />
              </li>
            )}
          </For>
        </ul>
      </Show>
    </div>
  );
}
