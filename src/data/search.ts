import { PLAYLISTS, playlistsFor } from "./playlists";
import { AREAS, TERMS, type Area, type Term } from "./terms";

const areaOf = (t: Term): Area => AREAS.find((a) => a.id === t.area)!;
/* ---------- search ---------- */
const STOP = new Set(
  "a an the is are was be there what whats which who how do does did i my me you your it its of in on to for and or with can about why when where make made mean means kind kinds type types sort sorts different game games 2d thing things get got like so some any".split(
    " ",
  ),
);
const stem = (w: string) => (w.length > 3 && w.endsWith("s") && !w.endsWith("ss") ? w.slice(0, -1) : w);
export const words = (str: string) =>
  str
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[’']/g, "")
    .split(/[^a-z0-9.]+/)
    .filter(Boolean)
    .map(stem);

const INDEX = TERMS.map((t) => ({
  t,
  fields: <[string[], number][]>[
    [words(t.name), 10],
    [(t.aka || []).flatMap((a) => words(a)), 8],
    [words(t.kw || ""), 5],
    [playlistsFor(t.id).flatMap((p) => words(p.name)), 5],
    [words(areaOf(t).name + " " + areaOf(t).kw), 2],
    [words(areaOf(t).guide), 4],
    [words(t.short), 1.5],
  ],
  names: [t.name, ...(t.aka || [])].map((n) => words(n).join(" ")),
}));

/** Rank every word against a free-text question. Best match first. */
export function search(query: string): Term[] {
  const all = words(query);
  const q = all.filter((w) => !STOP.has(w));
  const tokens = q.length ? q : all;
  if (!tokens.length) return [];
  const phrase = tokens.join(" ");
  const curated = new Map<string, number>();
  for (const list of searchPlaylists(query)) {
    list.lessons.forEach((id, index) => curated.set(id, Math.max(curated.get(id) ?? 0, 4 / (index + 1))));
  }
  const out: { t: Term; score: number }[] = [];
  for (const { t, fields, names } of INDEX) {
    let score = 0,
      matched = 0;
    for (const tok of tokens) {
      let best = 0;
      for (const [ws, weight] of fields)
        for (const w of ws) {
          if (w === tok) best = Math.max(best, weight);
          else if (tok.length >= 2 && w.startsWith(tok)) best = Math.max(best, weight * 0.6);
          else if (tok.length >= 4 && tok.startsWith(w) && w.length >= 4) best = Math.max(best, weight * 0.4);
        }
      if (best) matched++;
      score += best;
    }
    score = (score * matched) / tokens.length + (curated.get(t.id) ?? 0);
    if (!score) continue;
    if (names[0] === phrase) score += 30;
    else if (names.includes(phrase)) score += 20;
    else if (names.some((n) => n.startsWith(phrase))) score += 6;
    if (t.kids) score += 0.5; // prefer the head word of a family on ties
    out.push({ t, score });
  }
  return out.sort((a, b) => b.score - a.score).map((r) => r.t);
}

/** Match each word within the same title or alias to keep console generations distinct. */
export function searchPlaylists(query: string) {
  const tokens = words(query).filter((w) => !STOP.has(w) && w !== "playlist");
  if (!tokens.length) return words(query).includes("playlist") ? PLAYLISTS : [];
  return PLAYLISTS.map((playlist) => {
    const score = Math.max(
      0,
      ...[playlist.name, ...playlist.aliases].map((name) => {
        const parts = words(name);
        if (!tokens.every((tok) => parts.some((part) => part.startsWith(tok)))) return 0;
        return parts.join(" ") === tokens.join(" ") ? 3 : tokens.every((tok) => parts.includes(tok)) ? 2 : 1;
      }),
    );
    return { playlist, score };
  })
    .filter((p) => p.score > 0)
    .sort((a, b) => b.score - a.score)
    .map((p) => p.playlist);
}
