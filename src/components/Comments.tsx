import { onSettled } from "solid-js";

// Comments are GitHub Discussions threads, one per word, shown through giscus.
const GISCUS = {
  "data-repo": "mewhhaha/soyouwannagame.dev",
  "data-repo-id": "R_kgDOV_Esgg",
  "data-category": "Announcements",
  "data-category-id": "DIC_kwDOV_Esgs4DMKhv",
  "data-mapping": "specific",
  "data-strict": "1",
  "data-reactions-enabled": "1",
  "data-emit-metadata": "0",
  "data-input-position": "top",
  "data-theme": "preferred_color_scheme",
  "data-lang": "en",
  "data-loading": "lazy",
};

export function Comments(props: { thread: string; title: string }) {
  let host: HTMLDivElement | undefined;
  onSettled(() => {
    if (!host) return;
    const script = document.createElement("script");
    script.src = "https://giscus.app/client.js";
    script.async = true;
    script.crossOrigin = "anonymous";
    for (const [k, v] of Object.entries(GISCUS)) script.setAttribute(k, v);
    script.setAttribute("data-term", props.thread);
    host.append(script);
    return () => host?.replaceChildren();
  });
  return (
    <section class="comments" aria-labelledby="comments-title">
      <h2 id="comments-title">Comments</h2>
      <p class="comments-note">
        Ask a question about {props.title} or share how you used it. Comments use your GitHub account.
      </p>
      <div class="giscus" ref={(el) => (host = el)} />
    </section>
  );
}
