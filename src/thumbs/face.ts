// The monkey in close-up, with round ears, a curled forelock, and a teal neckerchief.
import { PALS, canvasOf, ctxOf, type Img, type Pal } from "../engine/engine";

const BODY = [
  ".............kkk........",
  "...........kkyyyk.......",
  "..........kyykkwk.......",
  ".......kkkyyykkyk.......",
  ".....kkyyyyyyyyyykk.....",
  "....kyyywwwwyywwwwyk....",
  ".kkkyyywwwwwwwwwwwyykkk.",
  "kywkyywwwwwwwwwwwwwykyyk",
  "kwwkywwwwwwwwwwwwwwykwyk",
  "kywkywwwwwwwwwwwwwwykwyk",
  "kyykywwwwwwwwwwwwwwykyyk",
  ".kkkywwwwwwwwwwwwwwykkk.",
  "...kywwwwwwwwwwwwwwwyk..",
  "...kywwwwwwwwwwwwwwwyk..",
  "...kywwwwwwwwwwwwwwwyk..",
  "....kwwwwwwwwwwwwwwwk...",
  "....kywwwwwwwwwwwwwyk...",
  ".....kywwwwwwwwwwwyk....",
  "......kywwwwwwwwwyk.....",
  "....pppkyyyyyyyykk......",
  "...ppp..kppppppk........",
  "..pp.....kppppk.........",
];
const FACE_W = 24;
const FACE_H = BODY.length;

type Eye = "open" | "wide" | "half" | "dot" | "happy" | "shut" | "dizzy";
type Brow = "none" | "high" | "angry" | "worried" | "skew";
type Mouth = "none" | "gasp" | "grin" | "smile" | "smirk" | "flat" | "frown" | "wavy" | "teeth" | "oh";
export type Mood = {
  eyes: Eye;
  /** where the pupils point: -1, 0 or 1 on each axis */
  look?: readonly [number, number];
  brows?: Brow;
  mouth?: Mouth;
  blush?: boolean;
};

export const MOODS = {
  plain: { eyes: "open", mouth: "smile" },
  shocked: { eyes: "wide", brows: "high", mouth: "gasp" },
  amazed: { eyes: "open", brows: "high", mouth: "grin", blush: true },
  smug: { eyes: "half", brows: "skew", mouth: "smirk" },
  doubtful: { eyes: "half", brows: "skew", mouth: "flat" },
  nervous: { eyes: "wide", brows: "worried", mouth: "teeth" },
  happy: { eyes: "happy", mouth: "grin", blush: true },
  dizzy: { eyes: "dizzy", mouth: "wavy" },
  angry: { eyes: "open", brows: "angry", mouth: "frown" },
  curious: { eyes: "open", brows: "skew", mouth: "oh" },
  deadpan: { eyes: "dot", mouth: "flat" },
  ouch: { eyes: "shut", brows: "worried", mouth: "teeth" },
} satisfies Record<string, Mood>;
export type MoodName = keyof typeof MOODS;

// Eyes are 5 × 6, drawn for the left eye and mirrored for the right. "." leaves the fur alone.
const EYES: Record<Eye, string[]> = {
  open: [".www.", "wwwww", "wwwww", "wwwww", "wwwww", ".www."],
  wide: [".www.", "wwwww", "wwwww", "wwwww", "wwwww", ".www."],
  half: [".....", "kkkkk", "wwwww", "wwwww", ".www.", "....."],
  dot: [".....", ".....", ".kk..", ".kk..", ".kk..", "....."],
  happy: [".....", ".kkk.", "kkkkk", "kk.kk", "k...k", "....."],
  shut: ["kk...", ".kkk.", "...kk", "...kk", ".kkk.", "kk..."],
  dizzy: ["k...k", ".k.k.", "..k..", ".k.k.", "k...k", "....."],
};
const BROWS: Record<Brow, [left: number[], right: number[]]> = {
  none: [[], []],
  // each number is how far above the eye that column of the brow sits
  high: [
    [2, 3, 3, 3, 2],
    [2, 3, 3, 3, 2],
  ],
  angry: [
    [3, 3, 2, 2, 1],
    [1, 2, 2, 3, 3],
  ],
  worried: [
    [1, 2, 2, 3, 3],
    [3, 3, 2, 2, 1],
  ],
  skew: [
    [1, 1, 1, 1, 1],
    [3, 3, 3, 3, 2],
  ],
};
const MOUTHS: Record<Mouth, string[]> = {
  none: [],
  gasp: ["..kkkk..", ".kkkkkk.", ".kkkkkk.", ".kkppkk."],
  oh: ["...kk...", "..kkkk..", "...kk..."],
  grin: ["kwwwwwwk", ".kwwwwk.", "..kkkk.."],
  smile: [".k....k.", "..kkkk.."],
  smirk: ["......k.", "..kkkk.."],
  flat: ["........", "..kkkk.."],
  frown: ["..kkkk..", ".k....k."],
  wavy: [".kk..kk.", "k..kk..k"],
  teeth: [".kkkkkk.", ".kwwwwk.", ".kkkkkk."],
};

const baked = new Map<string, Img>();
/** The 24 × 22 close-up monkey wearing a mood, in any palette. */
export function face(
  mood: MoodName | Mood = "plain",
  pal: Pal = "base",
  look?: readonly [number, number],
): Img {
  const m: Mood = typeof mood === "string" ? MOODS[mood] : mood;
  const gaze = look ?? m.look ?? [0, 0];
  const key = JSON.stringify([m, pal, gaze]);
  const hit = baked.get(key);
  if (hit) return hit;
  const cv = canvasOf(FACE_W, FACE_H);
  const x = ctxOf(cv);
  const p: Record<string, string> = { ...PALS[pal], e: pal === "shade" ? PALS.shade.k : "#fff" };
  const dot = (ch: string, i: number, j: number) => {
    if (ch === ".") return;
    x.fillStyle = p[ch];
    x.fillRect(i, j, 1, 1);
  };
  BODY.forEach((row, j) => [...row].forEach((ch, i) => dot(ch, i, j)));

  const EY = 8;
  for (const side of [0, 1]) {
    const ex = side ? 15 : 4;
    const at = (i: number) => ex + (side ? 4 - i : i);
    EYES[m.eyes].forEach((row, j) => [...row].forEach((ch, i) => dot(ch === "w" ? "e" : ch, at(i), EY + j)));
    if (m.eyes === "open" || m.eyes === "wide" || m.eyes === "half") {
      const big = m.eyes === "open";
      const w = big ? 3 : 2;
      const h = m.eyes === "half" ? 2 : w;
      // pupils lean toward the nose when looking straight ahead
      const cx = gaze[0] ? (gaze[0] > 0 ? 5 - w : 0) : big ? 1 : side ? 1 : 2;
      const cy = m.eyes === "half" ? 2 : Math.min(6 - h, Math.max(0, 2 + gaze[1] * (big ? 1 : 2)));
      x.fillStyle = p.k;
      x.fillRect(ex + cx, EY + cy, w, h);
      if (big) dot("e", ex + cx, EY + cy);
    }
    BROWS[m.brows ?? "none"][side].forEach((up, i) => dot("k", ex + i, EY - up));
  }
  // nose, cheeks, mouth
  x.fillStyle = p.y;
  x.fillRect(10, 14, 1, 1);
  x.fillRect(13, 14, 1, 1);
  if (m.blush) {
    x.fillRect(4, 14, 2, 1);
    x.fillRect(18, 14, 2, 1);
  }
  MOUTHS[m.mouth ?? "none"].forEach((row, j) => [...row].forEach((ch, i) => dot(ch, 8 + i, 15 + j)));
  baked.set(key, cv);
  return cv;
}
