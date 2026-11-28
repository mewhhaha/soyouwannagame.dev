import { createRootRoute, createRoute, createRouter, notFound } from "@tanstack/solid-router";
import { areaById, byId, type AreaId } from "./data/terms";
import { playlistById } from "./data/playlists";
import { PlaylistIndex, PlaylistPage } from "./routes/Playlists";
import { Feed } from "./routes/Feed";
import { Layout, NotFound } from "./routes/Layout";
import { Results } from "./routes/Results";
import { Watch } from "./routes/Watch";

const root = createRootRoute({ component: Layout, notFoundComponent: NotFound });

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
  beforeLoad: ({ params }) => {
    if (!byId[params.id]) throw notFound();
  },
  component: Watch,
});

export const router = createRouter({
  routeTree: root.addChildren([feed, results, playlists, playlist, watch]),
  basepath: import.meta.env.BASE_URL,
  defaultViewTransition: true,
  scrollRestoration: true,
  defaultNotFoundComponent: NotFound,
});

declare module "@tanstack/solid-router" {
  interface Register {
    router: typeof router;
  }
}
