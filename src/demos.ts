import { gooseDemo, isEngineReady, loadEngine } from "./engine/goose";
import type { Demo } from "./engine/runner";
import { DEMO_IDS, loadSource, sourceFile } from "./lib/demoSource";

export const DEMOS: Record<string, Demo> = Object.fromEntries(DEMO_IDS.map((id) => [id, gooseDemo(id)]));
export { isEngineReady, loadEngine, loadSource, sourceFile };
