import { getRouteApi, Link } from "@tanstack/solid-router";
import { For } from "solid-js";
import { VideoCard } from "../components/VideoCard";
import { AREAS, areaById, TERMS } from "../data/terms";
import { useTitle } from "../lib/site";

const route = getRouteApi("/");

/** Every word as a grid of live previews, filtered by area. */
export function Feed() {
  const search = route.useSearch();
  const area = () => search().area;
  const terms = () => (area() ? TERMS.filter((t) => t.area === area()) : TERMS);
  useTitle(() => (area() ? (areaById[area()!]?.name ?? "") : ""));

  return (
    <div class="feed">
      <h1 class="visually-hidden">{area() ? areaById[area()!]?.name : "All game dev words"}</h1>
      <nav class="chips" aria-label="Areas">
        <Link to="/" search={{ area: undefined }} activeOptions={{ explicitUndefined: true }} class="chip">
          All
        </Link>
        <For each={AREAS}>
          {(a) => (
            <Link to="/" search={{ area: a.id }} class="chip">
              {a.name}
            </Link>
          )}
        </For>
      </nav>
      <ul class="grid">
        <For each={terms()}>
          {(t) => (
            <li>
              <VideoCard term={t} />
            </li>
          )}
        </For>
      </ul>
    </div>
  );
}
