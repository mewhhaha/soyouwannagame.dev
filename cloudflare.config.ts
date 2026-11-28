import { defineConfig } from "cf/config";

export default defineConfig({
  worker: {
    name: "soyouwannagame",
    compatibilityDate: "2026-11-28",
    domains: ["soyouwannagame.dev"],
    workersDev: false,
    previewUrls: false,
    assets: { notFoundHandling: "404-page" },
  },
});
