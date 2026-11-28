# So you wanna gamedev

Game dev words you can see. Every word is a live pixel demo you can play with, the code that draws it, and links to the matching Godot and Unity docs.

https://mewhhaha.github.io/soyouwannagame.dev/

## Develop

```sh
npm install
npm run dev
```

`npm run build` type-checks, builds, and writes one HTML file per page into `dist` so GitHub Pages can serve deep links.

## Where things live

- `src/demos/*.ts`: one file per demo. The watch page shows this exact file as the demo's code.
- `src/engine/`: the tiny drawing engine the demos share (`engine.ts`, `scene.ts`) and the animation loop (`runner.ts`).
- `src/data/terms.ts`: the words, their explanations and controls. `src/data/engines.ts`: Godot and Unity links.
- `src/routes/`: the feed, search results and watch pages.

Built with Solid 2, TanStack Router and Vite. Comments are GitHub Discussions threads shown with giscus.
