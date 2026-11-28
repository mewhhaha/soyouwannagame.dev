import { C, critter, tile, type Pt, type TileKind } from "../../engine/engine";
import {
  FIELD,
  INK,
  PAPER,
  TH,
  TW,
  arrow,
  art,
  card,
  digits,
  disc,
  fill,
  frame,
  halftone,
  host,
  oval,
  rays,
  seam,
  shape,
  side,
  sticker,
  stroke,
  tiles,
  treeArt,
} from "../kit";
import type { Still } from "../still";

const [BASE, LIFT, DEEP] = FIELD.tiles;
const SKY = "#5d6fd6";
const KINDS: (TileKind | null)[] = [null, "grass", "dirt", "stone", "water"];

export const tilesArea: Record<string, Still> = {
  tile: {
    hooks: [{ t: "IT'S ALL ^SQUARES", x: 5, y: 6, s: 10.5 }],
    art(c) {
      fill(c, BASE);
      rays(c, 254, 74, LIFT, 14);
      const Y = 120;
      tiles(c, "grass", 0, Y, 10, 4);
      tiles(c, "dirt", 0, Y + 32, 10, 4);
      for (let i = 1; i < 10; i++) fill(c, "rgba(14,15,38,.5)", i * 32 - 1, Y, 2, TH - Y);
      fill(c, "rgba(14,15,38,.5)", 0, Y + 31, TW, 2);
      fill(c, INK, 0, Y - 3, TW, 3);
      fill(c, INK, 192, Y, 32, 32);
      stroke(
        c,
        [
          [194, Y],
          [234, 112],
        ],
        PAPER,
        3,
        [2, 7],
        0,
      );
      stroke(
        c,
        [
          [222, Y],
          [302, 112],
        ],
        PAPER,
        3,
        [2, 7],
        0,
      );
      sticker(c, tile("grass"), 228, 44, { s: 9, rot: 0.09, edge: 4 });
      host(c, "curious", 30, 54, 3, { look: [1, 0] });
    },
  },
  tileset: {
    hooks: [{ t: "ONLY 4\n^TILES?!", x: 5, y: 7, s: 12.5 }],
    art(c) {
      fill(c, BASE);
      halftone(c, LIFT, 0, TH, 300);
      (["grass", "dirt", "stone", "water"] as TileKind[]).forEach((k, i) =>
        sticker(c, tile(k), 16 + i * 75, 96 + (i % 2) * 8, { s: 7, rot: (i - 1.5) * 0.07, edge: 4 }),
      );
      host(c, "shocked", 226, 8, 3, { look: [-1, 1] });
    },
  },
  tilemap: {
    hooks: [{ t: "IT'S JUST\n^NUMBERS", x: 5, y: 6, s: 12 }],
    art(c) {
      fill(c, BASE);
      rays(c, 60, 40, LIFT, 14);
      const rows = ["00011000330", "11122144111", "22222244222"],
        S = 30,
        Y = TH - 3 * S,
        INKS = ["#5a5f8a", C.moss, "#f0a070", "#c9cdea", C.sky];
      const each = (fn: (n: number, x: number, y: number) => void) =>
        rows.forEach((row, j) => [...row].forEach((ch, i) => fn(Number(ch), i * S, Y + j * S)));
      fill(c, "#16173a", 0, Y, TW, TH - Y);
      each((n, x, y) => {
        fill(c, "#22244d", x + 2, y + 2, S - 4, S - 4);
        digits(c, String(n), x + 9, y + 5, 4, INKS[n]);
      });
      side(c, "right", 166, 18, () => {
        fill(c, SKY, 0, Y, TW, TH - Y);
        c.imageSmoothingEnabled = false;
        each((n, x, y) => {
          const k = KINDS[n];
          if (k) c.drawImage(tile(k), x, y, S, S);
        });
      });
      fill(c, INK, 0, Y - 3, TW, 3);
      c.save();
      c.beginPath();
      c.rect(0, Y, TW, TH - Y);
      c.clip();
      seam(c, 166, 18, 4);
      c.restore();
      host(c, "shocked", 234, 12, 3, { look: [-1, 1] });
    },
  },
  autotile: {
    hooks: [{ t: "IT PICKS\n^THE EDGES", x: 5, y: 6, s: 12 }],
    art(c) {
      fill(c, BASE);
      rays(c, 250, 110, LIFT, 14);
      const hs = [2, 2, 3, 3, 2, 2, 3, 4, 4, 3, 2, 3, 3, 2],
        S = 3,
        T = 8 * S;
      c.imageSmoothingEnabled = false;
      hs.forEach((h, i) => {
        const top = TH - h * T;
        fill(c, INK, i * T - 3, top - 3, T + 6, h * T + 3);
      });
      hs.forEach((h, i) => {
        for (let j = 0; j < h; j++)
          c.drawImage(tile(i >= 6 && j === h - 1 ? "grass" : "dirt"), i * T, TH - (j + 1) * T, T, T);
      });
      arrow(c, [176, 44], [196, 78], { bend: -0.3 });
      host(c, "smug", 236, 6, 3, { look: [-1, 1] });
    },
  },
  parallax: {
    hooks: [{ t: "FAKE\n^DEPTH", x: 5, y: 8, s: 13, r: -4 }],
    art(c) {
      fill(c, BASE);
      rays(c, 210, 90, LIFT, 14);
      const W = 148,
        H = 84;
      const sheet = (x: number, y: number, fn: () => void) => {
        fill(c, "rgba(14,15,38,.35)", x + 5, y + 6, W, H);
        c.save();
        c.beginPath();
        c.rect(x, y, W, H);
        c.clip();
        c.translate(x, y);
        fn();
        c.restore();
        frame(c, x, y, W, H, PAPER, 3);
      };
      sheet(170, 10, () => {
        fill(c, "#353a85", 0, 0, W, H);
        for (const [mx, top] of [
          [20, 30],
          [84, 16],
          [140, 36],
        ])
          shape(
            c,
            [
              [mx - 56, H],
              [mx, top],
              [mx + 56, H],
            ],
            "#5a62c4",
          );
        disc(c, 128, 20, 9, "#fff6c9", 0);
      });
      sheet(150, 40, () => {
        fill(c, "rgba(255,255,255,.16)", 0, 0, W, H);
        for (const [hx, r] of [
          [20, 50],
          [88, 62],
          [150, 44],
        ])
          oval(c, hx, H + 12, r, r * 0.75, "#7b86f0");
      });
      sheet(130, 70, () => {
        fill(c, "rgba(255,255,255,.16)", 0, 0, W, H);
        tiles(c, "grass", 0, H - 24, 7, 3);
        art(c, treeArt(), 14, H - 24 - 51, { s: 3 });
        art(c, treeArt(), 112, H - 24 - 68, { s: 4 });
        art(c, critter(1), 62, H - 24 - 36, { s: 3 });
      });
    },
  },
  "y-sort": {
    hooks: [{ t: "WHO'S\n^IN FRONT?", x: 5, y: 7, s: 12 }],
    art(c) {
      fill(c, BASE);
      halftone(c, LIFT, TW, TH, 320);
      for (let i = 0; i < 26; i++) fill(c, DEEP, (i * 67) % TW, 96 + ((i * 41) % 84), 7, 3);
      oval(c, 214, 174, 46, 7, "rgba(14,15,38,.4)");
      host(c, "doubtful", 166, 90, 4, { look: [1, 0] });
      oval(c, 266, 172, 42, 8, "rgba(14,15,38,.4)");
      sticker(c, treeArt(), 228, 52, { s: 7, edge: 3 });
    },
  },
  "draw-order": {
    hooks: [{ t: "LAST ONE\n^WINS", x: 5, y: 7, s: 13 }],
    art(c) {
      fill(c, BASE);
      rays(c, 236, 70, LIFT, 14);
      [C.sky, "#ff7aa8", C.sun].forEach((col, i) => {
        const x = 160 + i * 28,
          y = 76 - i * 26;
        card(c, x, y, 98, 76, col, 3, 6);
        disc(c, x + 20, y + 20, 12, INK, 0);
        digits(c, String(i + 1), x + 14, y + 10, 4, PAPER);
      });
      host(c, "smug", 22, 102, 3, { look: [1, 0] });
    },
  },
  isometric: {
    hooks: [{ t: "SECRETLY\n^A GRID", x: 5, y: 7, s: 12 }],
    art(c) {
      fill(c, BASE);
      halftone(c, LIFT, TW, 0, 300);
      const tw = 44,
        th = 22,
        ox = 214,
        oy = 34,
        N = 5,
        D = 12;
      const at = (i: number, j: number): Pt => [ox + ((i - j) * tw) / 2, oy + ((i + j) * th) / 2];
      const diamond = (x: number, y: number): Pt[] => [
        [x, y],
        [x + tw / 2, y + th / 2],
        [x, y + th],
        [x - tw / 2, y + th / 2],
      ];
      const [lx, ly] = at(0, N),
        [bx, by] = at(N, N),
        [rx, ry] = at(N, 0);
      // the slab the board sits on
      shape(
        c,
        [
          [ox, oy],
          [rx, ry],
          [rx, ry + D],
          [bx, by + D],
          [lx, ly + D],
          [lx, ly],
        ],
        INK,
        4,
      );
      shape(
        c,
        [
          [lx, ly],
          [bx, by],
          [bx, by + D],
          [lx, ly + D],
        ],
        "#0f7a52",
      );
      shape(
        c,
        [
          [bx, by],
          [rx, ry],
          [rx, ry + D],
          [bx, by + D],
        ],
        "#0b5c3e",
      );
      const cube = (i: number, j: number, h: number) => {
        const [x, y] = at(i, j);
        shape(
          c,
          [
            [x - tw / 2, y + th / 2 - h],
            [x, y + th - h],
            [x, y + th],
            [x - tw / 2, y + th / 2],
          ],
          C.stone2,
        );
        shape(
          c,
          [
            [x + tw / 2, y + th / 2 - h],
            [x, y + th - h],
            [x, y + th],
            [x + tw / 2, y + th / 2],
          ],
          "#55597f",
        );
        shape(c, diamond(x, y - h), "#b9bedb");
      };
      for (let j = 0; j < N; j++)
        for (let i = 0; i < N; i++) {
          const [x, y] = at(i, j),
            here = i === 1 && j === 3;
          shape(c, diamond(x, y), here ? C.mag : (i + j) % 2 ? C.moss : C.leaf);
          if (i === 3 && j === 1) cube(i, j, 22);
          if (here) sticker(c, critter(0), x - 18, y + th / 2 - 34, { s: 3, edge: 2, drop: 0 });
        }
    },
  },
};
