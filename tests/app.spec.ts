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
 if(cmd==="package_icon")return null;
 if(cmd==="chaotic_status")return {enabled:false,keyring:false,mirrorlist:false};
 if(cmd==="integrations")return {aur:true,flatpak:true,chaotic_aur:false};
 if(cmd==="overview_stats")return {cache_size:"420M",orphans_count:0,failed_units:window.transactions.length?0:1,kernel:"6.12.1-arch1-1",uptime:"2h 15m",mem_pct:38,mem_label:"6.1 / 16.0 GiB",disk_pct:45,disk_avail:"120G"};
 if(cmd==="services")return [
  {name:"NetworkManager.service",load:"loaded",active:"active",sub:"running",description:"Network Manager",enabled:"enabled"},
  {name:"example.service",load:"loaded",active:window.transactions.length?"active":"failed",sub:window.transactions.length?"running":"failed",description:"Example Service",enabled:"disabled"}
 ];
 if(cmd==="configs")return {files:["/etc/pacman.conf.pacnew","/etc/fstab.pacsave"],skipped:0};
 if(cmd==="logs"){
  if(args.unit)return "Example unit failure log";
  if(args.source==="pacman")return "[2026-12-17] [ALPM] upgraded example (1 -> 2)";
  if(args.source==="kernel")return "kernel: Linux version 6.12";
  return "boot error line 1";
 }
 if(cmd==="list_page"){
 const source=args.request.source;
 if(source==="Flatpak")throw new Error("Flatpak unavailable");
 return {items:[{id:"pacman",name:"pacman",version:"7.1.0",source:source==="All"?"Pacman":source,repo:"core",installed:true,scope:"",description:"Package manager"}],total:1,page:1,total_pages:1}
 }
 if(cmd==="list"){
 const source=args.request.package.source;
 if(source==="Flatpak")throw new Error("Flatpak unavailable");
 if(args.request.action==="updates")return [];
 return [{id:"pacman",name:"pacman",version:"7.1.0",source,repo:"core",installed:true,scope:"",description:"Package manager"}]
 }
 if(cmd==="news")return [{title:"Manual intervention required",link:"https://archlinux.org/news/test/"}]
 if(cmd==="details")return window.invalidInfo?"Missing dependency data":"Required By     : base"
 if(cmd==="transaction"){window.transactions.push(args.request);return "Complete"}
 if(cmd==="audit")return "Inactive";
 if(cmd==="maintenance_stats")return {cache_size:"420M",orphans_count:0,journal_size:"120M",mirror_age_days:2,db_locked:false};
 if(cmd==="security_status")return {firewalls:[{name:"ufw",active:"inactive",load:"loaded"}],permissions:[{path:"/etc/shadow",ok:true,detail:"UID 0 · 0000"}],arch_audit_installed:false};
 },{shouldMockEvents:true})
 ` + (await original.text()),
    });
  });
  await page.goto("/");
  await expect(page.getByText("420M")).toBeVisible();
});
test("removal requires review and supports cancellation", async ({ page }) => {
  await page.getByRole("button", { name: "Installed", exact: true }).click();
  await page.getByText("pacman", { exact: true }).first().click();
  await page.getByRole("button", { name: "Uninstall" }).click();
  await expect(page.getByText("Required by base")).toBeVisible();
  await page.getByText("Cancel").click();
  expect(await page.evaluate("window.transactions")).toEqual([]);
  await page.getByText("pacman", { exact: true }).first().click();
  await page.getByRole("button", { name: "Uninstall" }).click();
  await page
    .getByRole("alertdialog")
    .getByRole("button", { name: "Remove", exact: true })
    .click();
  await expect.poll(() => page.evaluate("window.transactions.length")).toBe(1);
  await expect(page.getByRole("dialog")).toHaveCount(0);
});
test("source failures are visible and logged in Logs dropdown", async ({
  page,
}) => {
  await page.getByRole("button", { name: "Explore", exact: true }).click();
  await page.getByRole("button", { name: "All", exact: true }).click();
  await page.getByRole("button", { name: "Flatpak", exact: true }).click();
  await expect(
    page.getByRole("alert").filter({ hasText: "Flatpak unavailable" }).first(),
  ).toBeVisible();
  await page.locator("aside").getByText("Logs", { exact: true }).click();
  await expect(page.locator("main")).toContainText("boot error line 1");
  await page.getByRole("button", { name: "System Errors (Boot)" }).click();
  await page.getByRole("button", { name: "Pacman Logs" }).click();
  await expect(page.locator("main")).toContainText("upgraded example");
  await page.getByRole("button", { name: "Pacman Logs" }).click();
  await page.getByRole("button", { name: "App Error Logs" }).click();
  await expect(page.locator("main")).toContainText("Flatpak unavailable");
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
    "Services",
    "Configuration",
    "Maintenance",
    "Security",
    "Logs",
    "Settings",
  ]) {
    await page.locator("aside").getByText(label, { exact: true }).click();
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
  await page.getByText("pacman", { exact: true }).first().click();
  await page.getByRole("button", { name: "Uninstall" }).click();
  const modal = page.getByRole("alertdialog");
  await expect(modal).toContainText("Could not verify reverse dependencies");
  await expect(modal.getByRole("button", { name: "Remove" })).toHaveCount(0);
  expect(await page.evaluate("window.transactions")).toEqual([]);
});
test("services page shows total, running, and failed services and supports restart", async ({
  page,
}) => {
  await page.locator("aside").getByText("Services", { exact: true }).click();
  await expect(page.getByText("NetworkManager.service")).toBeVisible();
  await expect(page.getByText("example.service")).toBeVisible();
  await page.getByRole("button", { name: /Failed/ }).click();
  await expect(page.getByText("NetworkManager.service")).toHaveCount(0);
  await expect(page.getByText("example.service")).toBeVisible();
  await page.getByRole("button", { name: /example\.service/i }).click();
  const modal = page.getByRole("dialog", { name: "example.service" });
  await expect(modal).toBeVisible();
  await expect(modal.getByText("Example unit failure log")).toBeVisible();
  await modal.getByRole("button", { name: "Restart" }).click();
  await page.getByRole("button", { name: "Continue" }).click();
  await expect(page.getByText("No matching services")).toBeVisible();
});
test("configuration page lists pacnew and pacsave files", async ({ page }) => {
  await page
    .locator("aside")
    .getByText("Configuration", { exact: true })
    .click();
  await expect(page.getByText("/etc/pacman.conf.pacnew")).toBeVisible();
  await expect(page.getByText("/etc/fstab.pacsave")).toBeVisible();
});
test("clicking package card opens info modal", async ({ page }) => {
  await page.locator("aside").getByText("Installed", { exact: true }).click();
  await page.getByText("pacman", { exact: true }).first().click();
  const modal = page.getByRole("dialog", { name: "pacman" });
  await expect(modal).toBeVisible();
  await expect(modal.getByText("Required By")).toBeVisible();
  await modal
    .getByRole("button", { name: "Close", exact: true })
    .last()
    .click();
  await expect(modal).toHaveCount(0);
});
