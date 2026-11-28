export type Playlist = {
  id: string;
  name: string;
  group: "Games" | "Rendering" | "Technology and eras";
  description: string;
  aliases: string[];
  lessons: string[];
  source?: { title: string; url: string };
};

export const PLAYLISTS: Playlist[] = [
  {
    id: "hotline-miami",
    name: "Hotline Miami",
    group: "Games",
    description:
      "Build a doorway encounter, aim independently of movement, and look ahead into the next room.",
    aliases: ["Hotline", "HotlineMiami", "Holiness Miami"],
    lessons: ["door-sweep", "twin-stick", "independent-upper-body", "camera-look-ahead", "hit-stop"],
  },
  {
    id: "abzu",
    name: "ABZÛ",
    group: "Games",
    description:
      "Build an underwater scene around a school of fish, then use depth fog and particles to suggest water between the fish and the camera.",
    aliases: ["ABZU", "Giant Squid", "fish schooling"],
    lessons: ["boids", "depth-fog", "particles"],
    source: {
      title: "Giant Squid on the ocean world of ABZÛ",
      url: "https://blog.playstation.com/?p=156708",
    },
  },
  {
    id: "inside",
    name: "INSIDE",
    group: "Games",
    description:
      "Guide the eye through an industrial space with silhouettes, pools of light and layers of haze.",
    aliases: ["Playdead", "Playdead Inside"],
    lessons: ["silhouette-lighting", "depth-fog", "ambient-light", "soft-shadow", "parallax"],
    source: {
      title: "Playdead on lighting INSIDE",
      url: "https://blog.playdead.com/articles/the_lighting_of_inside/lighting_of_inside.html",
    },
  },
  {
    id: "celeste",
    name: "Celeste",
    group: "Games",
    description:
      "Chain a crystal refill into a second dash, then explore the timing rules behind a forgiving platformer.",
    aliases: ["Madeline", "precision platformer"],
    lessons: ["dash-refill", "coyote-time", "jump-buffer", "wall-jump"],
  },
  {
    id: "f-zero",
    name: "F-ZERO",
    group: "Games",
    description: "Construct a fast-moving course from a flat map and explore how it looks on a CRT.",
    aliases: ["F Zero", "FZero", "Mode 7 racer"],
    lessons: ["mode-seven", "tilemap", "texture-filtering", "crt-scanlines"],
    source: {
      title: "Nintendo’s F-ZERO developer interview",
      url: "https://www.nintendo.com/en-gb/News/2017/September/Nintendo-Classic-Mini-SNES-developer-interview-Volume-2-F-ZERO-1277331.html",
    },
  },
  {
    id: "darkwood",
    name: "Darkwood",
    group: "Games",
    description: "Mask moving objects with a vision cone and test what happens when a wall blocks the view.",
    aliases: ["Dark Wood"],
    lessons: ["vision-cone", "line-of-sight", "raycast", "roof-cutaway"],
  },
  {
    id: "3d-lighting",
    name: "3D lighting",
    group: "Rendering",
    description:
      "Start with realistic light falloff, highlights and reflections. Then reshape the same light into bands, stipple and silhouettes.",
    aliases: [
      "photorealistic",
      "hyper realistic",
      "hyperrealistic",
      "realistic lighting",
      "cel shaded",
      "3D shading",
      "dithered lighting",
    ],
    lessons: [
      "light-attenuation",
      "material-roughness",
      "fresnel-reflection",
      "cel-lighting",
      "dithered-lighting",
      "silhouette-lighting",
      "depth-fog",
    ],
  },
  {
    id: "screen-space",
    name: "Screen-space effects and shaders",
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
    lessons: ["screen-dither", "crt-scanlines", "rgb-fringing", "bloom"],
  },
  {
    id: "crt",
    name: "CRT displays",
    group: "Technology and eras",
    description:
      "Follow a pixel from the source image to a simulated tube display. Inspect line spacing and channel registration.",
    aliases: ["cathode ray tube", "scanlines", "240p", "CRT TV", "analog television"],
    lessons: ["crt-scanlines", "rgb-fringing", "texture-filtering"],
  },
  {
    id: "snes",
    name: "SNES era",
    group: "Technology and eras",
    description:
      "Tour Mode 7 roads, tile backgrounds and palette reuse, then see the image through a scanline filter.",
    aliases: ["Super Nintendo", "Super NES", "Super Famicom", "16-bit", "Mode 7"],
    lessons: ["mode-seven", "tileset", "tilemap", "palette-swap", "crt-scanlines"],
  },
  {
    id: "ps1",
    name: "PS1 era",
    group: "Technology and eras",
    description:
      "Inspect affine texture warp and experiment with the limited-colour and low-resolution look of early 3D.",
    aliases: ["PSX", "PS 1", "PlayStation", "PlayStation 1", "PlayStation One", "PS One"],
    lessons: ["affine-texturing", "screen-dither", "texture-filtering", "crt-scanlines"],
  },
  {
    id: "ps2",
    name: "PS2 era",
    group: "Technology and eras",
    description:
      "Explore techniques for a PS2-era scene, from fog that conceals distant scenery to additive light and glow.",
    aliases: ["PS 2", "PlayStation 2", "PlayStation Two", "sixth generation"],
    lessons: ["depth-fog", "additive-blending", "bloom", "particles"],
  },
];

export const playlistById = new Map(PLAYLISTS.map((p) => [p.id, p]));
export const playlistsFor = (id: string) => PLAYLISTS.filter((p) => p.lessons.includes(id));
