# So you wanna gamedev

Game dev words you can see. Every word is a live pixel demo you can play with, the code that draws it, and links to the matching Godot and Unity docs.

https://soyouwannagame.dev/

## Develop

```sh
pnpm install
pnpm run dev
```

`pnpm run build` type-checks, builds, and writes one HTML file per page into the Cloudflare build output for deep links on Cloudflare Workers.

The Vite build compiles the lessons with `goosew v2026.4-7`. Linux x64 builds can fetch the checksum-pinned compiler automatically. On other platforms install the matching release on PATH.

## Where things live

- `src/demos/*.goose`: one Goose source file per demo, plus shared canvas declarations in `stage.goose`. The player runs the Wasm compiled from the source shown under each lesson. Run `goosew guide` for the language reference.
- `src/engine/`: the tiny drawing engine the demos share (`engine.ts`, `scene.ts`) and the animation loop (`runner.ts`).
- `src/data/terms.ts`: the words, their explanations and controls. `src/data/engines.ts`: Godot and Unity links.
- `src/routes/`: the feed, search results and watch pages.

Built with Solid 2, TanStack Router and Vite.

GitHub Actions checks the build on pushes to `main`. To publish through Cloudflare,
connect this repository to the existing `soyouwannagame` Worker, select `main` as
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
