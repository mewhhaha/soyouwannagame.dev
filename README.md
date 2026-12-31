# So you wanna gamedev

Play with the timing of a jump, compare two lighting models or slow down a hit to see why it lands. Each lesson pairs an interactive demo with a captioned breakdown, the code that runs it and links to the relevant Godot and Unity docs. Game references identify the inspiration for each example.

https://soyouwannagame.dev/

## Develop

```sh
pnpm install
pnpm run dev
```

`pnpm run build` type-checks and builds the client assets and SSR Worker bundle into the Cloudflare build output.

The Vite build compiles the lessons with `goosew v2026.4-7`. Linux x64 builds can fetch the checksum-pinned compiler automatically. On other platforms install the matching release on PATH.

## Where things live

- `src/demos/*.goose`: one Goose source file per demo, plus shared canvas declarations in `stage.goose` and the playable-lesson kit (fixed-step clock, keyboard or replay input, platformer bodies) in `kit.goose`. The player runs the Wasm compiled from the source shown under each lesson. Run `goosew guide` for the language reference.
- `src/engine/`: the tiny drawing engine the demos share (`engine.ts`, `scene.ts`) and the animation loop (`runner.ts`).
  The physical material lessons (honey, glass, paper, clay, fur, sheet metal, wax and bubbles) share the table, lights, shadows and mesh builders in `tabletop.goose`. They also share its growable lists: each growable global takes a slice of the Wasm memory, and a few more of them stop every lesson from starting. Add their ids to `src/data/materials.ts`.
  The lessons about showing rules in the world share a poseable hero, front-lit and first-person cameras in `wayfarer.goose`. A lesson fills in a `Pose` and the hero is drawn from it. Add their ids to `src/data/wayfarer.ts`.
  The fifty lessons from games (playlist `fifty-from-games`) share their trees, houses, cars, people, on-screen counters and dice in `playset.goose`.
  Every lesson's global arrays share one fixed Wasm memory too. If all lessons abort with `activation stack exhausted`, the newest arrays took the last of it: make them smaller.
  Lessons whose scene stands still can store its shapes and shadows with `keep_pass` in `stage.goose` and redo only the moving light each frame, as `flat_to_finished.goose` does.
  Lessons that draw with the GPU render at the size the stage is shown, and `pace.ts` lowers that on devices that can't keep up. Lessons about single pixels are listed in `EXACT` in `goose.ts` and always keep a whole multiple of their size.
- `src/data/terms.ts`: the lessons, their explanations, controls and the game each one comes from. `src/data/playlists.ts`: game and theme playlists. `src/data/engines.ts`: Godot and Unity links.
- `src/routes/`: the feed, search results and watch pages.

Playable lessons set `play` in `terms.ts`; their demos read the keyboard through `kit.goose` and fall back to a deterministic replay when nobody is playing.

### Rebuilding lesson art

The normal build uses the checked-in assets. Run these commands from the repo root with Python 3 and Pillow installed.

- `blender -b --factory-startup --python-exit-code 1 -P scripts/sluice.py` builds the [spillway and walker](art-source/sluice/ThirdShift.blend) and exports the hall, lamp and 32 walking poses to `sluice.bin`. The [lighting lesson](src/demos/dramatic_lighting.goose) steers the lamp and draws the scene from both the lamp and camera.
- `blender -b --factory-startup --python-exit-code 1 -P scripts/sunspire.py` builds the [fox courier and run cycle](art-source/sunspire/Bracken.blend) and packs the indexed mesh and joint animation into `bracken.bin`. [Pixelated 3D](src/demos/pixelated_3d.goose) and the [CRT waterfall](src/demos/moonvale.goose) share the [renderer](src/demos/sunspire.goose).
- For Painted Isometric, `python3 -B scripts/quayside.py` bakes the café surface map from planes traced in painting coordinates. `python3 -B scripts/lamplighter.py` sculpts the [porter](art-source/quay/Porter.blend) and packs his indexed mesh into `porter.png`. It needs `bpy`, NumPy, SciPy and scikit-image from pip. It also writes the mesh sizes into the [lesson](src/demos/painted_isometric.goose), which animates the 25 vertex groups in the browser.
- `python3 -B scripts/brook.py` builds the indexed koi pool, mountain valley, maple rapids and meadow creek meshes under `src/engine/art/meshes/`. These four lessons share [a WebGL renderer](src/demos/brook.goose). The 96 × 72 riverbed and water grids must come first in each mesh. The browser supplies their heights and current at runtime.
- `python3 -B scripts/landscapes.py` builds the snow depth and water shading meshes.
- `python3 -B scripts/courses.py` builds the five race courses, floating islands and articulated models. Both scripts write vertex data to lossless PNGs under `public/art/meshes/` and update vertex counts in the Goose sources. The six course lessons share the cameras, shadows and animation shaders in `src/demos/diorama.goose`.
- `python3 -B scripts/motion.py` draws the side-view characters and effects as animated GIFs in `art-source/motion/`. It decodes each exposure with transparency and packs lossless WebP strips into `src/engine/art/` and `public/art/motion/`. Use `--split-only` to preserve hand-edited GIFs. The eight run exposures play in order. Vault exposures are indexed by the action names in `stage.goose` so a jump can change direction or land at any time.
- `python3 -B scripts/regiment.py` draws the [three regiments](art-source/regiment/) as eight-frame GIFs and packs them into `regiment.png`. Each regiment has sixteen views of three infantry walks, a standing pose and a marching standard bearer. Infantry and standard bearers have their own guard poses, and the banner animates separately. `python3 -B scripts/marchfield.py` also needs NumPy and rebuilds the meadow, indexed scenery, foliage cutouts and packed noise texture for [Regiment formation](src/demos/regiment_formation.goose). The red and green channels of `march-noise.png` supply adjacent slices of the smoke volume. The blue channel supplies surface grit.
- `python3 -B scripts/sparring.py` runs `scripts/fighters.mjs` with Node and FFmpeg to animate the GPT Image pose sheets in `art-source/motion/`. It saves each fighter and the impact spark as a GIF, then splits them into lossless WebP frame sheets. Use `--split-only` after editing a GIF. Hit stop and hitboxes share the poses in `sparring.goose`.
- Open [Yura.blend](art-source/yura/Yura.blend) and press F12 to render the Anime 3D portrait at frame 34 in Cycles. The [character sheet and skyline](art-source/yura/prompts.md) are packed into the file. Scrub frames 1–216 to follow the turn, the crane’s flight and the catch. At 27 fps, holding each of 72 poses for three frames gives an eight-second loop.
  - `blender -b --factory-startup -t 6 --python-exit-code 1 -P scripts/yura.py` rebuilds the model from scratch with Blender 5.3.1. Save manual edits separately before rebuilding. Set `CHECK_YURA` to an output directory for clay and textured views. [The studio script](scripts/yura_studio.py) sets up the camera, cel materials, ink and lighting.
  - [The mesh exporter](scripts/yura_mesh.py) writes two files under `src/engine/art/meshes/`. The indexed mesh, camera, head orientation and lighting cues live in `yura.bin`. The lossless `yura.png` holds the transforms, lip shapes and palette. Commit both files with the generated offsets in [anime_3d.goose](src/demos/anime_3d.goose). Vite fingerprints both URLs so a cached pose texture stays paired with its geometry.
  - The browser draws only the surfaces needed for each shot and adds interactive lighting, focus changes, dialogue captions and the crane’s trail. Turn off **Hold poses** to interpolate between keys. Choose **Inspect model** for the complete character, then pause and drag to rotate any pose.
- `python3 -B scripts/warder.py` generates the 64 × 64 mail, leather and steel textures for Physics Sword. The lesson loads the original face from `public/art/meshes/warder-face.webp` and places it in the first tile at runtime.
- `python3 -B scripts/camera_model.py` generates the Lumen mesh with smooth normals, the lens and dial markings, group bounds and vertex counts. The markings use DejaVu Sans Bold (`DejaVuSans-Bold.ttf`). The exploded view uses those bounds to keep the parts in frame as you rotate.

With `pnpm run dev` running, use `node scripts/covers.mjs http://localhost:5173 --gallery [id ...]` to capture the live demos into `public/covers/<id>.webp`. The gallery uses the scene times in `scripts/cover-times.json`, with 2.5 seconds as the default. Omit `--gallery` to capture a watch page with custom timing or keyboard input.

Built with Solid 2, TanStack Router and Vite.

Cloudflare Workers Builds handles building and publishing on pushes to `main`. Connect this repository to the existing `soyouwannagame` Worker, select `main` as
the production branch, and disable non-production branch builds. The repository pins Node 26 and pnpm 12. Use
`pnpm run build` as the build command, and `pnpm exec cf deploy --prebuilt --mode production` as the deploy command.

## Video comments

The Worker handles GitHub OAuth and stores comments and hashed session tokens in D1.
Each video has its own public thread. Sign-in requests public GitHub identity and
uses an HTTP-only session cookie. The GitHub access token is used only to read the profile.

Register a GitHub OAuth app with homepage `https://soyouwannagame.dev` and callback
`https://soyouwannagame.dev/api/auth/callback`. Set `GITHUB_CLIENT_ID` and
`GITHUB_CLIENT_SECRET` as runtime secrets on the Worker before deploying.

Use a separate GitHub OAuth app for local development with the callback on your
local dev origin. Put the two credentials in `.dev.vars`. Initialize local D1 with
`pnpm exec cf d1 migrations apply f53ea2bc-6f30-47d7-9d48-47203ad4c141 --local`.
Production migrations live in `migrations/`; apply them to the same database ID
before publishing a change that needs them.
