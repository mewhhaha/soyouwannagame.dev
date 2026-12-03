export type MemoryState = { memory: WebAssembly.Memory | null; memory64: boolean; reserve: Function | null };
export type MemoryAccess = object;
export function createMemoryAccess(state: MemoryState): MemoryAccess;
