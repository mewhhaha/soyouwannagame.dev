import { getRouteApi, Link } from "@tanstack/solid-router";
import { For, Show } from "solid-js";
import { VideoCard } from "../components/VideoCard";
import { PLAYLISTS, playlistById, type Playlist } from "../data/playlists";
import { byId } from "../data/terms";
import { useTitle } from "../lib/site";

export function PlaylistCards(props: { lists: Playlist[] }) {
  return (
    <ul class="playlist-cards">
      <For each={props.lists}>
        {(list) => (
          <li>
            <Link to="/playlist/$id" params={{ id: list.id }} class="playlist-card">
              <img src={`${import.meta.env.BASE_URL}covers/${list.lessons[0]}.webp`} alt="" loading="lazy" />
              <span>
                <strong>{list.name}</strong>
                <small>{list.lessons.length} lessons</small>
              </span>
            </Link>
          </li>
        )}
      </For>
    </ul>
  );
}

export function PlaylistIndex() {
  useTitle(() => "Playlists");
  return (
    <div class="results">
      <h1>Playlists</h1>
      <For each={["Games", "Rendering", "Technology and eras"] as const}>
        {(group) => (
          <section>
            <h2>{group}</h2>
            <PlaylistCards lists={PLAYLISTS.filter((p) => p.group === group)} />
          </section>
        )}
      </For>
    </div>
  );
}

const route = getRouteApi("/playlist/$id");
export function PlaylistPage() {
  const params = route.useParams();
  const list = () => playlistById.get(params().id)!;
  useTitle(() => list().name);
  return (
    <div class="results">
      <Link to="/playlists">All playlists</Link>
      <h1>{list().name}</h1>
      <p>{list().description}</p>
      <Show when={list().source}>
        {(s) => (
          <p>
            <a href={s().url}>{s().title}</a>
          </p>
        )}
      </Show>
      <ol class="playlist-queue">
        <For each={list().lessons}>
          {(id) => (
            <li>
              <VideoCard term={byId[id]!} layout="row" playlist={list().id} />
            </li>
          )}
        </For>
      </ol>
    </div>
  );
}
