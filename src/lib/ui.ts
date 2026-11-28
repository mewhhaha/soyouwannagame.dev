import { createSignal } from "solid-js";

// Client-only UI preferences, remembered across visits.
const stored = (key: string) => localStorage.getItem(key) === "1";
const remember = (key: string, v: boolean) => localStorage.setItem(key, v ? "1" : "0");

const [guideCollapsed, setGuideCollapsedRaw] = createSignal(stored("guide-collapsed"));
const [theater, setTheaterRaw] = createSignal(stored("theater"));
const [captions, setCaptionsRaw] = createSignal(stored("captions"));

export { captions, guideCollapsed, theater };
export const setCaptions = (v: boolean) => (setCaptionsRaw(v), remember("captions", v));
export const setGuideCollapsed = (v: boolean) => (setGuideCollapsedRaw(v), remember("guide-collapsed", v));
export const setTheater = (v: boolean) => (setTheaterRaw(v), remember("theater", v));

/** Width at which the full guide fits beside the content. */
export const WIDE = "(min-width: 82rem)";
