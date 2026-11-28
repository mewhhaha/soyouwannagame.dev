// Every file in ./demos is one demo. The page shows the same file as its source code.
import type { Demo } from "./engine/runner";

const modules = import.meta.glob<{ default: Demo }>("./demos/*.ts", { eager: true });
const sources = import.meta.glob<string>("./demos/*.ts", { query: "?raw", import: "default" });
const helpers = import.meta.glob<string>("./engine/{engine,scene,platform,topdown}.ts", {
  query: "?raw",
  import: "default",
});

const idOf = (path: string) => path.slice(path.lastIndexOf("/") + 1, -3);

export const DEMOS: Record<string, Demo> = Object.fromEntries(
  Object.entries(modules).map(([path, m]) => [idOf(path), m.default]),
);

export const sourceFile = (id: string) => `src/demos/${id}.ts`;
export async function loadSource(id: string): Promise<string> {
  const load = sources[`./demos/${id}.ts`];
  if (!load) throw new Error(`No demo called ${id}`);
  return load();
}
export const helperFiles = Object.keys(helpers).map((p) => `src/engine/${idOf(p)}.ts`);
