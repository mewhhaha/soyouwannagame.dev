import { createMemo, createSignal } from "solid-js";

// Words the reader saved for later, kept in this browser only.
const KEY = "saved-words";
const read = (): string[] => {
  try {
    const v = JSON.parse(localStorage.getItem(KEY) ?? "[]");
    return Array.isArray(v) ? v.filter((x) => typeof x === "string") : [];
  } catch {
    return [];
  }
};
const [saved, setSaved] = createSignal<string[]>(read());

export { saved };
export const savedSet = createMemo(() => new Set(saved()));
export function toggleSaved(id: string) {
  const next = saved().includes(id) ? saved().filter((x) => x !== id) : [id, ...saved()];
  setSaved(next);
  localStorage.setItem(KEY, JSON.stringify(next));
}
