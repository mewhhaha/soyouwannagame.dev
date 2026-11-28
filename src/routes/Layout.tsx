import { Link, Outlet } from "@tanstack/solid-router";
import { GitHubIcon, Mark } from "../components/Icons";
import { SearchBox } from "../components/SearchBox";
import { REPO } from "../lib/site";

export function Layout() {
  return (
    <>
      <a class="skip" href="#main">
        Skip to content
      </a>
      <header class="topbar">
        <Link to="/" class="brand" aria-label="So you wanna gamedev, home">
          <Mark />
          <span class="brand-name">so you wanna gamedev</span>
        </Link>
        <SearchBox />
        <a class="icon-button" href={REPO} aria-label="Source on GitHub">
          <GitHubIcon />
        </a>
      </header>
      <main id="main" tabindex="-1">
        <Outlet />
      </main>
      <footer class="foot">
        <p>Every preview is drawn live in your browser. The code behind each one is on its page.</p>
      </footer>
    </>
  );
}

export function NotFound() {
  return (
    <div class="empty">
      <h1>This page doesn't exist</h1>
      <p>Search for a word above, or go back to all of them.</p>
      <Link to="/" class="button">
        Show all words
      </Link>
    </div>
  );
}
