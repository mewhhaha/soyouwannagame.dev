// Bake the drawings into GIFs at twice the lesson's logical resolution.
// Each pose has its own shoe centres, floor, lead glove and scale. The shoe
// anchors stay planted as the torso shifts and the punch reaches its target.
import { execFileSync } from "node:child_process";

const poses = {
  rook: [
    [80, 383, 482, 340, 122, 0.3],
    [92, 397, 480, 206, 230, 0.3],
    [74, 396, 480, 395, 138, 0.3],
    [70, 401, 484, 470, 132, 0.3],
    [75, 397, 483, 375, 154, 0.3],
    [76, 401, 482, 343, 280, 0.3],
  ],
  sable: [
    [80, 382, 500, 341, 136, 0.28],
    [73, 397, 500, 259, 231, 0.28],
    [69, 398, 500, 412, 160, 0.28],
    [56, 400, 493, 471, 149, 0.28],
    [69, 396, 493, 378, 191, 0.28],
    [77, 407, 493, 369, 293, 0.28],
  ],
};

// Pose, weight shift, rise, then optional glove coordinates measured from
// the foot anchor. The same coordinates drive hitbox.goose on contact.
const motion = [
  [0, 0, 0],
  [0, 1, 1],
  [0, 1, 2],
  [0, 0, 1],
  [0, -1, 0],
  [0, -2, -2],
  [0, -2, -3],
  [0, -1, -2],
  [0, -3, -3],
  [0, -6, -5],
  [1, -3, 1],
  [1, -6, -1],
  [1, -8, -3],
  [2, 0, -4, 45, 94],
  [2, 7, -4, 62, 94],
  [3, 12, -5, 84, 94],
  [3, 13, -4, 85, 94],
  [3, 13, -5, 85, 94],
  [3, 11, -6, 84, 94],
  [3, 7, -6, 78, 94],
  [2, 5, -4, 59, 94],
  [2, 1, -2, 49, 94],
  [2, -2, -1, 42, 96],
  [0, 1, -4],
  [0, 0, -2],
  [0, -1, -1],
  [4, 1, -1],
  [4, -5, 1],
  [4, -9, 2],
  [4, -12, 2],
  [4, -13, 1],
  [4, -12, 0],
  [4, -10, -2],
  [4, -6, -5],
  [5, -6, 2],
  [5, -4, -1],
  [5, -2, -3],
  [5, 0, -1],
  [5, 0, 2],
  [0, 0, -4],
];

const clamp = (x) => Math.min(1, Math.max(0, x));
const width = 416,
  height = 320;
for (const [name, keys] of Object.entries(poses)) {
  const file = "art-source/motion/" + name;
  const source = execFileSync(
    "ffmpeg",
    ["-loglevel", "error", "-i", file + "-poses.webp", "-f", "rawvideo", "-pix_fmt", "rgba", "-"],
    { maxBuffer: 8 << 20 },
  );
  const frames = Buffer.alloc(width * height * 4 * motion.length);
  for (const [frame, [key, shift, rise, reach, lift]] of motion.entries()) {
    const [back, front, floor, gloveX, gloveY, scale] = keys[key];
    const center = (back + front) / 2;
    const glove = (gloveX - center) * scale + shift;
    const stretch = reach === undefined ? 0 : glove - reach;
    const adjust = lift === undefined ? 0 : (floor - gloveY) * scale + rise - lift;
    for (let row = 0; row < height; row++) {
      const y = 154 - row / 2;
      const torso = clamp((y - 18) / 54);
      for (let col = 0; col < width; col++) {
        const x = col / 2 - 88;
        // Only stretch the exposed forearm. Keep the glove at its drawn size.
        const arm = reach === undefined ? 0 : clamp((x - 26) / (reach - 36)) * clamp((y - 62) / 16);
        const bodyX = center + (x - shift + arm * stretch) / scale;
        const legX = center + (x * (front - back)) / 92;
        const u = Math.round(legX + torso * (bodyX - legX));
        const v = Math.round(floor - (y - rise * torso + adjust * arm) / scale);
        if (u < 0 || u >= 512 || v < 0 || v >= 512) continue;
        const pixel = ((v + Math.floor(key / 3) * 512) * 1536 + u + (key % 3) * 512) * 4;
        if (source[pixel + 3] < 128) continue;
        const dest = ((frame * height + row) * width + col) * 4;
        frames.writeUInt32LE(source.readUInt32LE(pixel), dest);
      }
    }
  }
  execFileSync(
    "ffmpeg",
    [
      "-loglevel",
      "error",
      "-y",
      "-f",
      "rawvideo",
      "-pixel_format",
      "rgba",
      "-video_size",
      width + "x" + height,
      "-framerate",
      "20",
      "-i",
      "-",
      "-filter_complex",
      "split[a][b];[a]palettegen[p];[b][p]paletteuse=dither=none",
      "-loop",
      "0",
      file + ".gif",
    ],
    { input: frames },
  );
}
