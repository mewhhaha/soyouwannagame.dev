import { useNavigate, useRouterState } from "@tanstack/solid-router";
import { createMemo, createSignal, For, onSettled } from "solid-js";
import { search, searchPlaylists } from "../data/search";
import { areaById } from "../data/terms";
import { BackIcon, SearchIcon } from "./Icons";

/** The top-bar search: type a question, pick a suggestion, or press Enter for all results. */
export function SearchBox() {
  const navigate = useNavigate();
  const location = useRouterState({ select: (s) => s.resolvedLocation ?? s.location });
  const urlQuery = () => {
    const loc = location();
    const q = (loc.search as { q?: unknown }).q;
    return loc.pathname.replace(/\/+$/, "").endsWith("/results") && typeof q === "string" ? q : "";
  };
  const [query, setQuery] = createSignal(urlQuery);
  const [open, setOpen] = createSignal(false);
  const [active, setActive] = createSignal(-1);
  /** narrow screens: the search bar opens over the masthead */
  const [opened, setOpened] = createSignal(false);
  const suggestions = createMemo(() =>
    [
      ...searchPlaylists(query())
        .slice(0, 3)
        .map((p) => ({ id: p.id, name: p.name, label: "Playlist", playlist: true })),
      ...search(query()).map((t) => ({
        id: t.id,
        name: t.name,
        label: areaById[t.area]?.name,
        playlist: false,
      })),
    ].slice(0, 8),
  );
  const expanded = () => open() && suggestions().length > 0;
  let input: HTMLInputElement | undefined;

  const select = (item: ReturnType<typeof suggestions>[number]) => {
    setOpen(false);
    setOpened(false);
    input?.blur();
    navigate({ to: item.playlist ? "/playlist/$id" : "/watch/$id", params: { id: item.id } });
  };
  const submit = (e: SubmitEvent) => {
    e.preventDefault();
    const pick = suggestions()[active()];
    if (pick) return select(pick);
    const q = query().trim();
    if (!q) return;
    setOpen(false);
    setOpened(false);
    input?.blur();
    navigate({ to: "/results", search: { q } });
  };
  const move = (by: number) => {
    const n = suggestions().length;
    if (!n) return;
    setOpen(true);
    // cycle through the suggestions and back to the typed text (-1)
    setActive((i) => ((((i + 1 + by) % (n + 1)) + n + 1) % (n + 1)) - 1);
  };

  // "/" jumps to search, as on most video sites.
  onSettled(() => {
    const onKey = (e: KeyboardEvent) => {
      const t = e.target as HTMLElement;
      if (e.key !== "/" || e.metaKey || e.ctrlKey || t.closest("input, textarea, [contenteditable]")) return;
      e.preventDefault();
      input?.focus();
      input?.select();
    };
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  });

  return (
    <search class={["search", { open: opened() }]}>
      <button
        type="button"
        class="icon-button search-toggle"
        aria-label="Search"
        onClick={() => {
          setOpened(true);
          requestAnimationFrame(() => input?.focus());
        }}
      >
        <SearchIcon />
      </button>
      <button
        type="button"
        class="icon-button search-back"
        aria-label="Close search"
        onClick={() => setOpened(false)}
      >
        <BackIcon />
      </button>
      <form action={`${import.meta.env.BASE_URL}results`} method="get" onSubmit={submit}>
        <label for="q" class="visually-hidden">
          Search lessons, games or technology
        </label>
        <input
          id="q"
          ref={(el) => (input = el)}
          name="q"
          type="search"
          role="combobox"
          aria-autocomplete="list"
          aria-controls="suggestions"
          aria-expanded={expanded() ? "true" : "false"}
          aria-activedescendant={active() >= 0 && expanded() ? `s-${suggestions()[active()]?.id}` : undefined}
          aria-keyshortcuts="/"
          autocomplete="off"
          spellcheck={false}
          enterkeyhint="search"
          placeholder="Search lessons, games or technology"
          value={query()}
          onInput={(e) => {
            setQuery(e.currentTarget.value);
            setActive(-1);
            setOpen(true);
          }}
          onFocus={() => setOpen(true)}
          onBlur={() => setOpen(false)}
          onKeyDown={(e) => {
            if (e.key === "ArrowDown") (e.preventDefault(), move(1));
            else if (e.key === "ArrowUp") (e.preventDefault(), move(-1));
            else if (e.key === "Escape" && expanded()) (e.preventDefault(), setOpen(false), setActive(-1));
            else if (e.key === "Escape" && opened()) setOpened(false);
          }}
        />
        <button type="submit" class="search-go" aria-label="Search">
          <SearchIcon />
        </button>
        <kbd class="search-key" aria-hidden="true">
          /
        </kbd>
      </form>
      <ul id="suggestions" role="listbox" aria-label="Suggestions" hidden={!expanded()}>
        <For each={suggestions()}>
          {(t, i) => (
            <li
              id={`s-${t.id}`}
              role="option"
              aria-selected={i() === active() ? "true" : "false"}
              onPointerDown={(e) => e.preventDefault()}
              onPointerMove={() => setActive(i())}
              onClick={() => select(t)}
            >
              <SearchIcon />
              <span class="s-name">{t.name}</span>
              <span class="s-area">{t.label}</span>
            </li>
          )}
        </For>
      </ul>
    </search>
  );
}
