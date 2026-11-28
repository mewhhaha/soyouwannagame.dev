# So you wanna gamedev

Game dev words you can see. Every word is a live pixel demo you can play with, the code that draws it, and links to the matching Godot and Unity docs.

https://soyouwannagame.dev/

## Develop

```sh
pnpm install
pnpm run dev
```

`pnpm run build` type-checks, builds, and writes one HTML file per page into the Cloudflare build output for deep links on Cloudflare Workers.

## Where things live

- `src/demos/*.ts`: one file per demo. The watch page shows this exact file as the demo's code.
- `src/engine/`: the tiny drawing engine the demos share (`engine.ts`, `scene.ts`) and the animation loop (`runner.ts`).
- `src/data/terms.ts`: the words, their explanations and controls. `src/data/engines.ts`: Godot and Unity links.
- `src/routes/`: the feed, search results and watch pages.

Built with Solid 2, TanStack Router and Vite.

GitHub Actions checks the build on pushes to `main`. To publish through Cloudflare,
connect this repository to the existing `soyouwannagame` Worker, select `main` as
the production branch, and disable non-production branch builds. The repository pins Node 26 and pnpm 12. Use
`pnpm run build` as the build command, and `pnpm exec cf deploy --prebuilt --mode production` as the deploy command.

Video comments use giscus and GitHub sign-in. Each video ID maps to a thread in
the repository's Announcements discussion category.

Use `@mewhhaha/typeclasses` for server-side logic added to the Worker.
