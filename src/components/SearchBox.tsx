import { useLocation, useNavigate } from "@tanstack/solid-router";
import { createMemo, createSignal, For, onSettled } from "solid-js";
import { search } from "../data/search";
import { areaById } from "../data/terms";
import { BackIcon, SearchIcon } from "./Icons";

/** The top-bar search: type a question, pick a suggestion, or press Enter for all results. */
export function SearchBox() {
  const navigate = useNavigate();
  const location = useLocation();
  const urlQuery = () => {
    const q = (location().search as { q?: unknown }).q;
    return location().pathname.endsWith("/results") && typeof q === "string" ? q : "";
  };
  const [query, setQuery] = createSignal(urlQuery);
  const [open, setOpen] = createSignal(false);
  const [active, setActive] = createSignal(-1);
  /** narrow screens: the search bar opens over the masthead */
  const [opened, setOpened] = createSignal(false);
  const suggestions = createMemo(() => (query().trim() ? search(query()).slice(0, 8) : []));
  const expanded = () => open() && suggestions().length > 0;
  let input: HTMLInputElement | undefined;

  const watch = (id: string) => {
    setOpen(false);
    setOpened(false);
    input?.blur();
    navigate({ to: "/watch/$id", params: { id } });
  };
  const submit = (e: SubmitEvent) => {
    e.preventDefault();
    const pick = suggestions()[active()];
    if (pick) return watch(pick.id);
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
      <form action="results" method="get" onSubmit={submit}>
        <label for="q" class="visually-hidden">
          Search game dev words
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
          placeholder="What's a sprite?"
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
              onClick={() => watch(t.id)}
            >
              <SearchIcon />
              <span class="s-name">{t.name}</span>
              <span class="s-area">{areaById[t.area]?.name}</span>
            </li>
          )}
        </For>
      </ul>
    </search>
  );
}
