// Write route-specific titles and descriptions for deep links and link previews.
import fs from "node:fs";
import path from "node:path";
import { AREAS, TERMS, areaById } from "../src/data/terms.ts";

import { PLAYLISTS } from "../src/data/playlists.ts";

const DIST = process.argv[2];
const SITE = "So you wanna gamedev";
const ORIGIN = "https://soyouwannagame.dev";
const shell = fs.readFileSync(path.join(DIST, "index.html"), "utf8");
const esc = (s) =>
  s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);

function page(route, title, description, term) {
  const full = title ? `${title} | ${SITE}` : `${SITE}: game dev words you can see`;
  const html = shell
    .replace(/<title>.*?<\/title>/, `<title>${esc(full)}</title>`)
    .replace(/(<meta name="description" content=")[^"]*/, `$1${esc(description)}`)
    .replace(/(<meta property="og:title" content=")[^"]*/, `$1${esc(title || SITE)}`)
    .replace(/(<meta property="og:description" content=")[^"]*/, `$1${esc(description)}`)
    .replace(
      "</head>",
      term
        ? `<meta name="author" content="${esc(areaById[term.area].guide)}" />\n    <meta property="og:image" content="${ORIGIN}/covers/${term.id}.webp" />\n  </head>`
        : "</head>",
    )
    .replace("</head>", `    <link rel="canonical" href="${ORIGIN}${route}" />\n  </head>`);
  const file = path.join(DIST, route, "index.html");
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, html);
  return route;
}

const routes = [
  page(
    "/",
    "",
    "Game dev words you can see. Ask what a word means and watch it work, with the code behind every demo and links to Godot and Unity.",
  ),
  page("/results/", "Search", "Search game dev words."),
  page("/playlists/", "Playlists", "Browse lessons by game, rendering technique or technology era."),
  ...PLAYLISTS.map((p) => page(`/playlist/${p.id}/`, p.name, p.description)),
  ...TERMS.map((t) => page(`/watch/${t.id}/`, t.name, t.short, t)),
];
fs.copyFileSync(path.join(DIST, "index.html"), path.join(DIST, "404.html"));
fs.writeFileSync(
  path.join(DIST, "sitemap.xml"),
  `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${routes
    .filter((r) => r !== "/results/")
    .map((r) => `  <url><loc>${ORIGIN}${r}</loc></url>`)
    .join("\n")}\n</urlset>\n`,
);
console.log(`prerendered ${routes.length} pages for ${AREAS.length} areas`);
