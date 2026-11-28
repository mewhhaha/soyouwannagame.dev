import { createRootRoute, createRoute, createRouter, notFound } from "@tanstack/solid-router";
import { areaById, byId, type AreaId } from "./data/terms";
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

const watch = createRoute({
  getParentRoute: () => root,
  path: "/watch/$id",
  validateSearch: (s: Record<string, unknown>): { code?: boolean } =>
    s.code === true || s.code === "true" ? { code: true } : {},
  beforeLoad: ({ params }) => {
    if (!byId[params.id]) throw notFound();
  },
  component: Watch,
});

export const router = createRouter({
  routeTree: root.addChildren([feed, results, watch]),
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
