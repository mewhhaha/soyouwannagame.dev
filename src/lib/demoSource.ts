const sources = import.meta.glob<string>(
  [
    "../demos/*.goose",
    "!../demos/stage.goose",
    "!../demos/kit.goose",
    "!../demos/diorama.goose",
    "!../demos/sparring.goose",
  ],
  {
    query: "?raw",
    import: "default",
  },
);

export const DEMO_IDS = Object.keys(sources).map((path) =>
  path.split("/").pop()!.slice(0, -6).replaceAll("_", "-"),
);

export const sourceFile = (id: string) => `src/demos/${id.replaceAll("-", "_")}.goose`;

export function loadSource(id: string): Promise<string> {
  const load = sources[`../demos/${id.replaceAll("-", "_")}.goose`];
  if (!load) throw new Error(`No demo called ${id}`);
  return load();
}
