import solid from "@solidjs/vite-plugin";
import { defineConfig } from "vite";

export default defineConfig({
  base: "/soyouwannagame.dev/",
  plugins: [solid()],
  build: { target: "es2023" },
});
