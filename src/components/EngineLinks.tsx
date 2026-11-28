import { For, Show } from "solid-js";
import { ENGINES, type DocLink } from "../data/engines";
import { ExternalIcon } from "./Icons";

function Engine(props: { name: string; links?: DocLink[] }) {
  return (
    <Show when={props.links?.length}>
      <div class="engine">
        <h3>In {props.name}</h3>
        <ul>
          <For each={props.links}>
            {([label, url]) => (
              <li>
                <a href={url} rel="noopener">
                  <code>{label}</code>
                  <ExternalIcon />
                </a>
              </li>
            )}
          </For>
        </ul>
      </div>
    </Show>
  );
}

/** Where this word lives in Godot and Unity. */
export function EngineLinks(props: { id: string }) {
  const docs = () => ENGINES[props.id] ?? {};
  return (
    <div class="engines">
      <Show when={docs().note}>{(note) => <p class="engine-note">{note()}</p>}</Show>
      <div class="engine-cols">
        <Engine name="Godot" links={docs().godot} />
        <Engine name="Unity" links={docs().unity} />
      </div>
    </div>
  );
}
