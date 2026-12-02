// The trailer for every lesson: six to ten seconds that show the idea, with captions.
// Captions are cut into short cues so each fits on one line of a card.
import { path, type Trailer } from "./trailer";

export const TRAILERS: Record<string, Trailer> = {
  "z-fighting": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 1.3,
        set: { near: 0.02, reversed: false },
        tag: "Near 0.02",
        tone: "off",
        say: "Far surfaces fight over the same depth\u2026",
      },
      {
        d: 3.5,
        at: 1.3,
        set: { near: 0.02, reversed: true },
        tag: "Reversed Z",
        tone: "on",
        say: "\u2026spread the precision and they settle.",
      },
    ],
  },
  "shadow-acne": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 1.3,
        set: { bias: 0 },
        tag: "No bias",
        tone: "off",
        say: "Surfaces shadow themselves in stripes.",
      },
      {
        d: 3.5,
        at: 1.3,
        set: { bias: 0.05 },
        tag: "Small bias",
        tone: "on",
        say: "A small bias clears the acne.",
      },
    ],
  },
  "shadow-resolution": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 1.3,
        set: { resolution: 16, pcf: false },
        tag: "16 \u00d7 16",
        tone: "off",
        say: "Each shadow texel becomes a visible block.",
      },
      {
        d: 3.5,
        at: 1.3,
        set: { resolution: 16, pcf: true },
        tag: "PCF",
        tone: "on",
        say: "Average neighbours for a soft edge.",
      },
    ],
  },
  mipmapping: {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 0,
        set: { mips: false },
        tag: "No mipmaps",
        tone: "off",
        say: "One texel per pixel: the horizon sparkles.",
      },
      {
        d: 3.5,
        at: 0,
        set: { mips: true },
        tag: "Mipmaps",
        tone: "on",
        say: "Pre-shrunk copies keep it calm.",
      },
    ],
  },
  "tile-seams": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 0,
        set: { padding: false, snap: false },
        tag: "Unpadded",
        tone: "off",
        say: "Between pixels, tiles read their neighbours.",
      },
      {
        d: 3.5,
        at: 0,
        set: { padding: true, snap: false },
        tag: "Padded",
        tone: "on",
        say: "One pixel of padding hides the seams.",
      },
    ],
  },
  "pixel-wobble": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 0,
        set: { scale: 2.5, integer: false },
        tag: "Scale 2.5",
        tone: "off",
        say: "Uneven pixels ripple as it moves.",
      },
      {
        d: 3.5,
        at: 0,
        set: { scale: 2.5, integer: true },
        tag: "Whole numbers",
        tone: "on",
        say: "Integer scaling keeps every pixel equal.",
      },
    ],
  },
  "dark-halos": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 0,
        set: { premultiplied: false },
        tag: "Straight alpha",
        tone: "off",
        say: "Filtering drags black into the edges.",
      },
      {
        d: 3.5,
        at: 0,
        set: { premultiplied: true },
        tag: "Premultiplied",
        tone: "on",
        say: "Premultiply first: clean edges.",
      },
    ],
  },
  "gamma-blending": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 0,
        set: { linear: false },
        tag: "Stored values",
        tone: "off",
        say: "Mixing stored values goes muddy.",
      },
      {
        d: 3.5,
        at: 0,
        set: { linear: true },
        tag: "Linear light",
        tone: "on",
        say: "Blend in linear light: bright and clean.",
      },
    ],
  },
  "diagonal-speed": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 0,
        set: { normalize: false },
        tag: "Raw input",
        tone: "off",
        say: "Right + down is 41% faster.",
      },
      {
        d: 3.5,
        at: 0,
        set: { normalize: true },
        tag: "Normalised",
        tone: "on",
        say: "Normalise the input: a fair race.",
      },
    ],
  },
  "float-precision": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 1.3,
        set: { distance: 6.5, origin: false },
        tag: "3,000 km out",
        tone: "off",
        say: "Floats run out of digits: the ship shakes.",
      },
      {
        d: 3.5,
        at: 1.3,
        set: { distance: 6.5, origin: true },
        tag: "Floating origin",
        tone: "on",
        say: "Keep the player at zero: smooth again.",
      },
    ],
  },
  "screen-tearing": {
    cursor: false,
    shots: [
      {
        d: 4,
        at: 0,
        set: { vsync: false },
        tag: "No vsync",
        tone: "off",
        say: "A new frame arrives mid-scan: a tear.",
      },
      {
        d: 4,
        at: 0,
        set: { vsync: true },
        tag: "Vsync",
        tone: "on",
        say: "Wait for the scan to finish: no tear.",
      },
    ],
  },
  "ghost-collisions": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 0,
        set: { merged: false },
        tag: "Separate boxes",
        tone: "off",
        say: "A hidden box wall stops the crate\u2026",
      },
      {
        d: 3.5,
        at: 0,
        set: { merged: true },
        tag: "Merged",
        tone: "on",
        say: "\u2026one collider and it slides through.",
      },
    ],
  },
  "stable-dither": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 1.3,
        set: { stable: false },
        tag: "Screen dither",
        tone: "off",
        say: "Dots fixed to the screen crawl as it turns.",
      },
      {
        d: 3.5,
        at: 1.3,
        set: { stable: true },
        tag: "Stable dither",
        tone: "on",
        say: "Pinned to the world, they stay put.",
      },
    ],
  },
  "time-moves-when-you-move": {
    cursor: false,
    shots: [
      {
        d: 4,
        at: 1.5,
        set: { on: true },
        tag: "Time follows you",
        tone: "on",
        say: "Stand still and the bullets crawl.",
      },
      {
        d: 4,
        at: 1.5,
        set: { on: false },
        tag: "Real time",
        tone: "off",
        say: "Same moves in real time: hit.",
      },
    ],
  },
  "hit-flash": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { flash: true },
        tag: "Flash",
        tone: "on",
        say: "Every hit turns the enemy white for 3 frames.",
      },
      {
        d: 3,
        at: 0,
        set: { flash: false },
        tag: "No flash",
        tone: "off",
        say: "Without it, which hit landed when?",
      },
    ],
  },
  dissolve: {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 0.8,
        set: { edge: 0.08 },
        tag: "Burning edge",
        tone: "on",
        say: "Noise below the threshold is thrown away\u2026",
      },
      {
        d: 3.5,
        at: 0.8,
        set: { edge: 0 },
        tag: "No edge",
        tone: "off",
        say: "\u2026and the rim is what sells the burn.",
      },
    ],
  },
  "water-reflection": {
    cursor: false,
    shots: [
      {
        d: 4,
        at: 0,
        set: { ripple: 1.5 },
        tag: "Ripple",
        tone: "on",
        say: "Each water row copies a row above, shifted.",
      },
      {
        d: 4,
        at: 0,
        set: { ripple: 0 },
        tag: "No ripple",
        tone: "off",
        say: "No shift: a mirror, not water.",
      },
    ],
  },
  "grass-sway": {
    cursor: false,
    shots: [
      {
        d: 3.3,
        at: 0,
        set: { wind: true, push: true },
        tag: "Wind + push",
        tone: "on",
        say: "Blades sway together and part around you.",
      },
      {
        d: 3.3,
        at: 0,
        set: { wind: false, push: false },
        tag: "Static",
        tone: "off",
        say: "The same field, frozen.",
      },
    ],
  },
  bloom: {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { glow: 1 },
        tag: "Bloom",
        tone: "on",
        say: "Bright pixels, blurred, added back: neon.",
      },
      { d: 3, at: 0, set: { glow: 0 }, tag: "No bloom", tone: "off", say: "The same thin lines without it." },
    ],
  },
  shockwave: {
    cursor: false,
    shots: [
      {
        d: 2.2,
        at: 0,
        set: { strength: 4 },
        tag: "Shockwave",
        tone: "on",
        say: "Pixels near the ring read from closer in\u2026",
      },
      {
        d: 2.2,
        at: 0,
        set: { strength: 0 },
        tag: "Off",
        tone: "off",
        say: "\u2026so the world looks pushed outward.",
      },
    ],
  },
  "palette-cycling": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { bands: false },
        tag: "Cycling",
        tone: "on",
        say: "Nothing is redrawn. Only the palette turns.",
      },
      {
        d: 3,
        at: 0,
        set: { bands: true },
        tag: "Index bands",
        tone: "plain",
        say: "These bands of colour numbers rotate.",
      },
    ],
  },
  "earthbound-backgrounds": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { amplitude: 6 },
        tag: "Wavy",
        tone: "on",
        say: "Shift every scanline by a sine wave\u2026",
      },
      {
        d: 3,
        at: 0,
        set: { amplitude: 0 },
        tag: "Flat",
        tone: "off",
        say: "\u2026and a plain tile pattern turns psychedelic.",
      },
    ],
  },
  "sprite-stacking": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { spacing: 1 },
        tag: "1 px apart",
        tone: "on",
        say: "A stack of flat slices, turned together.",
      },
      {
        d: 3,
        at: 0,
        set: { spacing: 4 },
        tag: "4 px apart",
        tone: "off",
        say: "Pull them apart to see the trick.",
      },
    ],
  },
  "dither-fade": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 0,
        set: { dither: true },
        tag: "Dithered",
        tone: "on",
        say: "Skip pixels in a pattern: no sorting needed.",
      },
      {
        d: 3.5,
        at: 0,
        set: { dither: false },
        tag: "Alpha",
        tone: "off",
        say: "Real alpha: parts show through each other.",
      },
    ],
  },
  "xray-silhouette": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 0,
        set: { silhouette: true },
        tag: "Silhouette",
        tone: "on",
        say: "Hidden pixels are drawn in one flat colour.",
      },
      {
        d: 3.5,
        at: 0,
        set: { silhouette: false },
        tag: "Off",
        tone: "off",
        say: "Without it, the hero vanishes behind walls.",
      },
    ],
  },
  "interior-mapping": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 1.3,
        set: { rooms: true },
        tag: "Interior mapping",
        tone: "on",
        say: "Each window traces a ray into a fake room.",
      },
      {
        d: 3.5,
        at: 1.3,
        set: { rooms: false },
        tag: "Flat picture",
        tone: "off",
        say: "A flat picture gives itself away as you pan.",
      },
    ],
  },
  "toon-outline": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 1.3,
        set: { creases: true },
        tag: "Outlines + creases",
        tone: "on",
        say: "Ink where depth or direction jumps.",
      },
      {
        d: 3,
        at: 1.3,
        set: { creases: false },
        tag: "Silhouettes only",
        tone: "off",
        say: "Without creases, inner edges vanish.",
      },
    ],
  },
  "time-rewind": {
    cursor: false,
    shots: [
      { d: 3, at: 0, set: { green: false }, tag: "Careless jump", say: "Miss the platform and fall…" },
      { d: 3, at: 1.6, tag: "Rewind", tone: "on", say: "…then play the world backwards." },
      { d: 3, at: 3.4, tag: "Try again", say: "Release, and time runs forward from there." },
    ],
  },
  "coyote-time": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { on: true },
        tag: "Coyote time",
        tone: "on",
        say: "Jump 70 ms after the ledge ends…",
      },
      {
        d: 3,
        at: 0,
        set: { on: false },
        tag: "No grace",
        tone: "off",
        say: "Same press, no grace: into the pit.",
      },
    ],
  },
  "corner-correction": {
    cursor: false,
    shots: [
      {
        d: 3.2,
        at: 0,
        set: { on: true },
        tag: "Correction",
        tone: "on",
        say: "3 px off the hole. Nudged through.",
      },
      {
        d: 3.2,
        at: 0,
        set: { on: false },
        tag: "No correction",
        tone: "off",
        say: "Same jump without it: bonk.",
      },
    ],
  },
  "jump-buffer": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 0,
        set: { on: true },
        tag: "Buffered",
        tone: "on",
        say: "Press just before landing. It still counts.",
      },
      {
        d: 3.5,
        at: 0,
        set: { on: false },
        tag: "No buffer",
        tone: "off",
        say: "Without a buffer, early presses are eaten.",
      },
    ],
  },
  "fall-gravity": {
    cursor: false,
    shots: [
      {
        d: 3.2,
        at: 0,
        set: { fall: 1 },
        tag: "Fall 1×",
        tone: "off",
        say: "Plain gravity: up and down take as long.",
      },
      {
        d: 3.2,
        at: 0,
        set: { fall: 2.5 },
        tag: "Fall 2.5×",
        tone: "on",
        say: "Heavier on the way down. Snappier.",
      },
    ],
  },
  "apex-hang": {
    cursor: false,
    shots: [
      {
        d: 3.4,
        at: 0,
        set: { hang: true },
        tag: "Apex hang",
        tone: "on",
        say: "Half gravity at the peak: made it.",
      },
      {
        d: 3.4,
        at: 0,
        set: { hang: false },
        tag: "No hang",
        tone: "off",
        say: "Same jump, full gravity: just short.",
      },
    ],
  },
  "air-control": {
    cursor: false,
    shots: [
      {
        d: 4,
        at: 0,
        set: { control: 1 },
        tag: "Mario",
        tone: "on",
        say: "Full air control: steer back from the gull.",
      },
      {
        d: 4,
        at: 0,
        set: { control: 0 },
        tag: "Castlevania",
        tone: "off",
        say: "No air control: the jump is a commitment.",
      },
    ],
  },
  "landing-shadow": {
    cursor: false,
    shots: [
      {
        d: 4,
        at: 0,
        set: { shadow: false },
        tag: "No shadow",
        tone: "off",
        say: "Which platform is it over?",
      },
      {
        d: 4,
        at: 0,
        set: { shadow: true },
        tag: "Shadow",
        tone: "on",
        say: "A dark disc straight down answers it.",
      },
    ],
  },
  "attack-tokens": {
    cursor: false,
    shots: [
      { d: 4, at: 0, set: { tokens: 2 }, tag: "2 tokens", tone: "on", say: "Only token holders may attack." },
      {
        d: 4,
        at: 0,
        set: { tokens: 6 },
        tag: "6 tokens",
        tone: "off",
        say: "Give everyone a token: swarmed.",
      },
    ],
  },
  "aim-assist": {
    shots: [
      {
        d: 4,
        at: 1.3,
        set: { assist: 8 },
        tag: "Magnetism 8°",
        tone: "on",
        say: "Gold shots would have missed.",
      },
      { d: 4, at: 1.3, set: { assist: 0 }, tag: "No assist", tone: "off", say: "Same aim, no help." },
    ],
  },
  "bullet-hell-hitbox": {
    cursor: false,
    shots: [
      {
        d: 4,
        at: 1,
        set: { tiny: true },
        tag: "Tiny hitbox",
        tone: "on",
        say: "Bullets cross the wings. Only the dot counts.",
      },
      {
        d: 4,
        at: 1,
        set: { tiny: false },
        tag: "Sprite hitbox",
        tone: "off",
        say: "Judge the whole sprite: hit after hit.",
      },
    ],
  },
  hitbox: {
    cursor: false,
    captions: "top",
    shots: [
      { d: 3, at: 0, tag: "Whiff", say: "The poke misses, but the arm is still out…" },
      { d: 3, at: 0.6, speed: 0.5, tag: "Punished", say: "…so the counter hits its hurtbox." },
    ],
  },
  tunneling: {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 1.5,
        set: { swept: false },
        tag: "Discrete",
        tone: "off",
        say: "Checked only on each frame: shots slip through.",
      },
      {
        d: 3.5,
        at: 1.5,
        set: { swept: true },
        tag: "Swept",
        tone: "on",
        say: "Check the whole step: every shot stops.",
      },
    ],
  },
  "delta-time": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { fixed: false },
        tag: "30 · 60 · 144 fps",
        tone: "off",
        say: "Same jump code, three different peaks.",
      },
      {
        d: 3,
        at: 0,
        set: { fixed: true },
        tag: "Fixed timestep",
        tone: "on",
        say: "One fixed physics step: same peak.",
      },
    ],
  },
  lerp: {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { fixed: false },
        tag: "lerp 0.1",
        tone: "off",
        say: "20 fps ring, 144 fps dot: same 0.1.",
      },
      {
        d: 3,
        at: 0,
        set: { fixed: true },
        tag: "1 − exp(−k·dt)",
        tone: "on",
        say: "Time-based fraction: they move together.",
      },
    ],
  },
  "rubber-banding": {
    cursor: false,
    shots: [
      {
        d: 4,
        at: 4,
        set: { pull: 0 },
        tag: "No rubber band",
        tone: "off",
        say: "Left alone, the field spreads out.",
      },
      {
        d: 4,
        at: 4,
        set: { pull: 0.6 },
        tag: "Rubber band",
        tone: "on",
        say: "Boost the stragglers: the pack stays close.",
      },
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
  "wall-jump": {
    shots: [
      { d: 3.2, at: 0, set: { on: false }, tag: "Kick off", say: "The jump ends at the wall." },
      { d: 3.2, at: 0, set: { on: true }, tag: "Kick on", say: "Push away and climb again." },
    ],
  },
  /* ---------- sprites ---------- */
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

  /* ---------- shadows ---------- */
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

  /* ---------- light ---------- */

  /* ---------- camera ---------- */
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

  /* ---------- motion ---------- */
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

  /* ---------- collision ---------- */

  /* ---------- look ---------- */
};
