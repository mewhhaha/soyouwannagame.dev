import { execFileSync } from "node:child_process";
import { cloudflare } from "@cloudflare/vite-plugin";
import solid from "@solidjs/vite-plugin";
import { defineConfig } from "vite";

export default defineConfig({
  plugins: [
    {
      name: "goose-lessons",
      config() {
        execFileSync(process.execPath, ["scripts/build-goose.mjs"], { stdio: "inherit" });
      },
      handleHotUpdate({ file }) {
        if (file.endsWith(".goose"))
          execFileSync(process.execPath, ["scripts/build-goose.mjs"], { stdio: "inherit" });
      },
    },
    solid(),
    cloudflare(),
    {
      name: "prerender-watch-pages",
      applyToEnvironment: (environment) => environment.name === "client",
      writeBundle({ dir }) {
        if (!dir) throw new Error("Prerendering requires an output directory.");
        execFileSync(process.execPath, ["scripts/prerender.mjs", dir], { stdio: "inherit" });
      },
    },
  ],
  build: { target: "es2023" },
});
