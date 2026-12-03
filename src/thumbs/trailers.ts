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
  "ambient-occlusion": {
    shots: [
      {
        d: 3.4,
        at: 0,
        set: { ao: false, contact: false, only: false },
        tag: "Flat ambient",
        tone: "off",
        say: "No contact: everything looks pasted on.",
        point: path([30, 50], [120, 50]),
      },
      {
        d: 3.2,
        at: 0,
        set: { ao: false, contact: true, only: false },
        tag: "Contact shadow",
        tone: "on",
        say: "A soft blob under each object helps.",
        point: path([120, 50], [40, 50]),
      },
      {
        d: 3.4,
        at: 0,
        set: { ao: true, contact: true, only: false },
        tag: "Ambient occlusion",
        tone: "on",
        say: "Occlusion darkens every crease and corner.",
        point: path([40, 50], [125, 50]),
      },
      {
        d: 3,
        at: 0,
        set: { ao: true, contact: true, only: true },
        tag: "Occlusion only",
        tone: "plain",
        say: "This is the grey buffer being multiplied in.",
        point: path([125, 50], [45, 50]),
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
  "wind-trails": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 3,
        set: { curl: 9, lean: true },
        tag: "Ribbons",
        tone: "on",
        say: "A tapered strip of quads rides a looping path.",
      },
      {
        d: 3,
        at: 3,
        set: { curl: 0, lean: false },
        tag: "No curl",
        tone: "off",
        say: "Straight, with nothing leaning: just white lines.",
      },
    ],
  },
  "voxel-terrain": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 3,
        set: { flat: true },
        tag: "Flat",
        tone: "off",
        say: "No heights: a flat floor, like Mode 7.",
      },
      {
        d: 3,
        at: 3,
        set: { flat: false },
        tag: "Heights",
        say: "The same loop, with hills.",
      },
    ],
  },
  "billboard-sprites": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 3,
        set: { frames: false },
        tag: "One view",
        tone: "off",
        say: "Always the front view: they walk backwards.",
      },
      {
        d: 3,
        at: 3,
        set: { frames: true },
        tag: "Direction frames",
        say: "The view follows the angle to the camera.",
      },
    ],
  },
  "regiment-formation": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 8,
        set: { chase: false },
        tag: "Glued to slots",
        tone: "off",
        say: "Locked to the block, it wheels like a cardboard tile.",
      },
      {
        d: 3.5,
        at: 8,
        set: { chase: true },
        tag: "Chasing slots",
        say: "Each man walks to his own slot, and the block ripples.",
      },
    ],
  },
  "flat-to-planet": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 1,
        tag: "Close up",
        say: "Near the ground it reads as a flat map.",
      },
      {
        d: 3,
        at: 9,
        tag: "Zoomed out",
        say: "The same map, drawn onto a ball.",
      },
    ],
  },
  "planet-terrain": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 3,
        set: { height: 0, craters: true },
        tag: "Height 0",
        tone: "off",
        say: "A perfect ball with a painted map.",
      },
      {
        d: 3,
        at: 3,
        set: { height: 0.9, craters: true },
        tag: "Displaced",
        tone: "on",
        say: "Push each point out and peaks break the outline.",
      },
      {
        d: 3,
        at: 3,
        set: { height: 0.9, craters: false, ridged: false },
        tag: "Smooth noise",
        tone: "off",
        say: "No ridges or craters: soft hills only.",
      },
    ],
  },
  "sand-trails": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 5,
        set: { depth: 1.5, glitter: true },
        tag: "Height map",
        tone: "on",
        say: "A dent in the map catches light on one edge.",
      },
      {
        d: 3,
        at: 5,
        set: { depth: 0, glitter: false },
        tag: "Flat",
        tone: "off",
        say: "No dent, no furrow: the sand is just a picture.",
      },
    ],
  },
  "falling-sand": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 3,
        set: { alternate: true },
        tag: "Alternating",
        tone: "on",
        say: "Sand and water spread evenly both ways.",
      },
      {
        d: 3,
        at: 3,
        set: { alternate: false },
        tag: "One direction",
        tone: "off",
        say: "Always scanning left to right, everything leans right.",
      },
    ],
  },
  "snow-depth": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 40,
        set: { slope: true },
        tag: "Lit slope",
        tone: "on",
        say: "One wall of every trench catches the light, the other sits in shadow.",
      },
      {
        d: 3,
        at: 40,
        set: { slope: false },
        tag: "Depth only",
        tone: "off",
        say: "The same depth map drawn flat: the trenches almost vanish.",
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
  "tone-mapping": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 1.5,
        set: { curve: 0, exposure: 1.2 },
        tag: "Clipped",
        tone: "off",
        say: "Bright lights chop off at white and shift hue.",
      },
      {
        d: 3,
        at: 1.5,
        set: { curve: 2, exposure: 1.2 },
        tag: "Tone mapped",
        tone: "on",
        say: "A smooth curve keeps the colour and the detail.",
      },
    ],
  },
  "hdr-rendering": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 1.5,
        set: { exposure: 1, threshold: 2 },
        tag: "Normal exposure",
        tone: "on",
        say: "Left, wall, lantern and sun all store 1.0. Right, they stay apart.",
      },
      {
        d: 3,
        at: 1.5,
        set: { exposure: 0.3, threshold: 2 },
        tag: "Exposure down",
        tone: "off",
        say: "The 8-bit sun goes grey. The float buffer still holds it.",
      },
    ],
  },
  "colour-grading": {
    cursor: false,
    shots: [
      {
        d: 2.2,
        at: 1,
        set: { grade: 0, strength: 1 },
        tag: "Neutral",
        tone: "off",
        say: "The scene as painted.",
      },
      {
        d: 2.2,
        at: 1,
        set: { grade: 1, strength: 1 },
        tag: "Teal and orange",
        tone: "on",
        say: "Shadows lean teal, highlights orange.",
      },
      {
        d: 2.2,
        at: 1,
        set: { grade: 2, strength: 1 },
        tag: "Cold horror",
        tone: "on",
        say: "Drain the colour, chill the shadows.",
      },
      {
        d: 2.2,
        at: 1,
        set: { grade: 3, strength: 1 },
        tag: "Warm memory",
        tone: "on",
        say: "Same assets, one lookup, another mood.",
      },
    ],
  },
  "paper-flip": {
    cursor: false,
    shots: [
      {
        d: 2.4,
        at: 0,
        set: { speed: 0.4 },
        tag: "Paper turn",
        tone: "on",
        say: "Width shrinks to a hairline, then comes back mirrored.",
      },
      {
        d: 2.4,
        at: 0,
        set: { speed: 0.4 },
        tag: "Instant flip",
        tone: "off",
        say: "The left card just swaps sides.",
      },
    ],
  },
  "ink-paint": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 4,
        set: { gloss: 0.8 },
        tag: "Glossy ink",
        tone: "on",
        say: "Shots stamp splats into a map the floor shader reads.",
      },
      { d: 3, at: 4, set: { gloss: 0 }, tag: "Flat", tone: "off", say: "Same map, no lit rim: a decal." },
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
  "water-shading": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 4,
        set: { depth: false, mirror: false, ripples: false },
        tag: "Flat blue",
        tone: "off",
        say: "A transparent blue plane: plastic.",
      },
      {
        d: 3.5,
        at: 4,
        set: { depth: true, mirror: true, ripples: true },
        tag: "Layered",
        tone: "on",
        say: "Depth, sky and sun mixed per pixel.",
      },
    ],
  },
  "light-shafts": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { strength: 1 },
        tag: "Shafts",
        tone: "on",
        say: "Smear the bright sky toward the light\u2026",
      },
      {
        d: 3,
        at: 0,
        set: { strength: 0 },
        tag: "Off",
        tone: "off",
        say: "\u2026and the gaps become beams.",
      },
    ],
  },
  aurora: {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { additive: true, rays: 0.8 },
        tag: "Additive",
        tone: "on",
        say: "Curtains are added to the sky, so they glow.",
      },
      {
        d: 3,
        at: 0,
        set: { additive: false, rays: 0.8 },
        tag: "Alpha blend",
        tone: "off",
        say: "Blended over, they go flat and muddy.",
      },
    ],
  },
  "aurora-3d": {
    cursor: false,
    shots: [
      {
        d: 2.8,
        at: 2,
        set: { layers: 2 },
        tag: "2 sheets",
        tone: "off",
        say: "Two flat sheets of stripes, high in the sky.",
      },
      {
        d: 3.2,
        at: 2,
        set: { layers: 32 },
        tag: "32 sheets",
        tone: "on",
        say: "Stack thirty and they join into curtains.",
      },
    ],
  },
  "volumetric-clouds": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { light: true },
        tag: "Light march",
        tone: "on",
        say: "Steps towards the sun give lit tops and dark bases.",
      },
      {
        d: 3,
        at: 0,
        set: { light: false },
        tag: "Off",
        tone: "off",
        say: "Without them the clouds go flat and white.",
      },
    ],
  },
  "day-night-tint": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 0,
        set: { hour: 0, lights: true },
        tag: "Lights",
        tone: "on",
        say: "Tint the night, then add the lamps back\u2026",
      },
      {
        d: 3,
        at: 0,
        set: { hour: 0, lights: false },
        tag: "No lights",
        tone: "off",
        say: "\u2026or the whole village goes dark.",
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
  "anime-3d": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 1.2,
        set: { tone: true, normals: true, outline: true, hold: true },
        tag: "Held poses",
        tone: "on",
        say: "Hard shading, clean normals, poses held.",
      },
      {
        d: 3,
        at: 1.2,
        set: { tone: false, normals: false, outline: false, hold: false },
        tag: "Plain 3D",
        tone: "off",
        say: "The same model with smooth shading and motion.",
      },
    ],
  },
  "dramatic-lighting": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 3,
        set: { ambient: 1, key: false, rim: false, fog: false },
        tag: "Flat",
        tone: "off",
        say: "Lit evenly, nothing has a shape.",
      },
      {
        d: 3,
        at: 3,
        set: { ambient: 0.08, key: true, rim: true, fog: true },
        tag: "Key + rim + fog",
        tone: "on",
        say: "One lamp, a rim and fog.",
      },
    ],
  },
  "ink-wash": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 1.3,
        set: { wobble: 1.2, ink: 1.2, bleed: 2 },
        tag: "Ink wash",
        tone: "on",
        say: "Flat washes, brush lines, paper\u2026",
      },
      {
        d: 3,
        at: 1.3,
        set: { brush: false },
        tag: "No wobble",
        tone: "off",
        say: "\u2026the same shapes as flat colour.",
      },
    ],
  },
  "rubber-hose-film": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 1.3,
        set: { boil: 1, grain: 1, tint: true, dust: true, vignette: true, bloom: true },
        tag: "Old film",
        tone: "on",
        say: "Boiling lines, grain, dust and glow\u2026",
      },
      {
        d: 3,
        at: 1.3,
        set: { boil: 0, grain: 0, tint: false, dust: false, vignette: false, bloom: false },
        tag: "Clean",
        tone: "off",
        say: "\u2026switch them off and it is just a render.",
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
  "juice-layers": {
    cursor: false,
    shots: [
      {
        d: 2.4,
        at: 1.6,
        set: { level: 0, too_much: false },
        tag: "Level 0",
        tone: "off",
        say: "The rules, and nothing else\u2026",
      },
      {
        d: 2.4,
        at: 1.6,
        set: { level: 7, too_much: false },
        tag: "Level 7",
        tone: "on",
        say: "\u2026same game, eight answers to every hit.",
      },
      {
        d: 2.4,
        at: 1.6,
        set: { level: 7, too_much: true },
        tag: "Too much",
        tone: "off",
        say: "Past a point you can\u2019t see the ball.",
      },
    ],
  },
  "dash-trail": {
    cursor: false,
    shots: [
      {
        d: 1.8,
        at: 0.7,
        set: { count: 3, tint: true },
        tag: "Afterimages",
        tone: "on",
        say: "Stamp a frozen copy every few frames\u2026",
      },
      {
        d: 1.8,
        at: 0.7,
        set: { count: 8, tint: false },
        tag: "Full colour",
        tone: "off",
        say: "\u2026flat colour reads as speed. Full colour smears.",
      },
    ],
  },
  portals: {
    cursor: false,
    shots: [
      {
        d: 2.4,
        at: 0.2,
        set: { window: true, straddle: true, keep: true },
        tag: "Portals",
        tone: "on",
        say: "In one portal, out the other, at full speed.",
      },
      {
        d: 2.4,
        at: 0.2,
        set: { window: true, straddle: false, keep: true },
        tag: "One end only",
        tone: "off",
        say: "Draw it at one end and the ball is sliced, then pops.",
      },
      {
        d: 2.4,
        at: 0.2,
        set: { window: false, straddle: true, keep: false },
        tag: "No window, no speed",
        tone: "off",
        say: "No view through, no momentum: just a hole.",
      },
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
  "lock-before-key": {
    shots: [
      {
        d: 3.5,
        at: 4,
        set: { lock_first: true },
        tag: "Lock first",
        tone: "on",
        say: "The gate is seen first, so the key has a question.",
      },
      {
        d: 3.5,
        at: 9,
        set: { lock_first: false },
        tag: "Key first",
        tone: "off",
        say: "A key with no door, and a long wander.",
      },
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

  biomes: {
    cursor: false,
    shots: [
      {
        d: 2.6,
        at: 1.5,
        set: { show_temp: true, show_moist: false },
        tag: "Temperature",
        tone: "off",
        say: "One smooth noise map for heat\u2026",
      },
      {
        d: 2.6,
        at: 1.5,
        set: { show_temp: false, show_moist: true },
        tag: "Moisture",
        tone: "off",
        say: "\u2026another for moisture.",
      },
      {
        d: 3.6,
        at: 1.5,
        set: { show_temp: false, show_moist: false },
        tag: "Lookup",
        tone: "on",
        say: ["Each spot looks its biome", "up in a small table."],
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
  "physics-sword": {
    cursor: false,
    shots: [
      {
        d: 2.6,
        at: 1.4,
        set: { canned: false },
        tag: "Thrust",
        tone: "off",
        say: "A thrust from the guard barely moves the blade.",
      },
      {
        d: 2.8,
        at: 3.9,
        set: { canned: false },
        tag: "Wind up",
        tone: "on",
        say: "Wind up first, and the same sword hits far harder.",
      },
      {
        d: 2.6,
        at: 0.95,
        set: { canned: true },
        tag: "Canned",
        tone: "off",
        say: "A canned swing is always the same number.",
      },
    ],
  },
  "gun-feel": {
    cursor: false,
    shots: [
      {
        d: 2.4,
        at: 9,
        set: { feel: 0 },
        tag: "Pea shooter",
        tone: "off",
        say: "Tiny, slow bullets and nothing else.",
      },
      {
        d: 2.4,
        at: 9,
        set: { feel: 3 },
        tag: "Flash and kick",
        tone: "on",
        say: "Add a flash, a kick and a little spread.",
      },
      {
        d: 2.8,
        at: 9,
        set: { feel: 6 },
        tag: "Cannon",
        tone: "on",
        say: "Same bullet. Corpses, shells and a shaking camera.",
      },
    ],
  },
  "screen-effects": {
    cursor: false,
    shots: [
      {
        d: 3.2,
        at: 0,
        set: { amount: 0 },
        tag: "Amount 0",
        tone: "off",
        say: "The clean frame. Correct, and a little dead.",
      },
      {
        d: 3.6,
        at: 0,
        set: { amount: 0.5 },
        tag: "Amount 0.5",
        tone: "on",
        say: "Subtle: nobody names it, the impact lands.",
      },
      {
        d: 3.6,
        at: 0,
        set: { amount: 1.2 },
        tag: "Amount 1.2",
        tone: "plain",
        say: "Turned up, it becomes a VHS look.",
      },
      {
        d: 3.4,
        at: 0,
        set: { amount: 2 },
        tag: "Amount 2",
        tone: "off",
        say: "Maximum is a glitch style, and hard to watch.",
      },
    ],
  },

  /* ---------- motion ---------- */
  "pickup-feedback": {
    cursor: false,
    shots: [
      {
        d: 2.2,
        at: 0.7,
        set: { pop: false, plus: false, fly: false, pitch: false, magnet: 0 },
        tag: "No feedback",
        tone: "off",
        say: "Coins blink out and a number changes.",
      },
      {
        d: 2.2,
        at: 0.7,
        set: { pop: true, plus: true, fly: true, pitch: true, magnet: 20 },
        tag: "Pickup feedback",
        tone: "on",
        say: "Pop, +1, a flight to the counter, a climbing note.",
      },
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
  "idle-life": {
    cursor: false,
    shots: [
      {
        d: 2.6,
        at: 2.6,
        set: { breath: false, spring: false, fidget: false },
        tag: "No idle",
        tone: "off",
        say: "Stopped on its last walk frame: a statue.",
      },
      {
        d: 2.4,
        at: 2.6,
        set: { breath: true, spring: true, fidget: false },
        tag: "Breathe and sway",
        tone: "on",
        say: "Breath, blinks and a swinging scarf.",
      },
      {
        d: 2.4,
        at: 4.6,
        set: { breath: true, spring: true, fidget: true },
        tag: "Fidget",
        say: "After a pause, the foot starts tapping.",
      },
      { d: 2.2, at: 8.0, say: "Wait longer and it yawns." },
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

  "ocean-waves": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 2,
        set: { sharpen: false },
        tag: "Plain sines",
        tone: "off",
        say: "Round, pond-like bumps.",
      },
      {
        d: 3,
        at: 2,
        set: { sharpen: true },
        tag: "Gerstner",
        tone: "on",
        say: "Crests sharpen, foam appears.",
      },
    ],
  },

  "waterline-crossing": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 10.6,
        set: { pixel: false, wet: false },
        tag: "Per frame",
        tone: "off",
        say: "The whole screen flips at once\u2026",
      },
      {
        d: 3.5,
        at: 10.6,
        set: { pixel: true, wet: false },
        tag: "Per pixel",
        tone: "on",
        say: "\u2026or the waterline sweeps across it.",
      },
      {
        d: 3.5,
        at: 10.6,
        set: { pixel: true, wet: true },
        tag: "Wet lens",
        tone: "on",
        say: "Add the meniscus and the drips.",
      },
    ],
  },

  "shoreline-blend": {
    cursor: false,
    shots: [
      {
        d: 3.5,
        at: 2,
        set: { soft: false, foam: false, waves: false },
        tag: "Flat sheet",
        tone: "off",
        say: "A flat sheet of water cuts a hard line\u2026",
      },
      {
        d: 3.5,
        at: 2,
        set: { soft: true, foam: false, waves: false },
        tag: "Depth fade",
        tone: "on",
        say: "\u2026fade it out by depth\u2026",
      },
      {
        d: 3.5,
        at: 2,
        set: { soft: true, foam: true, waves: true },
        tag: "Foam and swash",
        tone: "on",
        say: "\u2026then add foam and wash it up the sand.",
      },
    ],
  },

  "submarine-handling": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 9,
        set: { drag: 1 },
        tag: "Drag",
        tone: "on",
        say: "Thrust against drag: it eases to a top speed\u2026",
      },
      {
        d: 3,
        at: 9,
        set: { drag: 0 },
        tag: "No drag",
        tone: "off",
        say: "\u2026and with none, it never stops.",
      },
    ],
  },
  "underwater-look": {
    cursor: false,
    shots: [
      {
        d: 3,
        at: 2,
        set: { colour: false, lamp: false, snow: false, light: false },
        tag: "Blue tint",
        tone: "off",
        say: "Tint everything blue and it is still a daytime scene\u2026",
      },
      {
        d: 3,
        at: 2,
        set: { colour: true, lamp: false, snow: false, light: true },
        tag: "Colour loss",
        tone: "on",
        say: "\u2026let the water eat red first, and it is underwater.",
      },
      {
        d: 3,
        at: 10,
        set: { colour: true, lamp: true, snow: true, light: true },
        tag: "Lamp and snow",
        tone: "on",
        say: "In the deep, the lamp brings colour back and the specks show you move.",
      },
    ],
  },
  /* ---------- collision ---------- */

  /* ---------- look ---------- */
};
