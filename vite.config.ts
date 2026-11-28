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
    solid({
      ssr: true,
      start: {
        externalServer: true,
        renderMode: "async",
        app: "src/App.tsx",
        document: "src/Document.tsx",
        serverRenderSetup: "src/server-render.tsx",
        clientSetup: "src/client-setup.ts",
      },
    }),
    cloudflare(),
  ],
  build: { target: "es2023" },
});
