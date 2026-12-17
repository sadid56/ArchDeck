import { defineConfig } from "@playwright/test";
export default defineConfig({
  testDir: "tests",
  timeout: 15000,
  use: {
    channel: process.env.CHROME_CHANNEL,
    baseURL: "http://127.0.0.1:1478",
    viewport: { width: 1140, height: 750 },
  },
  webServer: {
    command: "pnpm dev --host 127.0.0.1 --port 1478 --bypass-lock",
    url: "http://127.0.0.1:1478",
  },
});
