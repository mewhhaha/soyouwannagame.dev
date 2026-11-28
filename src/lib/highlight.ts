import type { HighlighterCore } from "shiki/core";

let highlighter: Promise<HighlighterCore> | undefined;

function load() {
  return (highlighter ??= Promise.all([
    import("shiki/core"),
    import("shiki/engine/javascript"),
    import("@shikijs/langs/typescript"),
    import("@shikijs/themes/github-light"),
    import("@shikijs/themes/github-dark-default"),
  ]).then(([core, engine, ts, light, dark]) =>
    core.createHighlighterCore({
      themes: [light.default, dark.default],
      langs: [ts.default],
      engine: engine.createJavaScriptRegexEngine(),
    }),
  ));
}

/** Highlight TypeScript as HTML carrying both light and dark colours as CSS variables. */
export async function highlight(code: string): Promise<string> {
  const h = await load();
  return h.codeToHtml(code, {
    lang: "typescript",
    themes: { light: "github-light", dark: "github-dark-default" },
    defaultColor: false,
  });
}
