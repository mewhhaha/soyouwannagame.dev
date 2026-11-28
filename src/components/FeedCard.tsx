import { Link } from "@tanstack/solid-router";
import { createSignal, For, onSettled, Show } from "solid-js";
import { ENGINES } from "../data/engines";
import { areaById, type Term } from "../data/terms";
import { savedSet, toggleSaved } from "../lib/saved";
import { captions, setCaptions } from "../lib/ui";
import { AreaAvatar } from "./AreaAvatar";
import {
  BookmarkFilledIcon,
  BookmarkIcon,
  CaptionsIcon,
  CodeIcon,
  ExternalIcon,
  LinkIcon,
  MoreIcon,
  ShareIcon,
} from "./Icons";
import { Thumbnail } from "./Thumbnail";
import { isInteractive } from "./VideoCard";

/**
 * A word in the feed, framed like a video card: the thumbnail on top (it previews while you
 * point at it or focus it), a big title, then the channel and the card's actions.
 */
export function FeedCard(props: { term: Term }) {
  const [hovered, setHovered] = createSignal(false);
  const [focused, setFocused] = createSignal(false);
  const [inView, setInView] = createSignal(false);
  const [note, setNote] = createSignal("");
  const playing = () => hovered() || focused() || inView();
  const url = () => new URL(`watch/${props.term.id}`, document.baseURI).href;
  const menuId = () => `more-${props.term.id}`;
  const docs = () => [
    ...(ENGINES[props.term.id]?.godot ?? []).slice(0, 1).map((d) => ["Godot", ...d] as const),
    ...(ENGINES[props.term.id]?.unity ?? []).slice(0, 1).map((d) => ["Unity", ...d] as const),
  ];
  let card: HTMLElement | undefined;
  let menu: HTMLElement | undefined;
  let noteTimer = 0;

  const flash = (text: string) => {
    clearTimeout(noteTimer);
    setNote(text);
    noteTimer = window.setTimeout(() => setNote(""), 2000);
  };
  const share = async () => {
    menu?.hidePopover();
    try {
      if (navigator.share)
        await navigator.share({ title: props.term.name, text: props.term.short, url: url() });
      else (await navigator.clipboard.writeText(url()), flash("Link copied"));
    } catch {
      /* the share sheet was dismissed */
    }
  };
  const copy = async () => {
    menu?.hidePopover();
    try {
      await navigator.clipboard.writeText(url());
      flash("Link copied");
    } catch {
      flash("Couldn't copy the link");
    }
  };
  const save = () => {
    const was = savedSet().has(props.term.id);
    toggleSaved(props.term.id);
    flash(was ? "Removed from Saved" : "Saved");
  };

  // On touch screens there's no hover: preview the card that's fully on screen.
  onSettled(() => {
    if (!card || matchMedia("(hover: hover)").matches) return;
    const io = new IntersectionObserver(([e]) => setInView(e.intersectionRatio > 0.9), {
      threshold: [0, 0.9],
    });
    io.observe(card);
    return () => io.disconnect();
  });

  return (
    <article
      class={["card", { playing: playing() }]}
      ref={(el) => (card = el)}
      aria-labelledby={`title-${props.term.id}`}
      onPointerEnter={() => setHovered(true)}
      onPointerLeave={() => setHovered(false)}
      onFocusIn={() => setFocused(true)}
      onFocusOut={(e) => setFocused(!!card?.contains(e.relatedTarget as Node | null))}
    >
      <div class="card-media">
        <Link
          to="/watch/$id"
          params={{ id: props.term.id }}
          class="card-thumb"
          tabindex="-1"
          aria-hidden="true"
        >
          <Thumbnail term={props.term} playing={playing()} captions={captions()} size="large" />
        </Link>
        <Show when={isInteractive(props.term)}>
          <span class="badge">Interactive</span>
        </Show>
        <div class="card-overlay">
          <button
            type="button"
            class="overlay-button"
            aria-label="Captions"
            aria-pressed={captions() ? "true" : "false"}
            onClick={() => setCaptions(!captions())}
          >
            <CaptionsIcon />
          </button>
        </div>
      </div>

      <div class="card-body">
        <h2 class="card-title" id={`title-${props.term.id}`}>
          <Link to="/watch/$id" params={{ id: props.term.id }}>
            {props.term.name}
          </Link>
        </h2>
        <div class="card-meta">
          <Link
            to="/"
            search={{ area: props.term.area }}
            class="card-avatar"
            tabindex="-1"
            aria-hidden="true"
          >
            <AreaAvatar area={props.term.area} size={40} />
          </Link>
          <p class="card-byline">
            <Link to="/" search={{ area: props.term.area }}>
              {areaById[props.term.area]?.name}
            </Link>
            <Show when={props.term.aka?.length}>
              <span>Also called {props.term.aka![0]}</span>
            </Show>
          </p>
          <div class="card-actions">
            <span class="copy">
              <button
                type="button"
                class="icon-button"
                aria-label={`Save ${props.term.name}`}
                aria-pressed={savedSet().has(props.term.id) ? "true" : "false"}
                onClick={save}
              >
                {savedSet().has(props.term.id) ? <BookmarkFilledIcon /> : <BookmarkIcon />}
              </button>
              <span class="tip" role="status">
                {note()}
              </span>
            </span>
            <button
              type="button"
              class="icon-button"
              aria-label={`More actions for ${props.term.name}`}
              popovertarget={menuId()}
            >
              <MoreIcon />
            </button>
            <div id={menuId()} class="card-menu" popover ref={(el) => (menu = el)}>
              <ul>
                <li>
                  <button type="button" onClick={share}>
                    <ShareIcon />
                    Share
                  </button>
                </li>
                <li>
                  <button type="button" onClick={copy}>
                    <LinkIcon />
                    Copy link
                  </button>
                </li>
                <li>
                  <Link
                    to="/watch/$id"
                    params={{ id: props.term.id }}
                    search={{ code: true }}
                    onClick={() => menu?.hidePopover()}
                  >
                    <CodeIcon />
                    Show the code
                  </Link>
                </li>
                <For each={docs()}>
                  {([engine, label, href]) => (
                    <li>
                      <a href={href} rel="noopener">
                        <ExternalIcon />
                        <span>
                          {engine}: <code>{label}</code>
                        </span>
                      </a>
                    </li>
                  )}
                </For>
              </ul>
            </div>
          </div>
        </div>
      </div>
    </article>
  );
}
