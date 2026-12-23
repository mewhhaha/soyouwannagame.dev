import { Link, useNavigate } from "@tanstack/solid-router";
import { For } from "solid-js";
import { AREAS, TERMS } from "../data/terms";
import { usePrefs } from "../lib/prefs";
import { REPO } from "../lib/site";
import { AreaAvatar } from "./AreaAvatar";
import {
  BookmarkIcon,
  CodeIcon,
  HomeFilledIcon,
  HomeIcon,
  PlaylistIcon,
  PlusIcon,
  ShuffleIcon,
} from "./Icons";

export function useRandomWord() {
  const navigate = useNavigate();
  return () =>
    navigate({ to: "/watch/$id", params: { id: TERMS[Math.floor(Math.random() * TERMS.length)].id } });
}

/** The full guide: home, the areas as channels, and links about the project. */
export function Guide(props: { onPick?: () => void }) {
  const random = useRandomWord();
  const { saved } = usePrefs();
  return (
    <nav class="guide" aria-label="Main">
      <ul class="guide-section">
        <li>
          <Link
            to="/"
            search={{ area: undefined, list: undefined }}
            activeOptions={{ explicitUndefined: true }}
            class="guide-item"
            onClick={() => props.onPick?.()}
          >
            {(state: { isActive: boolean }) => (
              <>
                {state.isActive ? <HomeFilledIcon /> : <HomeIcon />}
                <span>Home</span>
              </>
            )}
          </Link>
        </li>
        <li>
          <Link to="/playlists" class="guide-item" onClick={() => props.onPick?.()}>
            <PlaylistIcon />
            <span>Playlists</span>
          </Link>
        </li>
        <li>
          <Link to="/" search={{ list: "saved" }} class="guide-item" onClick={() => props.onPick?.()}>
            <BookmarkIcon />
            <span>Saved</span>
            <span class="guide-count">{saved().length || ""}</span>
          </Link>
        </li>
        <li>
          <button type="button" class="guide-item" onClick={() => (props.onPick?.(), random())}>
            <ShuffleIcon />
            <span>Random lesson</span>
          </button>
        </li>
      </ul>
      <h2 class="guide-heading">Areas</h2>
      <ul class="guide-section">
        <For each={AREAS}>
          {(a) => (
            <li>
              <Link
                to="/"
                search={{ area: a.id, list: undefined }}
                class="guide-item"
                data-area={a.id}
                onClick={() => props.onPick?.()}
              >
                <AreaAvatar area={a.id} size={24} />
                <span>{a.name}</span>
              </Link>
            </li>
          )}
        </For>
      </ul>
      <h2 class="guide-heading">Project</h2>
      <ul class="guide-section">
        <li>
          <a class="guide-item" href={REPO}>
            <CodeIcon />
            <span>Source code</span>
          </a>
        </li>
        <li>
          <a class="guide-item" href={`${REPO}/issues/new?title=Lesson%20suggestion%3A%20`}>
            <PlusIcon />
            <span>Suggest a lesson</span>
          </a>
        </li>
      </ul>
      <p class="guide-foot">
        Every preview is drawn live in your browser. Made for people learning game development.
      </p>
    </nav>
  );
}

/** The narrow guide shown when the full one is collapsed. */
export function MiniGuide() {
  const random = useRandomWord();
  return (
    <nav class="mini-guide" aria-label="Main">
      <Link
        to="/"
        search={{ area: undefined, list: undefined }}
        activeOptions={{ explicitUndefined: true }}
        class="mini-item"
      >
        {(state: { isActive: boolean }) => (
          <>
            {state.isActive ? <HomeFilledIcon /> : <HomeIcon />}
            <span>Home</span>
          </>
        )}
      </Link>
      <Link to="/playlists" class="mini-item">
        <PlaylistIcon />
        <span>Playlists</span>
      </Link>
      <button type="button" class="mini-item" onClick={random}>
        <ShuffleIcon />
        <span>Random</span>
      </button>
      <a class="mini-item" href={REPO}>
        <CodeIcon />
        <span>Source</span>
      </a>
    </nav>
  );
}
