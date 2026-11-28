import { isServer, type JSX } from "@solidjs/web";
import { createContext, createMemo, createSignal, onSettled, useContext, type Accessor } from "solid-js";
import { byId } from "../data/terms";

export interface InitialPrefs {
  guideCollapsed: boolean;
  theater: boolean;
  captions: boolean;
  saved: string[];
  hasUiCookie: boolean;
  hasSavedCookie: boolean;
}

const UI_COOKIE = "soyw_ui";
const SAVED_COOKIE = "soyw_saved";

function readCookie(header: string | null | undefined, name: string): string | undefined {
  if (!header) return undefined;
  for (const part of header.split(/;\s*/)) {
    if (!part.startsWith(name + "=")) continue;
    const raw = part.slice(name.length + 1);
    try {
      return decodeURIComponent(raw);
    } catch {
      return raw;
    }
  }
  return undefined;
}

function writeCookie(name: string, value: string) {
  if (isServer) return;
  const secure = location.protocol === "https:" ? "; Secure" : "";
  document.cookie = `${name}=${encodeURIComponent(value)}; Path=/; SameSite=Lax; Max-Age=31536000${secure}`;
}

function normalizeSaved(ids: readonly string[]): string[] {
  const seen = new Set<string>();
  const out: string[] = [];
  for (const id of ids) {
    if (typeof id === "string" && Object.hasOwn(byId, id) && !seen.has(id)) {
      seen.add(id);
      out.push(id);
    }
  }
  return out;
}

export function parsePrefsCookie(cookieHeader: string | null | undefined): InitialPrefs {
  const uiRaw = readCookie(cookieHeader, UI_COOKIE);
  const savedRaw = readCookie(cookieHeader, SAVED_COOKIE);
  const flags = new Set((uiRaw ?? "").split(",").filter(Boolean));
  const saved = savedRaw ? normalizeSaved(savedRaw.split(",").filter(Boolean)) : [];
  return {
    guideCollapsed: flags.has("guide"),
    theater: flags.has("theater"),
    captions: flags.has("captions"),
    saved,
    hasUiCookie: uiRaw !== undefined,
    hasSavedCookie: savedRaw !== undefined,
  };
}

export interface PrefsValue {
  guideCollapsed: Accessor<boolean>;
  setGuideCollapsed: (v: boolean) => void;
  theater: Accessor<boolean>;
  setTheater: (v: boolean) => void;
  captions: Accessor<boolean>;
  setCaptions: (v: boolean) => void;
  saved: Accessor<string[]>;
  savedSet: Accessor<Set<string>>;
  toggleSaved: (id: string) => void;
}

const PrefsContext = createContext<PrefsValue>();

export function PrefsProvider(props: { initial: InitialPrefs; children: JSX.Element }) {
  const [guideCollapsed, setGuideCollapsedRaw] = createSignal(props.initial.guideCollapsed);
  const [theater, setTheaterRaw] = createSignal(props.initial.theater);
  const [captions, setCaptionsRaw] = createSignal(props.initial.captions);
  const [saved, setSavedRaw] = createSignal<string[]>(props.initial.saved);
  const savedSet = createMemo(() => new Set(saved()));

  const persistUi = (next: { guideCollapsed: boolean; theater: boolean; captions: boolean }) => {
    const flags: string[] = [];
    if (next.guideCollapsed) flags.push("guide");
    if (next.theater) flags.push("theater");
    if (next.captions) flags.push("captions");
    writeCookie(UI_COOKIE, flags.join(","));
  };

  const setGuideCollapsed = (v: boolean) => {
    setGuideCollapsedRaw(v);
    persistUi({ guideCollapsed: v, theater: theater(), captions: captions() });
  };
  const setTheater = (v: boolean) => {
    setTheaterRaw(v);
    persistUi({ guideCollapsed: guideCollapsed(), theater: v, captions: captions() });
  };
  const setCaptions = (v: boolean) => {
    setCaptionsRaw(v);
    persistUi({ guideCollapsed: guideCollapsed(), theater: theater(), captions: v });
  };
  const toggleSaved = (id: string) => {
    if (!Object.hasOwn(byId, id)) return;
    const current = saved();
    const next = current.includes(id) ? current.filter((x) => x !== id) : [id, ...current];
    setSavedRaw(next);
    writeCookie(SAVED_COOKIE, next.join(","));
  };

  // One-time migration for returning visitors who had localStorage prefs before SSR cookies.
  onSettled(() => {
    try {
      if (!props.initial.hasUiCookie) {
        const g = localStorage.getItem("guide-collapsed") === "1";
        const t = localStorage.getItem("theater") === "1";
        const c = localStorage.getItem("captions") === "1";
        if (g || t || c) {
          setGuideCollapsedRaw(g);
          setTheaterRaw(t);
          setCaptionsRaw(c);
          persistUi({ guideCollapsed: g, theater: t, captions: c });
        }
      }
      if (!props.initial.hasSavedCookie) {
        const raw = localStorage.getItem("saved-words");
        if (raw) {
          const parsed = JSON.parse(raw);
          if (Array.isArray(parsed)) {
            const migrated = normalizeSaved(parsed);
            if (migrated.length) {
              setSavedRaw(migrated);
              writeCookie(SAVED_COOKIE, migrated.join(","));
            }
          }
        }
      }
    } catch {
      /* Storage access is optional. */
    }
  });

  const value: PrefsValue = {
    guideCollapsed,
    setGuideCollapsed,
    theater,
    setTheater,
    captions,
    setCaptions,
    saved,
    savedSet,
    toggleSaved,
  };

  return <PrefsContext value={value}>{props.children}</PrefsContext>;
}

export function usePrefs(): PrefsValue {
  return useContext(PrefsContext);
}

/** Width at which the full guide fits beside the content. */
export const WIDE = "(min-width: 82rem)";
