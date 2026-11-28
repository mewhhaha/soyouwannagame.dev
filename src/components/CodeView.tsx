import { createMemo, createSignal, Loading } from "solid-js";
import { blob, REPO } from "../lib/site";
import { helperFiles, loadSource, sourceFile } from "../demos";
import { highlight } from "../lib/highlight";
import { CheckIcon, CopyIcon, ExternalIcon } from "./Icons";

/** The exact file that draws the demo, highlighted, with a copy button. */
export function CodeView(props: { demo: string }) {
  const source = createMemo(() => loadSource(props.demo));
  const html = createMemo(() => highlight(source()));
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
      <Loading fallback={<pre class="code-wait">Loading code…</pre>}>
        <div class="code-body" innerHTML={html()} />
      </Loading>
      <p class="code-note">
        Helpers like <code>rect</code>, <code>spr</code> and <code>hero</code> live in{" "}
        {helperFiles.map((f, i) => (
          <>
            {i > 0 && " and "}
            <a href={blob(f)}>{f.replace("src/engine/", "")}</a>
          </>
        ))}
        .{" "}
        <a href={`${REPO}/tree/main/src/demos`}>
          All demos on GitHub <ExternalIcon />
        </a>
      </p>
    </div>
  );
}
