import type { HighlighterCore } from "shiki/core";

let highlighter: Promise<HighlighterCore> | undefined;

function load() {
  return (highlighter ??= Promise.all([
    import("shiki/core"),
    import("shiki/engine/javascript"),
    import("@shikijs/themes/github-light"),
    import("@shikijs/themes/github-dark-default"),
  ]).then(([core, engine, light, dark]) =>
    core.createHighlighterCore({
      themes: [light.default, dark.default],
      langs: [
        {
          name: "goose",
          scopeName: "source.goose",
          repository: {},
          patterns: [
            { match: "//.*$", name: "comment.line.double-slash.goose" },
            { begin: '"', end: '"', name: "string.quoted.double.goose" },
            {
              match:
                "\\b(?:fn|export|extern|import|namespace|let|var|const|for|in|while|if|else|match|return|break|continue|struct|as)\\b",
              name: "keyword.control.goose",
            },
            { match: "\\b(?:f32|f64|i32|i64|u8|bool)\\b", name: "storage.type.goose" },
            { match: "\\b(?:true|false|[0-9]+(?:\\.[0-9]+)?)\\b", name: "constant.numeric.goose" },
            { match: "[A-Za-z_][A-Za-z_0-9]*(?=\\s*\\()", name: "entity.name.function.goose" },
          ],
        },
      ],
      engine: engine.createJavaScriptRegexEngine(),
    }),
  ));
}

/** Highlight Goose as HTML carrying both light and dark colours as CSS variables. */
export async function highlight(code: string): Promise<string> {
  const h = await load();
  return h.codeToHtml(code, {
    lang: "goose",
    themes: { light: "github-light", dark: "github-dark-default" },
    defaultColor: false,
  });
}
