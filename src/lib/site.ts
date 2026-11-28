import { createEffect } from "solid-js";

export const SITE = "So you wanna gamedev";
export const REPO = "https://github.com/mewhhaha/soyouwannagame.dev";
export const blob = (path: string) => `${REPO}/blob/main/${path}`;

export const reducedMotion = () => matchMedia("(prefers-reduced-motion: reduce)").matches;

/** Keep document.title in sync with a reactive title. */
export function useTitle(title: () => string) {
  createEffect(title, (t) => {
    document.title = t ? `${t} | ${SITE}` : `${SITE}: game dev words you can see`;
  });
}
