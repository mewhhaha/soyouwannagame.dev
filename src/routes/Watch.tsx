import { getRouteApi, Link } from "@tanstack/solid-router";
import { createSignal, For, Show } from "solid-js";
import { AreaAvatar } from "../components/AreaAvatar";
import { CodeView } from "../components/CodeView";
import { Comments } from "../components/Comments";
import { EngineLinks } from "../components/EngineLinks";
import { Player } from "../components/Player";
import { VideoCard } from "../components/VideoCard";
import { areaById, byId, demoOf, inArea, kidsOf, TERMS, type Term } from "../data/terms";
import { useTitle } from "../lib/site";

const route = getRouteApi("/watch/$id");

/** Family first, then related words, then the rest of the area. */
function upNext(t: Term): Term[] {
  const family = t.kids ? kidsOf(t.id) : t.parent ? [byId[t.parent]!, ...kidsOf(t.parent)] : [];
  const related = (t.related ?? []).map((id) => byId[id]!);
  const seen = new Set<Term>([t]);
  return [...family, ...related, ...inArea(t.area), ...TERMS]
    .filter((x) => !seen.has(x) && !!seen.add(x))
    .slice(0, 12);
}

export function Watch() {
  const params = route.useParams();
  const term = () => byId[params().id];
  useTitle(() => term()?.name ?? "");
  return (
    <Show when={term()} keyed>
      {(t: Term) => <WatchPage term={t} />}
    </Show>
  );
}

function WatchPage(props: { term: Term }) {
  const [codeOpen, setCodeOpen] = createSignal(false);
  const [shared, setShared] = createSignal("");
  const area = () => areaById[props.term.area]!;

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

  return (
    <div class="watch">
      <div class="watch-main">
        <Player term={props.term} />
        <h1 class="watch-title">{props.term.name}</h1>
        <div class="watch-row">
          <Link to="/" search={{ area: props.term.area }} class="channel">
            <AreaAvatar area={props.term.area} size={40} />
            <span>
              <span class="channel-name">{area().name}</span>
              <span class="channel-count">{inArea(props.term.area).length} words</span>
            </span>
          </Link>
          <span class="copy">
            <button type="button" class="button secondary" onClick={share}>
              Share
            </button>
            <span class="tip" role="status">
              {shared()}
            </span>
          </span>
        </div>

        <section class="description" aria-label="Description">
          <Show when={props.term.aka?.length}>
            <p class="aka">Also called {props.term.aka!.join(", ")}</p>
          </Show>
          <p class="short">{props.term.short}</p>
          <p>{props.term.body}</p>
          <Show when={props.term.related?.length}>
            <p class="related">
              Related:{" "}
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
        </section>

        <details class="code-section" onToggle={(e) => setCodeOpen(e.currentTarget.open)}>
          <summary>Show the code for this demo</summary>
          <Show when={codeOpen()}>
            <CodeView demo={demoOf(props.term)} />
          </Show>
        </details>

        <Comments thread={`watch/${props.term.id}`} title={props.term.name} />
      </div>

      <aside class="watch-side" aria-labelledby="up-next">
        <h2 id="up-next">Up next</h2>
        <ul class="list compact">
          <For each={upNext(props.term)}>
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
