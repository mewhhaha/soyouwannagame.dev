export const GROUPS = [
  "Games",
  "Tricks players never notice",
  "Why does it look wrong?",
  "Rendering",
  "Technology and eras",
] as const;
export type Playlist = {
  id: string;
  name: string;
  group: (typeof GROUPS)[number];
  description: string;
  aliases: string[];
  lessons: string[];
  source?: { title: string; url: string };
};

export const PLAYLISTS: Playlist[] = [
  {
    id: "celeste",
    name: "Celeste",
    group: "Games",
    description:
      "Most of what makes Celeste feel fair is invisible: late jumps that still count, early jumps that wait for you, and corners that nudge you through.",
    aliases: ["Madeline", "precision platformer", "Maddy Makes Games"],
    lessons: [
      "coyote-time",
      "jump-buffer",
      "corner-correction",
      "apex-hang",
      "dash-refill",
      "dash-trail",
      "squash-and-stretch",
    ],
  },
  {
    id: "mario",
    name: "Super Mario",
    group: "Games",
    description:
      "Heavier falls, steering in mid-air, a shadow that shows where you will land, a calm camera and a kart race that never lets you get away.",
    aliases: ["Mario", "Nintendo", "Super Mario Bros", "Mario 64", "Super Mario World", "Mario Kart"],
    lessons: ["fall-gravity", "air-control", "landing-shadow", "dead-zone", "rubber-banding"],
  },
  {
    id: "hotline-miami",
    name: "Hotline Miami",
    group: "Games",
    description:
      "Knock enemies down with a door, aim independently of movement, look into the next room and make every hit land hard.",
    aliases: ["Hotline", "HotlineMiami"],
    lessons: ["door-sweep", "independent-upper-body", "camera-look-ahead", "hit-stop", "screen-shake"],
  },
  {
    id: "darkwood",
    name: "Darkwood",
    group: "Games",
    description:
      "Show only what the character can see. Walls cast vision shadows, roofs lift as you enter and the map remembers where you have been.",
    aliases: ["Dark Wood"],
    lessons: ["vision-cone", "shadow-casting", "roof-cutaway", "fog-of-war"],
  },
  {
    id: "hollow-knight",
    name: "Hollow Knight",
    group: "Games",
    description: "A white flash on every nail strike and grass that parts as the Knight walks through it.",
    aliases: ["Team Cherry", "metroidvania"],
    lessons: ["hit-flash", "grass-sway", "hit-stop", "screen-shake"],
  },
  {
    id: "obra-dinn",
    name: "Return of the Obra Dinn",
    group: "Games",
    description: "A full 3D world drawn in two colours, and the work it takes to keep the dots still.",
    aliases: ["Obra Dinn", "Lucas Pope", "1-bit", "dithering"],
    lessons: ["stable-dither", "dithered-lighting", "screen-dither", "toon-outline"],
  },
  {
    id: "time",
    name: "Bending time",
    group: "Games",
    description:
      "Rewind the world like Braid, freeze it like SUPERHOT, or pause it for a few frames on every hit.",
    aliases: ["Braid", "SUPERHOT", "time mechanics", "rewind", "slow motion", "bullet time"],
    lessons: ["time-rewind", "time-moves-when-you-move", "hit-stop", "delta-time"],
  },
  {
    id: "fighting-games",
    name: "Fighting games",
    group: "Games",
    description: "The invisible boxes behind every punch, and the freeze that makes it land.",
    aliases: ["Street Fighter", "fighting game", "FGC", "frame data"],
    lessons: ["hitbox", "hit-stop", "screen-shake"],
  },
  {
    id: "shooters",
    name: "Shooters",
    group: "Games",
    description:
      "Tiny hitboxes in bullet hells, shots that bend toward targets, crowds that take turns and bullets that skip through walls.",
    aliases: ["shmup", "bullet hell", "Touhou", "Halo", "FPS", "shoot em up"],
    lessons: ["bullet-hell-hitbox", "aim-assist", "attack-tokens", "tunneling"],
  },
  {
    id: "forgiveness",
    name: "The game is on your side",
    group: "Tricks players never notice",
    description:
      "Good games quietly bend their own rules in the player’s favour. Every lesson here is something players feel but almost never see.",
    aliases: ["forgiveness", "game feel", "hidden mechanics", "invisible help", "assist", "secret"],
    lessons: [
      "coyote-time",
      "jump-buffer",
      "corner-correction",
      "apex-hang",
      "bullet-hell-hitbox",
      "aim-assist",
      "attack-tokens",
      "rubber-banding",
    ],
  },
  {
    id: "frame-rate",
    name: "Frame rate traps",
    group: "Tricks players never notice",
    description:
      "Code that looks correct at 60 fps and breaks at 30 or 144. Jumps change height, smoothing changes speed and bullets skip through walls.",
    aliases: ["fps", "delta time", "dt", "framerate", "fixed timestep", "144hz"],
    lessons: ["delta-time", "lerp", "tunneling"],
  },
  {
    id: "juice",
    name: "Juice",
    group: "Tricks players never notice",
    description: "A pause, a shake and a squash. Small effects that make an impact feel like one.",
    aliases: ["game feel", "juiciness", "impact", "feedback"],
    lessons: ["hit-stop", "screen-shake", "screen-effects", "squash-and-stretch", "fall-gravity"],
  },
  {
    id: "shader-effects",
    name: "Shader effects",
    group: "Rendering",
    description:
      "The small shaders that make games look expensive: flashes, burns, ripples, glows, reflections and outlines.",
    aliases: ["shaders", "VFX", "effects", "pixel shader", "fragment shader", "pretty"],
    lessons: [
      "hit-flash",
      "dissolve",
      "shockwave",
      "water-reflection",
      "bloom",
      "toon-outline",
      "interior-mapping",
      "dither-fade",
      "xray-silhouette",
      "wind-trails",
      "sand-trails",
      "falling-sand",
      "snow-depth",
      "ink-paint",
      "portals",
      "light-shafts",
      "planet-terrain",
      "voxel-terrain",
      "billboard-sprites",
      "flat-to-planet",
      "aurora",
      "volumetric-clouds",
    ],
  },
  {
    id: "art-styles",
    name: "Whole-game art styles",
    group: "Rendering",
    description:
      "Looks that define an entire game: ink on paper, old cartoon film, paper cut-outs, black silhouettes in fog and flat cartoon light.",
    aliases: ["art style", "aesthetic", "look", "stylized", "Okami", "Cuphead", "Paper Mario", "LIMBO"],
    lessons: [
      "ink-wash",
      "rubber-hose-film",
      "paper-flip",
      "light-shafts",
      "silhouette-lighting",
      "dramatic-lighting",
      "cel-lighting",
      "anime-3d",
      "toon-outline",
      "dithered-lighting",
      "day-night-tint",
    ],
  },
  {
    id: "pixel-art-magic",
    name: "Pixel art magic",
    group: "Rendering",
    description: "Old tricks that make flat pixel art move, shimmer and turn in 3D.",
    aliases: ["pixel art", "2D effects", "retro effects", "color cycling", "fake 3D"],
    lessons: [
      "palette-cycling",
      "earthbound-backgrounds",
      "sprite-stacking",
      "water-reflection",
      "grass-sway",
      "palette-swap",
    ],
  },
  {
    id: "looks-wrong",
    name: "Why does my game look wrong?",
    group: "Why does it look wrong?",
    description:
      "Flicker in the distance, stripes in shadows, lines between tiles, dark halos and muddy blends. What causes each one and how to fix it.",
    aliases: [
      "bugs",
      "artefacts",
      "artifacts",
      "glitches",
      "rendering bugs",
      "my game looks wrong",
      "debugging",
    ],
    lessons: [
      "z-fighting",
      "shadow-acne",
      "shadow-resolution",
      "ambient-occlusion",
      "mipmapping",
      "tile-seams",
      "pixel-wobble",
      "texture-filtering",
      "dark-halos",
      "gamma-blending",
      "tone-mapping",
      "hdr-rendering",
      "screen-tearing",
    ],
  },
  {
    id: "feels-wrong",
    name: "Why does my game feel wrong?",
    group: "Why does it look wrong?",
    description:
      "Diagonals that are too fast, jumps that change with frame rate, bullets through walls, snagging on flat ground and a world that shakes far from home.",
    aliases: ["physics bugs", "movement bugs", "game feels off", "jitter", "stutter"],
    lessons: ["diagonal-speed", "delta-time", "lerp", "tunneling", "ghost-collisions", "float-precision"],
  },
  {
    id: "stylized-3d",
    name: "Stylized 3D lighting",
    group: "Rendering",
    description:
      "Start from ordinary diffuse light, then turn it into flat cartoon bands, one-bit stipple or a backlit silhouette.",
    aliases: ["cel shaded", "toon", "3D shading", "dithered lighting", "Obra Dinn", "Wind Waker", "INSIDE"],
    lessons: [
      "cel-lighting",
      "anime-3d",
      "toon-outline",
      "stable-dither",
      "dithered-lighting",
      "silhouette-lighting",
      "dramatic-lighting",
      "interior-mapping",
      "fresnel-reflection",
      "depth-fog",
    ],
  },
  {
    id: "screen-space",
    name: "Screen-space effects",
    group: "Rendering",
    description:
      "Work on the finished frame. Reduce its palette, darken its scanlines and offset individual colour channels.",
    aliases: [
      "post processing",
      "postprocessing",
      "screen space",
      "fullscreen shaders",
      "dithering",
      "scanlines",
    ],
    lessons: [
      "bloom",
      "shockwave",
      "light-shafts",
      "day-night-tint",
      "tone-mapping",
      "hdr-rendering",
      "colour-grading",
      "rubber-hose-film",
      "screen-dither",
      "crt-scanlines",
      "rgb-fringing",
      "screen-effects",
    ],
  },
  {
    id: "snes",
    name: "SNES era",
    group: "Technology and eras",
    description: "Mode 7 roads, palette reuse and the scanlines it was all designed for.",
    aliases: ["Super Nintendo", "Super NES", "Super Famicom", "16-bit", "Mode 7", "F-ZERO", "EarthBound"],
    lessons: ["mode-seven", "earthbound-backgrounds", "palette-swap", "crt-scanlines", "rgb-fringing"],
    source: {
      title: "Nintendo’s F-ZERO developer interview",
      url: "https://www.nintendo.com/en-gb/News/2017/September/Nintendo-Classic-Mini-SNES-developer-interview-Volume-2-F-ZERO-1277331.html",
    },
  },
  {
    id: "ps1",
    name: "PS1 era",
    group: "Technology and eras",
    description:
      "Wobbly textures, dithered gradients and fog covering a short draw distance. The look came from the hardware’s limits.",
    aliases: ["PSX", "PS 1", "PlayStation", "PlayStation 1", "PS One", "Silent Hill"],
    lessons: ["affine-texturing", "screen-dither", "depth-fog", "texture-filtering", "crt-scanlines"],
  },
];

export const playlistById = new Map(PLAYLISTS.map((p) => [p.id, p]));
export const playlistsFor = (id: string) => PLAYLISTS.filter((p) => p.lessons.includes(id));
