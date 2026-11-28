import {
  createRootRouteWithContext,
  createRoute,
  createRouter,
  notFound,
  type RouterHistory,
} from "@tanstack/solid-router";
import { playlistById } from "./data/playlists";
import { areaById, byId, demoOf, type AreaId } from "./data/terms";
import type { CommentsLoadResult } from "./lib/comments";
import { loadSource } from "./lib/demoSource";
import { highlight } from "./lib/highlight";
import { Feed } from "./routes/Feed";
import { Layout, NotFound } from "./routes/Layout";
import { PlaylistIndex, PlaylistPage } from "./routes/Playlists";
import { Results } from "./routes/Results";
import { Watch } from "./routes/Watch";

export interface RouterContext {
  loadComments: (video: string) => Promise<CommentsLoadResult>;
}

const root = createRootRouteWithContext<RouterContext>()({
  component: Layout,
  notFoundComponent: NotFound,
});

const feed = createRoute({
  getParentRoute: () => root,
  path: "/",
  validateSearch: (s: Record<string, unknown>): { area?: AreaId; list?: "saved" } => ({
    ...(typeof s.area === "string" && areaById[s.area] ? { area: s.area as AreaId } : {}),
    ...(s.list === "saved" ? { list: "saved" as const } : {}),
  }),
  component: Feed,
});

const results = createRoute({
  getParentRoute: () => root,
  path: "/results",
  validateSearch: (s: Record<string, unknown>): { q?: string } =>
    typeof s.q === "string" && s.q.trim() ? { q: s.q } : {},
  component: Results,
});

const playlists = createRoute({ getParentRoute: () => root, path: "/playlists", component: PlaylistIndex });
const playlist = createRoute({
  getParentRoute: () => root,
  path: "/playlist/$id",
  component: PlaylistPage,
  beforeLoad: ({ params }) => {
    if (!playlistById.has(params.id)) throw notFound();
  },
});

const watch = createRoute({
  getParentRoute: () => root,
  path: "/watch/$id",
  validateSearch: (s: Record<string, unknown>): { code?: boolean; playlist?: string } => ({
    ...(s.code === true || s.code === "true" ? { code: true } : {}),
    ...(typeof s.playlist === "string" && playlistById.has(s.playlist) ? { playlist: s.playlist } : {}),
  }),
  loaderDeps: ({ search }) => ({ code: !!search.code }),
  beforeLoad: ({ params }) => {
    if (!byId[params.id]) throw notFound();
  },
  loader: async ({ params, deps, context }) => {
    const term = byId[params.id]!;
    const [comments, codeHtml] = await Promise.all([
      context.loadComments(params.id),
      deps.code ? loadSource(demoOf(term)).then(highlight) : Promise.resolve(undefined),
    ]);
    return { comments, codeHtml };
  },
  component: Watch,
});

const routeTree = root.addChildren([feed, results, playlists, playlist, watch]);

export function createAppRouter(options: { history?: RouterHistory; context: RouterContext }) {
  return createRouter({
    routeTree,
    history: options.history,
    context: options.context,
    basepath: import.meta.env.BASE_URL,
    trailingSlash: "preserve",
    defaultPreload: "intent",
    defaultViewTransition: true,
    scrollRestoration: true,
    defaultNotFoundComponent: NotFound,
  });
}

export type AppRouter = ReturnType<typeof createAppRouter>;

declare module "@tanstack/solid-router" {
  interface Register {
    router: AppRouter;
  }
}
