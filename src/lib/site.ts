import { isServer, useHead, type HeadTag } from "@solidjs/web";

export const SITE = "So you wanna gamedev";
export const ORIGIN = "https://soyouwannagame.dev";
export const REPO = "https://github.com/mewhhaha/soyouwannagame.dev";
export const DEFAULT_DESCRIPTION =
  "Why does my jump feel floaty? Why do my shadows have stripes? Why don’t my hits land? Live, playable answers from the games that solved it, with the code behind every demo and links to Godot and Unity.";
export const blob = (path: string) => `${REPO}/blob/main/${path}`;

export const reducedMotion = () =>
  !isServer && typeof matchMedia === "function" && matchMedia("(prefers-reduced-motion: reduce)").matches;

export interface PageHeadOptions {
  title?: string;
  description?: string;
  ogTitle?: string;
  ogDescription?: string;
  ogImage?: string;
  author?: string;
  canonical?: string;
}

/** Keep document title and social/SEO metadata in sync during SSR and client navigation. */
export function usePageHead(meta: () => PageHeadOptions) {
  useHead(() => {
    const m = meta();
    const title = m.title ? `${m.title} | ${SITE}` : `${SITE}: why does my game feel wrong?`;
    const description = m.description ?? DEFAULT_DESCRIPTION;
    const tags: HeadTag[] = [
      { tag: "title", props: { children: title } },
      { tag: "meta", props: { name: "description", content: description } },
      { tag: "meta", props: { property: "og:title", content: m.ogTitle ?? (m.title || SITE) } },
      { tag: "meta", props: { property: "og:description", content: m.ogDescription ?? description } },
    ];
    if (m.author) tags.push({ tag: "meta", props: { name: "author", content: m.author } });
    if (m.ogImage) tags.push({ tag: "meta", props: { property: "og:image", content: m.ogImage } });
    if (m.canonical) tags.push({ tag: "link", props: { rel: "canonical", href: ORIGIN + m.canonical } });
    return tags;
  });
}
