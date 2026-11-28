import { getRouteApi, Link } from "@tanstack/solid-router";
import { createMemo, createSignal, For, onSettled, Show } from "solid-js";
import { AreaAvatar } from "../components/AreaAvatar";
import { CodeView } from "../components/CodeView";
import { Comments } from "../components/Comments";
import { EngineLinks } from "../components/EngineLinks";
import { CloseIcon, CodeIcon, ShareIcon } from "../components/Icons";
import { Player } from "../components/Player";
import { isInteractive, VideoCard } from "../components/VideoCard";
import { areaById, byId, demoOf, inArea, kidsOf, TERMS, type Term } from "../data/terms";
import { useTitle } from "../lib/site";
import { theater } from "../lib/ui";

const route = getRouteApi("/watch/$id");
const hashtag = (name: string) =>
  "#" + name.replace(/\b\w/g, (c) => c.toUpperCase()).replace(/[^A-Za-z0-9]/g, "");

/** Family first, then related words, then the rest of the area, then everything else. */
function upNext(t: Term): Term[] {
  const family = t.kids ? kidsOf(t.id) : t.parent ? [byId[t.parent]!, ...kidsOf(t.parent)] : [];
  const related = (t.related ?? []).map((id) => byId[id]!);
  const seen = new Set<Term>([t]);
  return [...family, ...related, ...inArea(t.area), ...TERMS].filter((x) => !seen.has(x) && !!seen.add(x));
}

export function Watch() {
  const params = route.useParams();
  const search = route.useSearch();
  const term = () => byId[params().id];
  useTitle(() => term()?.name ?? "");
  return (
    <Show when={term()} keyed>
      {(t: Term) => <WatchPage term={t} openCode={!!search().code} />}
    </Show>
  );
}

type Filter = "all" | "area" | "related";

function WatchPage(props: { term: Term; openCode: boolean }) {
  const [expanded, setExpanded] = createSignal(false);
  const [codeOpen, setCodeOpen] = createSignal(false);
  const [shared, setShared] = createSignal("");
  const [filter, setFilter] = createSignal<Filter>("all");
  const area = () => areaById[props.term.area]!;
  const all = createMemo(() => upNext(props.term));
  const next = createMemo(() => {
    const t = props.term;
    const list = all();
    if (filter() === "area") return list.filter((x) => x.area === t.area);
    if (filter() === "related") {
      const near = new Set([...(t.related ?? []), ...(t.parent ? [t.parent] : [])]);
      return list.filter((x) => near.has(x.id) || x.parent === t.id || (!!t.parent && x.parent === t.parent));
    }
    return list.slice(0, 20);
  });
  let codePanel: HTMLElement | undefined;
  onSettled(() => {
    if (props.openCode) showCode();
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
    requestAnimationFrame(() => {
      codePanel?.scrollIntoView({
        block: "start",
        behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth",
      });
      codePanel?.focus({ preventScroll: true });
    });
  };

  return (
    <div class={["watch", { theater: theater() }]}>
      <div class="watch-player">
        <Player term={props.term} next={all()[0]} />
      </div>

      <div class="watch-primary">
        <h1 class="watch-title">{props.term.name}</h1>

        <div class="watch-owner">
          <Link to="/" search={{ area: props.term.area }} class="owner">
            <AreaAvatar area={props.term.area} size={40} />
            <span class="owner-text">
              <span class="owner-name">{area().guide}</span>
              <span class="owner-count">
                {area().name} · {inArea(props.term.area).length} words
              </span>
            </span>
          </Link>
          <Link to="/" search={{ area: props.term.area }} class="pill-button dark">
            See all
          </Link>
          <div class="watch-actions">
            <span class="copy">
              <button type="button" class="pill-button" onClick={share}>
                <ShareIcon />
                Share
              </button>
              <span class="tip" role="status">
                {shared()}
              </span>
            </span>
            <button
              type="button"
              class="pill-button"
              aria-expanded={codeOpen() ? "true" : "false"}
              aria-controls="code-panel"
              onClick={showCode}
            >
              <CodeIcon />
              Code
            </button>
          </div>
        </div>

        <div class="lesson-coach">
          <img
            src={`${import.meta.env.BASE_URL}monkey/${props.term.area === "platformer" ? "motion" : props.term.area}.webp`}
            width="88"
            height="88"
            alt=""
          />
          <p class="lesson-prompt">{props.term.prompt}</p>
        </div>

        <section class={["description", { expanded: expanded() }]} aria-label="Description">
          <p class="description-top">
            <Show when={isInteractive(props.term)}>
              <span>Interactive demo</span>
            </Show>
            <Link to="/" search={{ area: props.term.area }} class="hashtag">
              {hashtag(area().name)}
            </Link>
            <Show when={props.term.parent}>
              {(parent) => (
                <Link to="/watch/$id" params={{ id: parent() }} class="hashtag">
                  {hashtag(byId[parent()]!.name)}
                </Link>
              )}
            </Show>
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
              <EngineLinks id={props.term.id} />
              <p>
                <button type="button" class="text-button" onClick={showCode}>
                  Show the code
                </button>
              </p>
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
            <CodeView demo={demoOf(props.term)} />
          </section>
        </Show>

        <Comments video={props.term.id} />
      </div>

      <aside class="watch-secondary" aria-labelledby="up-next">
        <h2 id="up-next" class="visually-hidden">
          Up next
        </h2>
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
        <ul class="list compact">
          <For each={next()}>
            {(t) => (
              <li>
                <VideoCard term={t} layout="compact" />
              </li>
            )}
          </For>
        </ul>
      </aside>
    </div>
  );
}
