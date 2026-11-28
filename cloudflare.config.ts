import { bindings, defineConfig } from "cf/config";

export default defineConfig({
  worker: {
    name: "soyouwannagame",
    entrypoint: "./worker/index.ts",
    env: {
      DB: bindings.d1({ id: "f53ea2bc-6f30-47d7-9d48-47203ad4c141" }),
      GITHUB_CLIENT_ID: bindings.secret(),
      GITHUB_CLIENT_SECRET: bindings.secret(),
    },
    compatibilityDate: "2026-11-28",
    domains: ["soyouwannagame.dev"],
    workersDev: false,
    previewUrls: false,
    assets: {
      runWorkerFirst: ["/api/*"],
      htmlHandling: "none",
      notFoundHandling: "none",
    },
  },
});
