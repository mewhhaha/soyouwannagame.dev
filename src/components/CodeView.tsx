import { MATERIALS } from "../data/materials";
import { WAYFARER } from "../data/wayfarer";
import { playlistById } from "../data/playlists";
import { createMemo, createSignal, Loading, Show } from "solid-js";
import { loadSource, sourceFile } from "../lib/demoSource";
import { highlight } from "../lib/highlight";
import { blob, REPO } from "../lib/site";
import { CheckIcon, CopyIcon, ExternalIcon } from "./Icons";

/** The exact file that draws the demo, highlighted, with a copy button. */
export function CodeView(props: { demo: string; initialHtml?: string }) {
  const html = createMemo(() => {
    if (props.initialHtml !== undefined) return props.initialHtml;
    return loadSource(props.demo).then(highlight);
  });
  const [copied, setCopied] = createSignal<"" | "Copied" | "Copy failed">("");
  let timer = 0;

  const copy = async () => {
    clearTimeout(timer);
    setCopied("");
    try {
      await navigator.clipboard.writeText(await loadSource(props.demo));
      setCopied("Copied");
    } catch {
      setCopied("Copy failed");
    }
    timer = window.setTimeout(() => setCopied(""), 2000);
  };

  return (
    <div class="code">
      <div class="code-bar">
        <span class="code-file">{sourceFile(props.demo)}</span>
        <span class="copy">
          <button
            type="button"
            class="icon-button"
            aria-label="Copy the demo code"
            data-copied={copied() === "Copied" ? "" : undefined}
            onClick={copy}
          >
            {copied() === "Copied" ? <CheckIcon /> : <CopyIcon />}
          </button>
          <span class="tip" role="status">
            {copied()}
          </span>
        </span>
      </div>
      <Show
        when={props.initialHtml !== undefined}
        fallback={
          <Loading fallback={<pre class="code-wait">Loading code…</pre>}>
            <div class="code-body" innerHTML={html()} />
          </Loading>
        }
      >
        <div class="code-body" innerHTML={props.initialHtml!} />
      </Show>
      <p class="code-note">
        {["river-life", "water-flow", "dynamic-river-flow", "flow-maps"].includes(props.demo) && (
          <>
            <a href={blob("src/demos/brook.goose")}>3D river renderer</a> ·{" "}
            <a href={blob("scripts/brook.py")}>Scenery and models</a> ·{" "}
          </>
        )}
        {props.demo === "painted-isometric" && (
          <>
            <a href={blob("public/art/bg/quayside.webp")}>Painting</a> ·{" "}
            <a href={blob("scripts/quayside.py")}>Surface map</a> ·{" "}
            <a href={blob("art-source/quay/Porter.blend")}>Porter in Blender</a> ·{" "}
            <a href={blob("scripts/lamplighter.py")}>Model and exporter</a> ·{" "}
          </>
        )}
        {props.demo === "dissolve" && (
          <>
            <a href={blob("art-source/morrow/Courier.blend")}>Blender scene</a> ·{" "}
            <a href={blob("scripts/morrow.py")}>Model, animation and exporter</a> ·{" "}
          </>
        )}
        {props.demo === "anime-3d" && (
          <>
            <a href={blob("art-source/yura/Yura.blend")}>Blender scene</a> ·{" "}
            <a href={blob("scripts/yura.py")}>Model and animation</a> ·{" "}
            <a href={blob("scripts/yura_mesh.py")}>Mesh exporter</a> ·{" "}
          </>
        )}
        {[
          "drift-boost",
          "tire-grip",
          "arcade-drift",
          "ghost-replay",
          "rubber-banding",
          "landing-shadow",
        ].includes(props.demo) && (
          <>
            <a href={blob("src/demos/diorama.goose")}>3D renderer</a> ·{" "}
          </>
        )}
        {props.demo === "dramatic-lighting" && (
          <>
            <a href={blob("art-source/sluice/ThirdShift.blend")}>Blender scene</a> ·{" "}
            <a href={blob("scripts/sluice.py")}>Hall and walk cycle</a> ·{" "}
          </>
        )}
        {["pixelated-3d", "crt-phosphors"].includes(props.demo) && (
          <>
            <a href={blob("src/demos/sunspire.goose")}>Courier renderer</a> ·{" "}
            <a href={blob("art-source/sunspire/Bracken.blend")}>Blender rig</a> ·{" "}
            <a href={blob("scripts/sunspire.py")}>Model and animation</a> ·{" "}
          </>
        )}
        {props.demo === "crt-phosphors" && (
          <>
            <a href={blob("src/demos/moonvale.goose")}>Waterfall and dithering</a> ·{" "}
          </>
        )}
        {["hit-stop", "hitbox", "smear-frames", "sword-trail"].includes(props.demo) && (
          <>
            <a href={blob("src/demos/sparring.goose")}>Fighter animation</a> ·{" "}
          </>
        )}
        {MATERIALS.includes(props.demo) && (
          <>
            <a href={blob("src/demos/tabletop.goose")}>Table, light and shadows</a> ·{" "}
          </>
        )}
        {playlistById.get("fifty-from-games")?.lessons.includes(props.demo) && (
          <>
            <a href={blob("src/demos/playset.goose")}>Shared props, people and labels</a> ·{" "}
            <a href={blob("src/engine/miniatures.ts")}>3D meshes and lighting</a> ·{" "}
          </>
        )}
        {WAYFARER.includes(props.demo) && (
          <>
            <a href={blob("src/demos/wayfarer.goose")}>Hero and cameras</a> ·{" "}
            <a href={blob("src/engine/miniatures.ts")}>3D meshes and lighting</a> ·{" "}
          </>
        )}
        {(props.demo === "sim-needs" || playlistById.get("niche-games")?.lessons.includes(props.demo)) && (
          <>
            <a href={blob("src/engine/miniatures.ts")}>3D meshes and lighting</a> ·{" "}
          </>
        )}
        <a href={blob("src/demos/stage.goose")}>Stage drawing helpers</a> ·{" "}
        <a href={`${REPO}/tree/main/src/demos`}>
          All demos on GitHub <ExternalIcon />
        </a>
      </p>
    </div>
  );
}
