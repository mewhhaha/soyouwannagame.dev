import { getRouteApi, Link } from "@tanstack/solid-router";
import { createMemo, createSignal, For, onSettled, Show } from "solid-js";
import { AreaAvatar } from "../components/AreaAvatar";
import { CodeView } from "../components/CodeView";
import { Comments } from "../components/Comments";
import { EngineLinks } from "../components/EngineLinks";
import { CloseIcon, CodeIcon, ShareIcon } from "../components/Icons";
import { Preview } from "../thumbs/Preview";
import { Player } from "../components/Player";
import { isInteractive, VideoCard } from "../components/VideoCard";
import { playlistById, playlistsFor } from "../data/playlists";
import { areaById, byId, demoOf, inArea, TERMS, type Term } from "../data/terms";
import { TOUCH_PADS } from "../data/touchPads";
import type { CommentsLoadResult } from "../lib/comments";
import { loadSource } from "../lib/demoSource";
import { highlight } from "../lib/highlight";
import { usePrefs } from "../lib/prefs";
import { ORIGIN, usePageHead } from "../lib/site";

const route = getRouteApi("/watch/$id");
const hashtag = (name: string) =>
  "#" + name.replace(/\b\w/g, (c) => c.toUpperCase()).replace(/[^A-Za-z0-9]/g, "");

/** Related lessons first, then the same game, then the rest of the area, then everything else. */
function upNext(t: Term): Term[] {
  const related = (t.related ?? []).map((id) => byId[id]!);
  const sameGame = t.game ? TERMS.filter((x) => x.game === t.game) : [];
  const seen = new Set<Term>([t]);
  return [...related, ...sameGame, ...inArea(t.area), ...TERMS].filter((x) => !seen.has(x) && !!seen.add(x));
}

export function Watch() {
  const params = route.useParams();
  const search = route.useSearch();
  const loaderData = route.useLoaderData();
  const term = () => byId[params().id];

  usePageHead(() => {
    const t = term();
    if (!t) return {};
    return {
      title: `${t.problem} · ${t.name}`,
      description: t.short,
      ogTitle: t.problem,
      ogDescription: t.short,
      ogImage: `${ORIGIN}/covers/${t.id}.webp`,
      author: areaById[t.area]?.guide,
      canonical: `/watch/${t.id}/`,
    };
  });

  return (
    <Show when={term()} keyed>
      {(t: Term) => (
        <WatchPage
          term={t}
          openCode={!!search().code}
          playlist={search().playlist}
          comments={loaderData().comments}
          codeHtml={loaderData().codeHtml}
        />
      )}
    </Show>
  );
}

type Filter = "all" | "area" | "related";

function WatchPage(props: {
  term: Term;
  openCode: boolean;
  playlist?: string;
  comments: CommentsLoadResult;
  codeHtml?: string;
}) {
  const { theater } = usePrefs();
  const [guided, setGuided] = createSignal(false);
  const [paused, setPaused] = createSignal(false);
  const [showSprite, setShowSprite] = createSignal(false);
  const [expanded, setExpanded] = createSignal(false);
  const [codeOpen, setCodeOpen] = createSignal(() => props.openCode);
  const [prefetchedCode, setPrefetchedCode] = createSignal<string | undefined>(undefined);
  const [shared, setShared] = createSignal("");
  const [filter, setFilter] = createSignal<Filter>("all");
  const area = () => areaById[props.term.area]!;
  const activeList = () => {
    const list = playlistById.get(props.playlist ?? "");
    return list?.lessons.includes(props.term.id) ? list : undefined;
  };
  const playlistNext = () => {
    const list = activeList();
    return list && byId[list.lessons[list.lessons.indexOf(props.term.id) + 1]];
  };
  const all = createMemo(() => upNext(props.term));
  const next = createMemo(() => {
    const t = props.term;
    const list = all();
    if (filter() === "area") return list.filter((x) => x.area === t.area);
    if (filter() === "related") {
      const near = new Set(t.related);
      return list.filter((x) => near.has(x.id) || (!!t.game && x.game === t.game));
    }
    return list.slice(0, 20);
  });
  let codePanel: HTMLElement | undefined;
  let warmingCode = false;

  const warmCode = () => {
    if (warmingCode || props.codeHtml !== undefined || prefetchedCode() !== undefined) return;
    warmingCode = true;
    void loadSource(demoOf(props.term))
      .then(highlight)
      .then((html) => setPrefetchedCode(html))
      .catch(() => {
        warmingCode = false;
      });
  };

  const scrollToCode = () => {
    requestAnimationFrame(() => {
      codePanel?.scrollIntoView({
        block: "start",
        behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth",
      });
      codePanel?.focus({ preventScroll: true });
    });
  };

  onSettled(() => {
    if (props.openCode) scrollToCode();
  });

  const share = async () => {
    const data = { title: props.term.name, text: props.term.short, url: location.href };
    try {
      if (navigator.share) await navigator.share(data);
      else {
        await navigator.clipboard.writeText(location.href);
        setShared("Link copied");
        setTimeout(() => setShared(""), 2000);
      }
    } catch {
      /* the share sheet was dismissed */
    }
  };

  const showCode = () => {
    setCodeOpen(true);
    scrollToCode();
  };

  const resolvedCodeHtml = () => props.codeHtml ?? prefetchedCode();

  return (
    <div class={["watch", { theater: theater() }]} data-area={props.term.area}>
      <div class="watch-player">
        <Show
          when={!showSprite() && props.term.film}
          fallback={
            <Show
              when={guided()}
              fallback={
                <Player
                  term={props.term}
                  next={activeList() ? playlistNext() : all()[0]}
                  playlist={activeList()?.id}
                />
              }
            >
              <div class="player breakdown">
                <Preview term={props.term} captions paused={paused()} />
              </div>
            </Show>
          }
        >
          {(film) => (
            <video
              class="lesson-film"
              style={{ "view-transition-name": `demo-${props.term.id}` }}
              controls
              playsinline
              preload="metadata"
              aria-label={`${film().title}. ${props.term.short}`}
              poster={`${import.meta.env.BASE_URL}covers/${props.term.id}.webp`}
              src={`${import.meta.env.BASE_URL}films/${film().slug}/${film().slug}.mp4`}
            >
              <track
                kind="captions"
                srclang="en"
                label="English"
                src={`${import.meta.env.BASE_URL}films/${film().slug}/captions.vtt`}
              />
            </video>
          )}
        </Show>
        <Show when={!props.term.film}>
          <div class="lesson-modes segmented" role="group" aria-label="Lesson view">
            <button
              type="button"
              class="chip"
              aria-pressed={guided() ? "false" : "true"}
              onClick={() => setGuided(false)}
            >
              Interactive demo
            </button>
            <button
              type="button"
              class="chip"
              aria-pressed={guided() ? "true" : "false"}
              onClick={() => {
                setPaused(false);
                setGuided(true);
              }}
            >
              Watch breakdown
            </button>
            <Show when={guided()}>
              <button type="button" class="chip" onClick={() => setPaused(!paused())}>
                {paused() ? "Resume" : "Pause"}
              </button>
            </Show>
          </div>
        </Show>
        <Show when={props.term.film}>
          {(film) => (
            <div class="film-views segmented" role="group" aria-label="Lesson view">
              <button
                type="button"
                class="chip"
                aria-pressed={showSprite() ? "false" : "true"}
                onClick={() => setShowSprite(false)}
              >
                {film().title} · Film
              </button>
              <button
                type="button"
                class="chip"
                aria-pressed={showSprite() ? "true" : "false"}
                onClick={() => setShowSprite(true)}
              >
                Try the sprite
              </button>
            </div>
          )}
        </Show>
      </div>

      <div class="watch-primary">
        <h1 class="watch-title">{props.term.problem}</h1>
        <p class="watch-answer">
          <span>{props.term.area === "bugs" ? "The fix" : "The trick"}</span>
          <strong>{props.term.name}</strong>
          <Show when={props.term.game}>{(game) => <span class="watch-game">inspired by {game()}</span>}</Show>
        </p>

        <div class="watch-owner">
          <Link to="/" search={{ area: props.term.area }} class="owner">
            <AreaAvatar area={props.term.area} size={40} />
            <span class="owner-text">
              <span class="owner-name">{area().guide}</span>
              <span class="owner-count">
                {area().name} · {inArea(props.term.area).length} lessons
              </span>
            </span>
          </Link>
          <Link to="/" search={{ area: props.term.area }} class="pill-button dark">
            See all
          </Link>
          <div class="watch-actions">
            <span class="copy">
              <button type="button" class="pill-button share" aria-label="Share" onClick={share}>
                <ShareIcon />
                <span>Share</span>
              </button>
              <span class="tip" role="status">
                {shared()}
              </span>
            </span>
          </div>
        </div>

        <div class="lesson-coach">
          <img
            src={`${import.meta.env.BASE_URL}monkey/${props.term.area === "platformer" ? "motion" : props.term.area}.webp`}
            width="88"
            height="88"
            alt=""
          />
          <div class="lesson-prompt">
            <p>{props.term.prompt}</p>
            <Show when={props.term.play ?? props.term.hint}>
              {(hint) => <p class={["lesson-hint", { playable: props.term.id in TOUCH_PADS }]}>{hint()}</p>}
            </Show>
          </div>
        </div>

        <section class={["description", { expanded: expanded() }]} aria-label="Description">
          <p class="description-top">
            <Show when={isInteractive(props.term)}>
              <span>{props.term.play ? "Playable demo" : "Interactive demo"}</span>
            </Show>
            <Link to="/" search={{ area: props.term.area }} class="hashtag">
              {hashtag(area().name)}
            </Link>
            <For each={playlistsFor(props.term.id)}>
              {(list) => (
                <Link to="/playlist/$id" params={{ id: list.id }} class="hashtag">
                  {list.name}
                </Link>
              )}
            </For>
          </p>
          <div class="description-body">
            <p class="description-short">{props.term.short}</p>
            <p>{props.term.body}</p>
            <Show when={expanded()}>
              <Show when={props.term.aka?.length}>
                <p>
                  <strong>Also called:</strong> {props.term.aka!.join(", ")}
                </p>
              </Show>
              <Show when={props.term.related?.length}>
                <p class="related">
                  <strong>Related:</strong>{" "}
                  <For each={props.term.related}>
                    {(id, i) => (
                      <>
                        {i() > 0 && ", "}
                        <Link to="/watch/$id" params={{ id }}>
                          {byId[id]?.name}
                        </Link>
                      </>
                    )}
                  </For>
                </p>
              </Show>
              <Show when={props.term.film}>
                {(film) => (
                  <>
                    <p>
                      <a
                        href={`${import.meta.env.BASE_URL}films/${film().slug}/${film().slug}.blend`}
                        download
                      >
                        Rigged Blender scene
                      </a>
                      {" · "}
                      <a href={`${import.meta.env.BASE_URL}films/${film().slug}/sprites.png`} download>
                        Sprite sheet (12 × 8)
                      </a>
                    </p>
                    <p>{film().credits}</p>
                    <ul>
                      <For each={film().sources}>
                        {(source) => (
                          <li>
                            <a href={source.url}>{source.label}</a>
                          </li>
                        )}
                      </For>
                    </ul>
                  </>
                )}
              </Show>
              <EngineLinks id={props.term.id} />
            </Show>
          </div>
          <button
            type="button"
            class="more"
            aria-expanded={expanded() ? "true" : "false"}
            onClick={() => setExpanded(!expanded())}
          >
            {expanded() ? "Show less" : "...more"}
          </button>
        </section>

        <Show when={!codeOpen()}>
          <button
            type="button"
            class="pill-button"
            aria-expanded={codeOpen() ? "true" : "false"}
            aria-controls="code-panel"
            onPointerEnter={warmCode}
            onFocus={warmCode}
            onClick={showCode}
          >
            <CodeIcon />
            Show the code
          </button>
        </Show>

        <Show when={codeOpen()}>
          <section
            id="code-panel"
            class="panel"
            aria-labelledby="code-title"
            tabindex="-1"
            ref={(el) => (codePanel = el)}
          >
            <header class="panel-head">
              <h2 id="code-title">Code</h2>
              <button
                type="button"
                class="icon-button"
                aria-label="Close code"
                onClick={() => setCodeOpen(false)}
              >
                <CloseIcon />
              </button>
            </header>
            <CodeView demo={demoOf(props.term)} initialHtml={resolvedCodeHtml()} />
          </section>
        </Show>

        <Comments video={props.term.id} initial={props.comments} />
      </div>

      <aside class="watch-secondary" aria-labelledby="up-next">
        <h2 id="up-next" class="visually-hidden">
          Up next
        </h2>
        <Show when={activeList()}>
          {(list) => (
            <p>
              <Link to="/playlist/$id" params={{ id: list().id }}>
                {list().name}
              </Link>{" "}
              · Lesson {list().lessons.indexOf(props.term.id) + 1} of {list().lessons.length}
            </p>
          )}
        </Show>
        <Show when={!activeList()}>
          <div class="chips" role="group" aria-label="Filter up next">
            <button
              type="button"
              class="chip"
              aria-pressed={filter() === "all" ? "true" : "false"}
              onClick={() => setFilter("all")}
            >
              All
            </button>
            <button
              type="button"
              class="chip"
              aria-pressed={filter() === "area" ? "true" : "false"}
              onClick={() => setFilter("area")}
            >
              From {area().name}
            </button>
            <button
              type="button"
              class="chip"
              aria-pressed={filter() === "related" ? "true" : "false"}
              onClick={() => setFilter("related")}
            >
              Related
            </button>
          </div>
        </Show>
        <ul class="list compact">
          <For
            each={
              activeList()
                ?.lessons.filter((id) => id !== props.term.id)
                .map((id) => byId[id]!) ?? next()
            }
          >
            {(t, i) => (
              <li>
                <VideoCard term={t} layout="compact" playlist={activeList()?.id} eager={i() < 6} />
              </li>
            )}
          </For>
        </ul>
      </aside>
    </div>
  );
}
