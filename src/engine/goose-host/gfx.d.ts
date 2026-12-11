import type { MemoryAccess } from "./memory.js";

/** The browser half of Goose's `gfx` module. The file itself is copied from the pinned compiler bundle at build time. */
export function createGfxImports(
  mem: MemoryAccess,
  options?: { canvas?: HTMLCanvasElement; onTitle?: (title: string) => void },
): { imports: Record<string, Function>; gfx: { close(): void } };
