// Every word's still thumbnail, by word id.
import type { Term } from "../../data/terms";
import { FIELD, fill, host, rays } from "../kit";
import type { Still } from "../still";
import { camera } from "./camera";
import { collision } from "./collision";
import { light } from "./light";
import { look } from "./look";
import { motion } from "./motion";
import { shadows } from "./shadows";
import { sprites } from "./sprites";
import { tilesArea } from "./tiles";

const STILLS: Record<string, Still | undefined> = {
  ...sprites,
  ...tilesArea,
  ...shadows,
  ...light,
  ...camera,
  ...motion,
  ...collision,
  ...look,
};

const spare = new Map<string, Still>();
/** The poster for a word. A word nobody has drawn one for yet gets a plain one in its area's colours. */
export function stillOf(term: Term): Still {
  const drawn = STILLS[term.id];
  if (drawn) return drawn;
  let s = spare.get(term.area);
  if (!s) {
    const [base, lift] = FIELD[term.area];
    s = {
      hooks: [{ t: "WHAT'S\n^THIS?", x: 5, y: 8, s: 14 }],
      art(c) {
        fill(c, base);
        rays(c, 222, 96, lift, 14);
        host(c, "curious", 162, 36, 5, { look: [-1, 0] });
      },
    };
    spare.set(term.area, s);
  }
  return s;
}
