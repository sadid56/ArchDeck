import { test, expect } from "@playwright/test";
test.beforeEach(async ({ page }) => {
  await page.route("**/src/main.tsx", async (route) => {
    const original = await route.fetch();
    await route.fulfill({
      response: original,
      body:
        `
 import {mockIPC,mockWindows} from "/node_modules/@tauri-apps/api/mocks.js";
 mockWindows("main");
 window.transactions=[];
 mockIPC(async(cmd,args)=>{
 if(cmd==="version")return "2.0.0";
 if(cmd==="backup")return {path:"/data/list",created:123,packages:2,missing:window.transactions.length?[]:["firefox"]};
 if(cmd==="diagnose"){
 const kind=args.kind;
 if(kind==="cache")return {level:"info",summary:"420M",details:"/var/cache/pacman/pkg"}
 if(kind==="services"&&!window.transactions.length)return {level:"warning",summary:"Failed system units · 1",details:"example.service loaded failed failed Example"}
 if(kind==="snapshots")return {level:"unsupported",summary:"snapper is not installed",details:""}
 if(kind==="kernel")return {level:"unknown",summary:"Check unavailable",details:"Missing kernel metadata"}
 return {level:"passed",summary:kind+" passed",details:""}
 }
 if(cmd==="journal")return "Example failure"
 if(cmd==="history")return ["[today] [ALPM] upgraded example (1 -> 2)"]
 if(cmd==="list"){
 const source=args.request.package.source;
 if(source==="Flatpak")throw new Error("Flatpak unavailable");
 if(args.request.action==="updates")return [];
 return [{id:"pacman",name:"pacman",version:"7.1.0",source,repo:"core",installed:true,scope:"",description:"Package manager"}]
 }
 if(cmd==="news")return [{title:"Manual intervention required",link:"https://archlinux.org/news/test/"}]
 if(cmd==="details")return window.invalidInfo?"Missing dependency data":"Required By     : base"
 if(cmd==="transaction"){window.transactions.push(args.request);return "Complete"}
 if(cmd==="audit")return "Inactive"
 },{shouldMockEvents:true})
 ` + (await original.text()),
    });
  });
  await page.goto("/");
  await expect(page.getByText("420M")).toBeVisible();
});
test("removal requires review and supports cancellation", async ({ page }) => {
  await page.getByRole("button", { name: "Installed", exact: true }).click();
  await page.getByRole("button", { name: "Remove" }).click();
  await expect(page.getByText("Required by base")).toBeVisible();
  await page.getByText("Cancel").click();
  expect(await page.evaluate("window.transactions")).toEqual([]);
  await page.getByRole("button", { name: "Remove" }).click();
  await page
    .getByRole("alertdialog")
    .getByRole("button", { name: "Remove", exact: true })
    .click();
  await expect.poll(() => page.evaluate("window.transactions.length")).toBe(1);
  await page.getByRole("button", { name: "Done" }).click();
  await expect(page.getByRole("dialog")).toHaveCount(0);
});
test("source failures are visible and logged", async ({ page }) => {
  await page.getByRole("button", { name: "Explore", exact: true }).click();
  await page.getByRole("tab", { name: "Flatpak" }).click();
  await expect(
    page.getByRole("alert").filter({ hasText: "Flatpak unavailable" }).first(),
  ).toBeVisible();
  await page.getByText("Error logs").click();
  await expect(page.locator("pre")).toContainText("Flatpak unavailable");
});
test("navigation at minimum window size", async ({ page }) => {
  const errors: string[] = [];
  page.on("pageerror", (e) => errors.push(e.message));
  await page.screenshot({ path: "test-results/overview.png" });
  await page.setViewportSize({ width: 940, height: 650 });
  for (const label of [
    "Explore",
    "Installed",
    "Updates",
    "Local installer",
    "System Doctor",
    "System integrity",
    "Kernel & Drivers",
    "Services",
    "Configuration",
    "Backup & Recovery",
    "History",
    "System Logs",
    "Maintenance",
    "Security",
    "Error logs",
    "Settings",
  ]) {
    await page.locator("aside").getByText(label, { exact: true }).click();
    await expect(page.locator("main h1")).toHaveText(label);
    await expect(page.locator("header")).toHaveCount(0);
    await expect(page.getByRole("button", { name: "Terminal" })).toHaveCount(0);
    expect(
      await page
        .locator("main")
        .evaluate((e) => e.scrollWidth <= e.clientWidth),
    ).toBeTruthy();
  }
  expect(errors).toEqual([]);
});
test("missing dependency metadata blocks removal", async ({ page }) => {
  await page.evaluate("window.invalidInfo=true");
  await page.locator("aside").getByText("Installed").click();
  await page.getByRole("button", { name: "Remove" }).click();
  const modal = page.getByRole("alertdialog");
  await expect(modal).toContainText("Could not verify reverse dependencies");
  await expect(modal.getByRole("button", { name: "Remove" })).toHaveCount(0);
  expect(await page.evaluate("window.transactions")).toEqual([]);
});
test("doctor keeps unavailable checks separate and rechecks failed services", async ({
  page,
}) => {
  await page.getByRole("button", { name: /Failed system units/ }).click();
  await page.getByText("Inspect logs").click();
  await expect(page.getByText("Example failure")).toBeVisible();
  await page.getByText("Restart", { exact: true }).click();
  expect(await page.evaluate("window.transactions")).toEqual([]);
  await page.getByText("Continue", { exact: true }).click();
  await page.getByText("Done", { exact: true }).click();
  await expect(page.getByText("services passed")).toBeVisible();
  await page.getByRole("tab", { name: "Unavailable" }).click();
  await expect(page.getByText("snapper is not installed")).toBeVisible();
  await expect(page.getByText("Check unavailable")).toBeVisible();
  await expect(page.getByText("services passed")).toHaveCount(0);
});
test("package restore only submits the reviewed missing list and records activity", async ({
  page,
}) => {
  await page.getByText("Backup & Recovery", { exact: true }).click();
  await page.getByText("Review restore").click();
  await expect(page.getByRole("alertdialog")).toContainText("firefox");
  expect(await page.evaluate("window.transactions")).toEqual([]);
  await page.getByText("Continue", { exact: true }).click();
  await page.getByText("Done", { exact: true }).click();
  expect(await page.evaluate("window.transactions[0]")).toMatchObject({
    action: "restore-list",
    query: "firefox",
  });
  await expect(
    page.getByText("All saved packages are installed."),
  ).toBeVisible();
  await page.getByText("History", { exact: true }).click();
  await expect(page.getByText(/upgraded example/)).toBeVisible();
  await page.getByRole("tab", { name: "ArchDeck" }).click();
  await expect(page.getByText("restore-list")).toBeVisible();
});
test("full scan includes on-demand checks without running repairs", async ({
  page,
}) => {
  await page.locator("aside").getByText("System Doctor").click();
  await page.getByRole("tab", { name: "Not run" }).click();
  await expect(page.getByText("Package files", { exact: true })).toBeVisible();
  await page.getByRole("button", { name: "Run full scan" }).click();
  await expect(page.getByText("No checks match this filter.")).toBeVisible();
  await page.getByRole("tab", { name: "All" }).click();
  await expect(page.getByText("files passed", { exact: true })).toBeVisible();
  expect(await page.evaluate("window.transactions")).toEqual([]);
});
