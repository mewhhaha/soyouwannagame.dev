import { gooseDemo } from "./engine/goose";
import type { Demo } from "./engine/runner";

const sources = import.meta.glob<string>(["./demos/*.goose", "!./demos/stage.goose"], {
  query: "?raw",
  import: "default",
});
export const DEMOS: Record<string, Demo> = Object.fromEntries(
  Object.keys(sources).map((path) => {
    const id = path.split("/").pop()!.slice(0, -6).replaceAll("_", "-");
    return [id, gooseDemo(id)];
  }),
);
export const sourceFile = (id: string) => `src/demos/${id.replaceAll("-", "_")}.goose`;
export function loadSource(id: string): Promise<string> {
  const load = sources["." + sourceFile(id).slice(3)];
  if (!load) throw new Error(`No demo called ${id}`);
  return load();
}
