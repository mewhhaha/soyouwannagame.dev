// The trailer for every word: six to ten seconds that show the idea, with captions.
// Captions are cut into short cues so each fits on one line of a card.
import { clamp, ease, lerp, type Pt } from "../engine/engine";
import { FULL, orbit, path, type Shot, type Trailer } from "./trailer";

const percent = (v: number) => `${Math.round(v * 20) * 5}%`;
/** A shot that slides the alpha control from a to b and rests there, with the value in the corner tag. */
const fade = (a: number, b: number, d: number, say: string): Shot => {
  const at = (u: number) => lerp(a, b, ease.inOut(clamp(u / 0.6)));
  return { d, vary: (u) => ({ alpha: at(u) }), tag: (u) => `Alpha ${percent(at(u))}`, say };
};
const tOf = (_u: number, p: Pt) => `t = ${clamp((p[0] - 24) / 112).toFixed(1)}`;

export const TRAILERS: Record<string, Trailer> = {
  "pre-rendered-sprites": {
    cursor: false,
    shots: [
      { d: 6, at: 0, set: { fps: 16 }, tag: "16 poses / sec", say: "One camera captures the whole turn." },
      { d: 6, at: 0, set: { fps: 4 }, tag: "4 poses / sec", say: "Fewer poses, same six-second dance." },
    ],
  },
  "vision-cone": {
    shots: [
      {
        d: 3,
        at: 0,
        set: { width: 82, occlusion: false },
        point: () => [127, 52],
        tag: "Open cone",
        say: "The patrol is visible behind the cabinet.",
      },
      {
        d: 3,
        at: 0,
        set: { width: 82, occlusion: true },
        point: () => [127, 52],
        tag: "Solid cover",
        say: "Watch the patrol emerge past the cabinet’s edge.",
      },
    ],
  },
  "independent-upper-body": {
    shots: [
      {
        d: 3,
        set: { split: false },
        point: () => [80, 18],
        tag: "Locked",
        say: "The lamp turns with the feet.",
      },
      {
        d: 3,
        set: { split: true },
        point: () => [80, 18],
        tag: "Split",
        say: "Now the torso tracks the ring.",
      },
    ],
  },
  "line-of-sight": {
    shots: [
      { d: 3, point: () => [140, 50], tag: "Blocked", say: "The cabinet interrupts the segment." },
      {
        d: 3,
        point: path([140, 50], [140, 8]),
        tag: "Move the key",
        say: "Clear the corner to restore sight.",
      },
    ],
  },
  "twin-stick": {
    shots: [
      {
        d: 3,
        set: { move: 90 },
        point: () => [140, 48],
        tag: "Travel down",
        say: "Move down while aiming right.",
      },
      {
        d: 3,
        set: { move: 0 },
        point: () => [80, 9],
        tag: "Travel right",
        say: "Change either direction independently.",
      },
    ],
  },
  strafing: {
    shots: [
      { d: 3, set: { lock: false }, tag: "Forward", say: "The lamp leads the walk." },
      { d: 3, set: { lock: true }, tag: "Strafe", say: "The feet circle. The lamp stays on target." },
    ],
  },
  "camera-look-ahead": {
    shots: [
      {
        d: 3,
        set: { lead: 0 },
        point: () => [140, 52],
        tag: "Centred",
        say: "The courier stays in the middle.",
      },
      {
        d: 3,
        set: { lead: 40 },
        point: () => [140, 52],
        tag: "Look ahead",
        say: "The camera reveals more to the right.",
      },
    ],
  },
  "roof-cutaway": {
    shots: [
      {
        d: 3,
        set: { cut: false },
        point: path([32, 55], [82, 55]),
        tag: "Roof on",
        say: "The courier disappears under the roof.",
      },
      {
        d: 3,
        set: { cut: true },
        point: path([32, 55], [82, 55]),
        tag: "Cutaway",
        say: "The roof fades as the courier steps inside.",
      },
    ],
  },
  "fog-of-war": {
    shots: [
      { d: 3, at: 0, set: { memory: false }, tag: "Visible now", say: "Only nearby tiles are visible." },
      { d: 3, at: 0, set: { memory: true }, tag: "Explored", say: "Tiles along the path stay on the map." },
    ],
  },
  "jump-buffer": {
    shots: [
      { d: 3.2, at: 0, set: { on: false }, tag: "Buffer off", say: "The press arrives before touchdown." },
      { d: 3.2, at: 0, set: { on: true }, tag: "Buffered", say: "The stored press fires on landing." },
    ],
  },
  "variable-jump-height": {
    shots: [
      { d: 3.2, at: 0, set: { hold: 60 }, tag: "Tap", say: "Let go early for a short hop." },
      { d: 3.2, at: 0, set: { hold: 400 }, tag: "Hold", say: "Keep rising to clear a higher ledge." },
    ],
  },
  "double-jump": {
    shots: [
      { d: 3.2, at: 0, set: { on: false }, tag: "One jump", say: "The first arc falls short." },
      { d: 3.2, at: 0, set: { on: true }, tag: "Two jumps", say: "The second press starts a fresh rise." },
    ],
  },
  "wall-slide": {
    shots: [
      { d: 3.2, at: 0, set: { on: false }, tag: "Free fall", say: "Gravity keeps building speed." },
      { d: 3.2, at: 0, set: { on: true }, tag: "Wall slide", say: "The wall caps the fall speed." },
    ],
  },
  "wall-jump": {
    shots: [
      { d: 3.2, at: 0, set: { on: false }, tag: "Kick off", say: "The jump ends at the wall." },
      { d: 3.2, at: 0, set: { on: true }, tag: "Kick on", say: "Push away and climb again." },
    ],
  },
  "one-way-platform": {
    shots: [
      { d: 3.2, at: 0, set: { on: false }, tag: "Solid", say: "The underside stops the jump." },
      { d: 3.2, at: 0, set: { on: true }, tag: "One-way", say: "Rise through, then land on top." },
    ],
  },
  "moving-platform": {
    shots: [
      { d: 3.2, at: 0, set: { on: false }, tag: "Carry off", say: "The deck moves under the feet." },
      { d: 3.2, at: 0, set: { on: true }, tag: "Carry on", say: "The rider travels with the deck." },
    ],
  },
  "air-control": {
    shots: [
      { d: 3.2, at: 0, set: { steer: -1 }, tag: "Steer left", say: "The landing shifts left." },
      { d: 3.2, at: 0, set: { steer: 1 }, tag: "Steer right", say: "Same height, new landing spot." },
    ],
  },
  /* ---------- sprites ---------- */
  sprite: {
    shots: [
      {
        d: 3.2,
        point: path([80, 50], [48, 42], [66, 60], [112, 52], [96, 42]),
        say: ["A sprite is just a picture.", "The game can move it anywhere."],
      },
      {
        d: 3,
        cam: [88, 46, 1.45],
        point: path([96, 42], [90, 50], [84, 46]),
        say: ["The magenta box is its full rectangle,", "empty corners included."],
      },
      {
        d: 2.6,
        cam: FULL,
        point: path([84, 46], [120, 56], [60, 44], [80, 50]),
        say: "Move the position, the picture moves.",
      },
    ],
  },
  "sprite-sheet": {
    shots: [
      { d: 3, say: "One image holds every walk frame." },
      { d: 3.2, speed: 0.4, cam: [42, 46, 1.7], say: "The game shows one cell at a time…" },
      { d: 3, cam: [118, 46, 1.6], say: "…fast enough that the monkey walks." },
    ],
  },
  "animation-frame": {
    shots: [
      { d: 2.6, set: { fps: 2 }, tag: "2 FPS", say: "Each frame is one still picture." },
      { d: 2.6, set: { fps: 5 }, tag: "5 FPS", say: "Show them in order: movement." },
      { d: 3, set: { fps: 12 }, tag: "12 FPS", say: "More frames a second looks smoother." },
    ],
  },
  "texture-atlas": {
    shots: [
      { d: 3.6, say: ["An atlas packs lots of images", "into one big image."] },
      { d: 3.6, cam: [46, 46, 1.6], say: "The game remembers each rectangle…" },
      { d: 2.4, cam: FULL, say: "…and cuts out the piece it needs." },
    ],
  },
  pivot: {
    shots: [
      {
        d: 4,
        set: { feet: false },
        cam: [80, 60, 1.2],
        tag: "Pivot: middle",
        tone: "off",
        say: ["Spin around the middle…", "…and the feet go through the floor."],
      },
      {
        d: 4.2,
        set: { feet: true },
        tag: "Pivot: feet",
        tone: "on",
        say: ["Put the pivot at the feet…", "…and the monkey stays planted."],
      },
    ],
  },
  "nine-slice": {
    shots: [
      {
        d: 4,
        set: { on: false },
        tag: "Stretched",
        tone: "off",
        say: ["Stretch a panel the plain way…", "…and its corners smear."],
      },
      {
        d: 4.6,
        at: 0,
        set: { on: true },
        tag: "Nine-sliced",
        tone: "on",
        say: ["Cut it into nine instead:", "corners stay sharp, edges stretch."],
      },
    ],
  },
  alpha: {
    shots: [
      fade(1, 0, 2.8, "Alpha is how see-through a pixel is."),
      fade(0, 0, 1.5, "At zero, it's invisible."),
      fade(0, 1, 2, "At full, it hides what's behind."),
      fade(1, 0.5, 2.3, "In between, the colours mix."),
    ],
  },
  "palette-swap": {
    shots: [
      { d: 3.6, cam: [80, 50, 0.9], say: "One drawing, four sets of colours." },
      { d: 3.6, say: "Only the colour table changes." },
    ],
  },
  "texture-filtering": {
    shots: [
      { d: 2.8, say: "One tiny sprite, drawn big two ways." },
      {
        d: 2.8,
        cam: [40, 46, 1.8],
        tag: "Nearest",
        tone: "on",
        say: "Nearest: every pixel a crisp block.",
      },
      {
        d: 2.8,
        cam: [120, 46, 1.8],
        tag: "Linear",
        tone: "off",
        say: "Linear: neighbours blend into mush.",
      },
    ],
  },

  /* ---------- tiles ---------- */
  tile: {
    shots: [
      {
        d: 4,
        point: path([20, 88], [44, 80], [52, 71], [76, 88]),
        say: ["A tile is a small square image", "made to sit in a grid."],
      },
      {
        d: 4.2,
        point: path([76, 88], [100, 88], [118, 66], [150, 80], [124, 92]),
        say: ["A whole level is a few of them,", "repeated over and over."],
      },
    ],
  },
  tileset: {
    shots: [
      { d: 5.2, say: ["A tileset is a level's paintbox.", "Every tile here comes from it."] },
      { d: 2.6, cam: [50, 28, 1.6], say: "This whole level uses just four." },
    ],
  },
  tilemap: {
    shots: [
      { d: 3.2, say: "A tilemap says what goes in each cell." },
      { d: 2.87, say: "The game stamps the tiles in." },
    ],
  },
  autotile: {
    shots: [
      {
        d: 3.6,
        set: { on: false },
        tag: "Without",
        tone: "off",
        point: path([30, 70], [80, 20], [130, 60]),
        say: ["Paint plain ground…", "…and every tile is the same dirt."],
      },
      {
        d: 4.6,
        set: { on: true },
        tag: "With autotile",
        tone: "on",
        point: path([130, 60], [100, 15], [50, 25], [30, 60]),
        say: ["With autotile, the top row", "picks a grassy edge by itself."],
      },
    ],
  },
  parallax: {
    shots: [
      {
        d: 3.6,
        set: { on: false },
        tag: "Without",
        tone: "off",
        say: ["Scroll everything at one speed:", "it's a flat painted board."],
      },
      {
        d: 4.6,
        set: { on: true },
        tag: "With parallax",
        tone: "on",
        say: ["Slow the far layers down", "and the scene gains depth."],
      },
    ],
  },
  "y-sort": {
    shots: [
      {
        d: 4,
        set: { on: false },
        tag: "Without",
        tone: "off",
        point: orbit(80, 48, 34, 18),
        say: ["Without sorting, the monkey", "is always drawn on top."],
      },
      {
        d: 4.6,
        set: { on: true },
        tag: "With Y-sorting",
        tone: "on",
        point: orbit(80, 48, 34, 18),
        say: ["Sort by the feet instead:", "now it can walk behind the tree."],
      },
    ],
  },
  "draw-order": {
    shots: [
      { d: 4.2, say: ["A 2D game paints back to front,", "like opaque paint."] },
      {
        d: 4.2,
        cam: [84, 48, 1.3],
        say: ["Whatever is drawn last is on top.", "The pips count the order."],
      },
    ],
  },
  isometric: {
    shots: [
      {
        d: 4,
        point: path([80, 24], [112, 46], [80, 68], [48, 48]),
        say: "Square tiles, drawn as diamonds.",
      },
      {
        d: 4.2,
        point: path([48, 48], [80, 40], [102, 34], [90, 56], [80, 24]),
        say: "Underneath, it's still a plain grid.",
      },
    ],
  },

  /* ---------- shadows ---------- */
  shadow: {
    shots: [
      { d: 3, say: "Both monkeys hop exactly the same." },
      {
        d: 3,
        cam: [40, 60, 1.8],
        tag: "With a shadow",
        tone: "on",
        say: "A shadow shows it leaving the ground.",
      },
      {
        d: 3,
        cam: [120, 60, 1.8],
        tag: "No shadow",
        tone: "off",
        say: "No shadow: is it jumping at all?",
      },
    ],
  },
  "blob-shadow": {
    shots: [
      {
        d: 4,
        cam: [80, 100, 1.08],
        point: path([112, 78], [112, 46], [112, 78], [112, 44]),
        say: ["A blob shadow is a plain dark oval.", "No light is worked out at all."],
      },
      {
        d: 4.2,
        cam: [84, 100, 1.3],
        point: path([112, 44], [112, 76], [112, 48], [112, 78]),
        say: ["It stays on the ground…", "…and shrinks as the monkey rises."],
      },
    ],
  },
  "drop-shadow": {
    shots: [
      { d: 4, point: orbit(80, 50, 36, 22), say: ["A drop shadow is a dark copy,", "nudged sideways."] },
      {
        d: 4.2,
        point: path([116, 50], [140, 76], [100, 80], [90, 60], [116, 50]),
        say: ["The further the nudge,", "the higher it seems to float."],
      },
    ],
  },
  "cast-shadow": {
    shots: [
      {
        d: 4.2,
        point: path([24, 44], [50, 16], [80, 10], [112, 18], [140, 44]),
        say: ["The sprite's own silhouette,", "squashed and slanted."],
      },
      {
        d: 4.2,
        point: path([140, 44], [120, 30], [80, 12], [40, 36], [24, 44]),
        say: ["A low light makes it long.", "A high light makes it short."],
      },
    ],
  },
  "shadow-casting": {
    shots: [
      {
        d: 4.2,
        point: path([80, 46], [24, 40], [58, 52], [84, 30]),
        say: ["Each wall edge is stretched", "away from the light."],
      },
      {
        d: 4.4,
        point: path([84, 30], [120, 52], [148, 30], [110, 76], [80, 46]),
        say: ["So walls really block it,", "leaving dark wedges behind."],
      },
    ],
  },
  "soft-shadow": {
    shots: [
      {
        d: 4,
        set: { on: false },
        tag: "Hard",
        point: orbit(80, 46, 50, 28),
        say: ["A pin-point light gives", "a knife-edge shadow."],
      },
      {
        d: 4.6,
        set: { on: true },
        tag: "Soft",
        tone: "on",
        point: orbit(80, 46, 50, 28),
        say: ["A bigger light fades the edge.", "That band is the penumbra."],
      },
    ],
  },

  /* ---------- light ---------- */
  "point-light": {
    shots: [
      {
        d: 4,
        point: path([20, 60], [60, 50], [104, 56], [146, 40]),
        say: ["The scene is drawn,", "then covered in darkness…"],
      },
      {
        d: 4.2,
        point: path([146, 40], [110, 30], [60, 66], [20, 60]),
        say: "…with a soft hole cut for the light.",
      },
    ],
  },
  "ambient-light": {
    shots: [
      { d: 2.6, set: { ambient: 0 }, tag: "Midnight", say: "Ambient light is the base brightness." },
      {
        d: 3.4,
        vary: (u) => ({ ambient: ease.inOut(u) }),
        tag: (u) => (u < 0.4 ? "Midnight" : u < 0.75 ? "Dusk" : "Noon"),
        say: "Turn it up: the whole scene lifts.",
      },
      { d: 2.4, set: { ambient: 1 }, tag: "Noon", say: "Low is a cave. High is a sunny day." },
    ],
  },
  "normal-map": {
    shots: [
      {
        d: 4,
        set: { on: false },
        tag: "Without",
        tone: "off",
        point: orbit(80, 46, 48, 24),
        say: ["Lit as a flat sheet,", "the wall has no depth."],
      },
      {
        d: 4.6,
        set: { on: true },
        tag: "With normal map",
        tone: "on",
        point: orbit(80, 46, 48, 24),
        say: ["A normal map says which way", "each pixel faces. Bricks catch light."],
      },
    ],
  },
  "additive-blending": {
    shots: [
      {
        d: 3.6,
        set: { on: false },
        tag: "Normal",
        tone: "off",
        say: ["Normally, each colour covers", "what's underneath."],
      },
      {
        d: 4.6,
        at: 0,
        set: { on: true },
        tag: "Additive",
        tone: "on",
        say: ["Add them together instead:", "overlaps get brighter."],
      },
    ],
  },
  bloom: {
    shots: [
      { d: 3.4, set: { on: false }, tag: "Bloom off", tone: "off", say: "Bright pixels, but nothing glows." },
      {
        d: 4.6,
        set: { on: true },
        tag: "Bloom on",
        tone: "on",
        say: ["Blur the brightest parts", "and add them back on top."],
      },
    ],
  },

  /* ---------- camera ---------- */
  camera: {
    shots: [
      { d: 2.8, speed: 1.5, say: "The level is bigger than the screen." },
      { d: 2.8, speed: 1.5, cam: [80, 24, 1.5], say: "The camera is a sliding rectangle." },
      { d: 2.8, speed: 1.5, cam: [80, 66, 1.25], say: "Whatever is inside it gets drawn." },
    ],
  },
  "camera-follow": {
    shots: [
      {
        d: 4.25,
        speed: 1.2,
        set: { smooth: false },
        tag: "Locked on",
        tone: "off",
        say: ["Lock the camera to the player:", "every twitch moves the screen."],
      },
      {
        d: 4.25,
        at: 0,
        speed: 1.2,
        set: { smooth: true },
        tag: "Smoothed",
        tone: "on",
        say: ["Close part of the gap each frame", "and the camera glides."],
      },
    ],
  },
  "dead-zone": {
    shots: [
      { d: 4.4, say: ["Inside the box, the monkey moves", "and the camera holds still."] },
      { d: 4.4, say: ["Push against an edge,", "and the camera scrolls."] },
    ],
  },
  "screen-shake": {
    shots: [
      {
        d: 3.2,
        set: { strength: 0 },
        tag: "No shake",
        tone: "off",
        say: "No shake: the landing has no weight.",
      },
      {
        d: 3.2,
        at: 0,
        set: { strength: 4 },
        tag: "A little",
        tone: "on",
        say: "A small jolt, and you feel the impact.",
      },
      {
        d: 3.2,
        at: 0,
        set: { strength: 8 },
        tag: "Too much",
        tone: "off",
        say: "Too much is just tiring.",
      },
    ],
  },
  culling: {
    captions: "top",
    shots: [
      { d: 4.4, point: path([34, 44], [126, 44]), say: "Only what's in the camera is drawn." },
      {
        d: 4.4,
        point: path([126, 44], [34, 44]),
        say: ["Everything outside is skipped.", "The squares count trees being drawn."],
      },
    ],
  },

  /* ---------- motion ---------- */
  "delta-time": {
    shots: [
      { d: 2, cam: [80, 50, 0.9], tag: "60 FPS", tone: "on", say: "At 60 FPS, both keep pace." },
      { d: 2, tag: "12 FPS", tone: "off", say: "At 12, the top one crawls." },
      { d: 2, tag: "60 FPS", tone: "on", say: "The bottom one uses delta time…" },
      { d: 2, tag: "12 FPS", tone: "off", say: "…so it covers the same ground." },
    ],
  },
  lerp: {
    shots: [
      {
        d: 4,
        point: path([24, 72], [136, 72]),
        tag: tOf,
        say: ["Lerp finds the value part-way", "between two others."],
      },
      {
        d: 4.4,
        point: path([136, 72], [80, 72], [80, 72], [24, 72]),
        tag: tOf,
        say: ["t = 0 is the start, 1 is the end,", "and 0.5 is exactly halfway."],
      },
    ],
  },
  easing: {
    shots: [
      { d: 2.6, say: "All three leave and arrive together." },
      { d: 2.6, say: "Constant speed looks robotic." },
      { d: 2.6, say: "Easing in and out looks natural." },
    ],
  },
  tween: {
    shots: [
      { d: 3.2, say: "Give it a start, an end and a time." },
      { d: 3.2, say: "It fills in everything in between." },
    ],
  },
  "squash-and-stretch": {
    shots: [
      {
        d: 3,
        set: { on: false },
        tag: "Without",
        tone: "off",
        say: "A rigid bounce looks like a cut-out.",
      },
      {
        d: 3,
        at: 0,
        set: { on: true },
        tag: "With squash",
        tone: "on",
        say: ["Stretch in the air, squash on landing:", "now it has weight."],
      },
      { d: 2.86, speed: 0.35, cam: [80, 66, 1.35], tag: "Slow motion", say: "Same area, different shape." },
    ],
  },
  gravity: {
    shots: [
      { d: 3, set: { g: 300 }, tag: "Weak gravity", say: "Weak gravity: a long, floaty jump." },
      { d: 3.08, at: 0, set: { g: 1100 }, tag: "Strong gravity", say: "Strong gravity: short and snappy." },
      { d: 2, at: 0, set: { g: 600 }, tag: "", say: "It bends every jump into an arc." },
    ],
  },
  "coyote-time": {
    tag: "right",
    shots: [
      {
        d: 0.75,
        at: 0.3,
        set: { on: false },
        tag: "Without",
        tone: "off",
        say: "Press jump a moment too late…",
      },
      { d: 1.3, speed: 0.3, cam: [57, 37, 1.4] },
      { d: 1.4, cam: FULL, say: "…and you just fall." },
      {
        d: 0.75,
        at: 0.3,
        set: { on: true },
        tag: "With coyote time",
        tone: "on",
        say: "With a split second of grace…",
      },
      { d: 1.3, speed: 0.3, cam: [57, 37, 1.4] },
      { d: 1.6, cam: FULL, say: "…the late press still counts." },
    ],
  },
  "hit-stop": {
    shots: [
      {
        d: 2.4,
        set: { on: false },
        tag: "Without",
        tone: "off",
        say: "With no pause, the hit barely lands.",
      },
      {
        d: 2.4,
        at: 0,
        set: { on: true },
        tag: "With hit stop",
        tone: "on",
        say: "Freeze for a tenth of a second…",
      },
      { d: 2.4, cam: [86, 56, 1.45], say: "…and the same hit feels heavier." },
    ],
  },
  particles: {
    shots: [
      {
        d: 4,
        point: path([40, 62], [80, 48], [120, 62]),
        say: ["An emitter spits out tiny squares.", "Each has its own speed and lifetime."],
      },
      {
        d: 4.4,
        point: path([120, 62], [100, 40], [60, 44], [40, 62]),
        say: ["Each one just falls and fades.", "The effect comes from the crowd."],
      },
    ],
  },
  trail: {
    cursor: false,
    shots: [
      {
        d: 4,
        point: (u): Pt => [80 + Math.cos(u * 8) * 54, 44 + Math.sin(u * 12.4) * 28],
        say: "The game remembers where it's been…",
      },
      {
        d: 4,
        point: (u): Pt => [80 + Math.cos(8 + u * 8) * 54, 44 + Math.sin(12.4 + u * 12.4) * 28],
        say: "…and draws a fainter mark at each.",
      },
    ],
  },

  /* ---------- collision ---------- */
  hitbox: {
    shots: [
      { d: 3, say: ["Games don't test the artwork.", "They test invisible boxes."] },
      { d: 0.5, say: "The red hitbox only exists mid-attack." },
      { d: 1.8, speed: 0.25, cam: [84, 56, 1.45] },
      { d: 2.55, cam: FULL, say: "When it overlaps a green box: a hit." },
    ],
  },
  hurtbox: {
    shots: [
      { d: 3, cam: [112, 58, 1.5], say: ["Green boxes are hurtboxes:", "the part of you that can be hit."] },
      { d: 0.5, say: "A hitbox overlaps one, and it's a hit." },
      { d: 1.8, speed: 0.25, cam: [92, 56, 1.45] },
      {
        d: 3.05,
        cam: FULL,
        say: ["They're often smaller than the sprite,", "so near-misses go your way."],
      },
    ],
  },
  aabb: {
    captions: "top",
    shots: [
      {
        d: 4.2,
        cam: [80, 55, 1],
        point: path([134, 38], [106, 22], [100, 52], [134, 56]),
        say: ["Two boxes overlap only if", "they overlap on both axes."],
      },
      {
        d: 4.4,
        point: path([134, 56], [76, 84], [72, 52], [110, 78], [134, 38]),
        say: ["The bars show each test.", "Both magenta? It's a hit."],
      },
    ],
  },
  "circle-collider": {
    shots: [
      {
        d: 4,
        point: path([130, 30], [100, 46], [120, 68]),
        say: "Measure the distance between centres.",
      },
      {
        d: 4.4,
        point: path([120, 68], [88, 58], [92, 22], [130, 30]),
        say: ["Less than the two radii added up?", "They touch."],
      },
    ],
  },
  raycast: {
    shots: [
      {
        d: 4.2,
        point: path([150, 14], [150, 50], [130, 84], [70, 86]),
        say: "A raycast shoots an invisible line…",
      },
      {
        d: 4.4,
        point: path([70, 86], [60, 60], [100, 30], [150, 14]),
        say: "…and reports the first thing it hits.",
      },
    ],
  },
  trigger: {
    shots: [
      {
        d: 4,
        point: path([18, 66], [80, 66], [80, 66], [124, 66]),
        say: ["A trigger doesn't block anything.", "You walk straight through."],
      },
      {
        d: 4.4,
        point: path([124, 66], [84, 66], [84, 66], [18, 66]),
        say: ["It only notices who is inside.", "Here, it switches a lamp on."],
      },
    ],
  },

  /* ---------- look ---------- */
  dithering: {
    cursor: false,
    captions: "top",
    shots: [
      { d: 3.4, point: path([30, 50], [130, 50]), say: "Both halves use exactly two colours." },
      { d: 2.4, cam: [80, 50, 2.2], point: path([130, 50], [80, 50]), say: "Top: one hard step." },
      {
        d: 3.2,
        point: path([80, 50], [60, 50], [100, 50]),
        say: ["Bottom: a pattern of dots", "your eye blends into a fade."],
      },
    ],
  },
  outline: {
    shots: [
      {
        d: 3.6,
        set: { on: false },
        tag: "Without",
        tone: "off",
        point: path([50, 46], [90, 40], [120, 54]),
        say: ["A green monkey on green grass", "disappears."],
      },
      {
        d: 4.6,
        set: { on: true },
        tag: "With outline",
        tone: "on",
        point: path([120, 54], [80, 50], [44, 42], [50, 46]),
        say: ["Draw its silhouette around it", "and it pops back out."],
      },
    ],
  },
  "anti-aliasing": {
    shots: [
      { d: 2.8, say: "A pixel grid can't draw a true curve." },
      {
        d: 3,
        cam: [40, 46, 1.9],
        tag: "Aliased",
        tone: "off",
        say: "On or off only: a staircase edge.",
      },
      {
        d: 3,
        cam: [120, 46, 1.9],
        tag: "Anti-aliased",
        tone: "on",
        say: ["Shade edge pixels by coverage", "and the curve smooths out."],
      },
    ],
  },
};
