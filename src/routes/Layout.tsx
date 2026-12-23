import { httpStatus } from "@solidjs/web";
import { Link, Outlet, useRouterState } from "@tanstack/solid-router";
import { createSignal, onSettled } from "solid-js";
import { Guide, MiniGuide } from "../components/Guide";
import { CloseIcon, GitHubIcon, Mark, MenuIcon, PlusIcon } from "../components/Icons";
import { SearchBox } from "../components/SearchBox";
import { usePrefs, WIDE } from "../lib/prefs";
import { REPO, usePageHead } from "../lib/site";

function Logo() {
  return (
    <Link
      to="/"
      search={{ area: undefined, list: undefined }}
      class="logo"
      aria-label="So you wanna gamedev, home"
    >
      <Mark />
      <span class="logo-name">
        soyouwannagame<span>.dev</span>
      </span>
    </Link>
  );
}

export function Layout() {
  const { guideCollapsed, setGuideCollapsed } = usePrefs();
  const watching = useRouterState({
    select: (s) => (s.resolvedLocation ?? s.location).pathname.includes("/watch/"),
  });
  const [drawerOpen, setDrawerOpen] = createSignal(false);
  let drawer: HTMLDialogElement | undefined;

  const openDrawer = () => {
    drawer?.showModal();
    setDrawerOpen(true);
  };
  const closeDrawer = () => drawer?.close();
  const menu = () => {
    if (!watching() && matchMedia(WIDE).matches) setGuideCollapsed(!guideCollapsed());
    else openDrawer();
  };

  // Light dismiss where <dialog closedby> isn't supported yet.
  onSettled(() => {
    if (!drawer || "closedBy" in HTMLDialogElement.prototype) return;
    const d = drawer;
    const outside = (e: PointerEvent) => {
      const r = d.querySelector(".drawer-sheet")!.getBoundingClientRect();
      return e.clientX > r.right || e.clientX < r.left || e.clientY < r.top || e.clientY > r.bottom;
    };
    let pressedOutside = false;
    const down = (e: PointerEvent) => (pressedOutside = outside(e));
    const up = (e: PointerEvent) => pressedOutside && outside(e) && d.close();
    d.addEventListener("pointerdown", down);
    d.addEventListener("pointerup", up);
    return () => (d.removeEventListener("pointerdown", down), d.removeEventListener("pointerup", up));
  });

  return (
    <div class={["app", { watching: watching(), collapsed: guideCollapsed() }]}>
      <a class="skip" href="#main">
        Skip to content
      </a>
      <header class="masthead">
        <div class="masthead-start">
          <button
            type="button"
            class="icon-button"
            aria-label="Menu"
            aria-controls="drawer"
            aria-expanded={drawerOpen() ? "true" : "false"}
            onClick={menu}
          >
            <MenuIcon />
          </button>
          <Logo />
        </div>
        <SearchBox />
        <div class="masthead-end">
          <a class="pill-button create" href={`${REPO}/issues/new?title=Lesson%20suggestion%3A%20`}>
            <PlusIcon />
            <span>Suggest</span>
          </a>
          <a class="icon-button" href={REPO} aria-label="Source on GitHub">
            <GitHubIcon />
          </a>
        </div>
      </header>

      <aside class="side">
        <div class="side-full">
          <Guide />
        </div>
        <div class="side-mini">
          <MiniGuide />
        </div>
      </aside>

      <dialog
        id="drawer"
        class="drawer"
        aria-label="Menu"
        closedby="any"
        ref={(d) => (drawer = d)}
        onClose={() => setDrawerOpen(false)}
      >
        <div class="drawer-sheet">
          <div class="drawer-head">
            <button type="button" class="icon-button" aria-label="Close menu" autofocus onClick={closeDrawer}>
              <CloseIcon />
            </button>
            <Logo />
          </div>
          <Guide onPick={closeDrawer} />
        </div>
      </dialog>

      <main id="main" tabindex="-1">
        <Outlet />
      </main>
    </div>
  );
}

export function NotFound() {
  httpStatus(404);
  usePageHead(() => ({ title: "Page not found" }));
  return (
    <div class="empty">
      <h1>This page isn't available</h1>
      <p>The lesson may have moved, or the link is mistyped. Search for it above, or browse every lesson.</p>
      <Link to="/" search={{ area: undefined, list: undefined }} class="pill-button dark">
        Go to home
      </Link>
    </div>
  );
}
