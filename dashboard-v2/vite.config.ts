import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { resolve } from "node:path";

const api = "http://localhost:8000";
export default defineConfig({
  plugins: [react()],
  build: {
    rollupOptions: {
      input: { index: resolve(__dirname, "index.html"), presenter: resolve(__dirname, "presenter.html") },
      output: {
        // vendor code in its own chunk so scripts/check_copy.sh only scans our own strings
        manualChunks: (id) => (id.includes("node_modules") ? "vendor" : undefined),
      },
    },
  },
  server: {
    proxy: { "/api": api, "/brand": api, "/ws": { target: api, ws: true } },
  },
});
