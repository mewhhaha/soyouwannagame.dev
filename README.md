# So you wanna gamedev

Answers to the complaints you hit while making a game: why does my jump feel floaty, why do my shadows have stripes, why don’t my hits land. Every lesson opens with the problem in your words, then shows the trick, effect or fix that answers it, often from a specific game, with a live pixel demo, the code that draws it, and links to the matching Godot and Unity docs.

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
- `src/data/terms.ts`: the lessons, their explanations, controls and the game each one comes from. `src/data/playlists.ts`: game and theme playlists. `src/data/engines.ts`: Godot and Unity links.
- `src/routes/`: the feed, search results and watch pages.

Playable lessons set `play` in `terms.ts`; their demos read the keyboard through `kit.goose` and fall back to a deterministic replay when nobody is playing.

Covers are captured from the live demos: with `pnpm run dev` running, `node scripts/covers.mjs http://localhost:5173 [id ...]` writes `public/covers/<id>.webp`.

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
