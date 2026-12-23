import { getRouteApi, Link } from "@tanstack/solid-router";
import { createEffect, For, Show } from "solid-js";
import { AreaAvatar } from "../components/AreaAvatar";
import { FeedCard } from "../components/FeedCard";
import { AREAS, areaById, byId, TERMS } from "../data/terms";
import { usePrefs } from "../lib/prefs";
import { usePageHead } from "../lib/site";

const route = getRouteApi("/");

// Open the unfiltered feed with a cross-section of the subjects taught here.
const highlights = [
  "coyote-time",
  "hit-stop",
  "point-scan",
  "day-night-tint",
  "z-fighting",
  "grass-sway",
  "merge-order",
  "mode-seven",
  "typewriter-text",
  "ink-paint",
  "painted-isometric",
  "boids",
  "rollback-netcode",
  "battle-transition",
];
const feed = [...highlights.map((id) => byId[id]!), ...TERMS.filter((t) => !highlights.includes(t.id))];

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
        : feed;

  usePageHead(() => {
    if (showSaved()) return { title: "Saved" };
    const currentArea = area();
    if (currentArea) {
      const info = areaById[currentArea];
      return { title: info?.name ?? "" };
    }
    return {
      canonical: "/",
    };
  });

  // Bring the picked area into view in the chip row.
  let chips: HTMLElement | undefined;
  createEffect(area, () => {
    const picked = chips?.querySelector<HTMLElement>('[aria-current="page"]');
    if (chips && picked)
      chips.scrollTo({ left: picked.offsetLeft - (chips.clientWidth - picked.offsetWidth) / 2 });
  });

  return (
    <div class="feed">
      <h1 class="visually-hidden">
        {showSaved() ? "Saved lessons" : area() ? areaById[area()!]?.name : "All lessons"}
      </h1>
      <nav class="chips" aria-label="Areas" ref={(el) => (chips = el)}>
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
            <Link to="/" search={{ area: a.id, list: undefined }} class="chip" data-area={a.id}>
              <AreaAvatar area={a.id} size={24} />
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
