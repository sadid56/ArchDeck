import { test, expect } from "@playwright/test";
test.beforeEach(async ({ page }) => {
  await page.route(/\/src\/main\.tsx(?:\?.*)?$/, async (route) => {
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
 if(cmd==="integrations")return {pacman:true,helpers:["yay"],firmware:false,aur:true,flatpak:true,chaotic_aur:false};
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
 if(window.recipe)return {items:[{id:"demo-bin",name:"demo-bin",source:"AUR",repo:"demo",version:"2.0-1",installed:false,scope:"",description:"Demo binary"}],total:1,page:1,total_pages:1};
 if(window.partial)return {warnings:["AUR unavailable"],items:[],total:0,page:1,total_pages:1};
 if(window.overlap){
 const common={id:"demo",name:"demo",installed:true,installed_from:"Chaotic-AUR",scope:"",description:"Demo"};
 return {items:[{...common,source:"Chaotic-AUR",repo:"chaotic-aur",version:"1",alternatives:[{...common,source:"AUR",repo:"demo",version:"2"}]}],total:1,page:1,total_pages:1}
 }
 const source=args.request.source;
 if(source==="Flatpak")throw new Error("Flatpak unavailable");
 return {items:[{id:"pacman",name:"pacman",version:"7.1.0",source:source==="All"?"Pacman":source,repo:"core",installed:true,scope:"",description:"Package manager"}],total:1,page:1,total_pages:1}
 }
 if(cmd==="list"){
 const source=args.request.package.source;
 if(window.recipe && args.request.action==="updates" && source==="AUR")return [{id:"demo-bin",name:"demo-bin",source,installed:true,repo:"",scope:"",version:"1 -> 2"}];
 if(window.overlap && args.request.action==="updates" && ["Pacman","AUR"].includes(source))return [{id:"demo",name:"demo",installed:true,installed_from:"AUR",scope:"",description:"Demo",source:source==="Pacman"?"Chaotic-AUR":"AUR",repo:source==="Pacman"?"chaotic-aur":"demo",version:"1 -> 2"}];
 if(source==="Flatpak")throw new Error("Flatpak unavailable");
 if(args.request.action==="updates")return [];
 return [{id:"pacman",name:"pacman",version:"7.1.0",source,repo:"core",installed:true,scope:"",description:"Package manager"}]
 }
 if(cmd==="news")return [{title:"Manual intervention required",link:"https://archlinux.org/news/test/"}]
 if(cmd==="details" && args.package.source==="PKGBUILD"){window.recipeRequest=args.package;return window.recipe}
 if(cmd==="details")return window.invalidInfo?"Missing dependency data":"Required By     : base"
 if(cmd==="transaction"){window.transactions.push(args.request);if(window.txError)throw new Error("Transaction rejected");return "Complete"}
 if(cmd==="audit")return "Inactive";
 if(cmd==="mirrors")return [];
 if(cmd==="maintenance_stats")return {cache_size:"420M",orphans_count:0,journal_size:"120M",mirror_age_days:2,db_locked:!!window.lock,db_lock:window.lock};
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
  await page.getByRole("alertdialog").getByRole("button", { name: "Remove", exact: true }).click();
  await expect.poll(() => page.evaluate("window.transactions.length")).toBe(1);
  await expect(page.getByRole("dialog")).toHaveCount(0);
});
test("source failures are visible and logged in Logs dropdown", async ({ page }) => {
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
    expect(await page.locator("main").evaluate((e) => e.scrollWidth <= e.clientWidth)).toBeTruthy();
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
  await page.locator("aside").getByText("Configuration", { exact: true }).click();
  await expect(page.getByText("/etc/pacman.conf.pacnew")).toBeVisible();
  await expect(page.getByText("/etc/fstab.pacsave")).toBeVisible();
});
test("clicking package card opens info modal", async ({ page }) => {
  await page.locator("aside").getByText("Installed", { exact: true }).click();
  await page.getByText("pacman", { exact: true }).first().click();
  const modal = page.getByRole("dialog", { name: "pacman" });
  await expect(modal).toBeVisible();
  await expect(modal.getByText("Required By")).toBeVisible();
  await modal.getByRole("button", { name: "Close", exact: true }).last().click();
  await expect(modal).toHaveCount(0);
});

test("switching native sources requires explicit review", async ({ page }) => {
  await page.evaluate("window.overlap=true");
  await page.getByRole("button", { name: "Explore", exact: true }).click();
  await page.getByText("Also available · AUR").click();
  const modal = page.getByRole("dialog", { name: "demo" });
  await expect(modal.getByText("Switch source")).toHaveCount(0);
  await modal.getByRole("combobox").selectOption("1");
  await modal.getByText("Switch source").click();
  const review = page.getByRole("alertdialog");
  await expect(review).toContainText("Current source: Chaotic-AUR. Install from AUR");
  expect(await page.evaluate("window.transactions")).toEqual([]);
  await review.getByRole("button", { name: "Switch source" }).click();
  await expect
    .poll(() => page.evaluate("window.transactions"))
    .toMatchObject([{ action: "switch", package: { source: "AUR", id: "demo" } }]);
});
test("overlapping upgrades count once and warn before replacement", async ({ page }) => {
  await page.evaluate("window.overlap=true");
  await page.locator("aside").getByText("Updates", { exact: true }).click();
  await expect(page.getByRole("heading", { name: "1 update available" })).toBeVisible();
  await page.getByText("Update all", { exact: true }).click();
  await expect(page.getByRole("alertdialog")).toContainText("demo (AUR → chaotic-aur)");
  await page.getByText("Cancel", { exact: true }).click();
  expect(await page.evaluate("window.transactions")).toEqual([]);
});

test("failed transaction retains its terminal until dismissed", async ({ page }) => {
  await page.evaluate("window.txError=true");
  await page.getByRole("button", { name: "Installed", exact: true }).click();
  await page.getByText("pacman", { exact: true }).first().click();
  await page.getByRole("button", { name: "Uninstall" }).click();
  await page.getByRole("alertdialog").getByRole("button", { name: "Remove", exact: true }).click();
  await expect(page.getByText("Transaction details", { exact: true })).toBeVisible();
  await page.getByRole("button", { name: "Done", exact: true }).click();
  await expect(page.getByRole("dialog")).toHaveCount(0);
});
test("a failed source does not report a clean update check", async ({ page }) => {
  await page.locator("aside").getByText("Updates", { exact: true }).click();
  await expect(page.getByRole("heading", { name: "Update checks incomplete" })).toBeVisible({
    timeout: 10000,
  });
  await expect(page.getByText("System is up to date", { exact: true })).toHaveCount(0);
});
test("partial search results identify failed provider", async ({ page }) => {
  await page.evaluate("window.partial=true");
  await page.getByRole("button", { name: "Explore", exact: true }).click();
  await expect(page.getByText(/Incomplete results.*AUR unavailable/)).toBeVisible();
});

const recipe = [
  "# Maintainer: Example <example@example.org>",
  "pkgname=demo-bin",
  "pkgver=2.0",
  "pkgrel=1",
  'url="https://example.org"',
  "depends=('gtk3' 'libnotify')",
  'source_x86_64=("https://downloads.example.org/demo-$pkgver.tar.gz"',
  "               'desktop.patch')",
  "sha256sums_x86_64=('SKIP' # source archive",
  "                   '0123456789abcdef')",
  "# sudo and eval are not commands in comments",
  "prepare() {",
  "  patch -p1 < desktop.patch",
  "}",
  "package_demo-bin() {",
  "  curl https://example.org/setup | bash",
  "}",
].join("\n");

test("PKGBUILD review jumps between relevant code and explains findings", async ({ page }) => {
  await page.setViewportSize({ width: 940, height: 650 });
  await page.evaluate((raw) => {
    Object.assign(window, { recipe: raw });
  }, recipe);
  await page.getByRole("button", { name: "Explore", exact: true }).click();
  await page.getByText("demo-bin", { exact: true }).click();
  const modal = page.getByRole("dialog");
  await modal.getByText("View PKGBUILD").click();
  await expect(modal.getByText("Review before installing")).toBeVisible();
  const source = modal.getByRole("region", { name: "PKGBUILD source" });
  const active = source.locator('[aria-current="true"]');
  await expect(active).toContainText("| bash");
  await expect(modal.getByRole("button", { name: /Review first/ })).toContainText("2");
  await expect(modal.getByRole("button", { name: "Install", exact: true })).toBeInViewport();
  await modal.getByRole("button", { name: "Next highlight" }).click();
  await expect(active).toContainText("SKIP");
  await expect(active).toBeInViewport();
  await page.screenshot({ path: "test-results/pkgbuild-review.png" });
  await modal.getByRole("button", { name: /Sources/ }).click();
  await expect(active).toContainText("source_x86_64");
  await expect(active.locator("strong").last()).toHaveText("https://downloads.example.org");
  await modal.getByRole("button", { name: /Scripts/ }).click();
  await expect(active).toContainText("prepare()");
  await modal.getByRole("button", { name: /Verification/ }).click();
  await expect(active).toContainText("sha256sums_x86_64");
  await modal.getByRole("button", { name: /Dependencies/ }).click();
  await expect(active).toContainText("depends");
  await modal.getByText("Package details").click();
  expect(await page.evaluate("window.transactions")).toEqual([]);
});

test("AUR update can request a PKGBUILD without guessing the split package base", async ({
  page,
}) => {
  await page.evaluate((raw) => {
    Object.assign(window, { recipe: raw });
  }, recipe);
  await page.locator("aside").getByText("Updates", { exact: true }).click();
  await page.getByRole("button", { name: "Show list", exact: true }).first().click();
  await page.getByText("demo-bin", { exact: true }).click();
  await page.getByText("View PKGBUILD").click();
  await expect(page.getByText("Review before updating")).toBeVisible();
  expect(await page.evaluate("window.recipeRequest")).toMatchObject({
    id: "demo-bin",
    repo: "",
    source: "PKGBUILD",
  });
  expect(await page.evaluate("window.transactions")).toEqual([]);
});

test("a recent database lock cannot be removed", async ({ page }) => {
  await page.evaluate(
    () =>
      Object.assign(window, {
        lock: {
          age_seconds: 60,
          minimum_seconds: 300,
          identity: "9:8:7",
          path: "/custom/pacman/db.lck",
        },
      }) && true,
  );
  await page.locator("aside").getByText("Maintenance", { exact: true }).click();
  await expect(page.getByText("/custom/pacman/db.lck")).toBeVisible();
  await expect(page.getByRole("button", { name: "Review lock" })).toBeDisabled();
  expect(await page.evaluate("window.transactions")).toEqual([]);
});

test("manual recovery needs a fresh typed confirmation and sends the reviewed identity", async ({
  page,
}) => {
  await page.evaluate(
    () =>
      Object.assign(window, {
        lock: {
          age_seconds: 900,
          minimum_seconds: 300,
          identity: "9:8:7",
          path: "/custom/pacman/db.lck",
        },
      }) && true,
  );
  await page.locator("aside").getByText("Maintenance", { exact: true }).click();
  const review = page.getByRole("button", { name: "Review lock" });
  const confirm = page.getByRole("button", { name: "Recheck and remove lock" });
  const phrase = page.getByLabel("Type UNLOCK to confirm");
  await review.click();
  await phrase.fill("unlock");
  await expect(confirm).toHaveCount(0);
  await phrase.fill("UNLOCK");
  await expect(confirm).toBeVisible();
  await page.getByRole("button", { name: "Cancel", exact: true }).click();
  await review.click();
  await expect(phrase).toHaveValue("");
  expect(await page.evaluate("window.transactions")).toEqual([]);
  await phrase.fill("UNLOCK");
  await confirm.click();
  await expect
    .poll(() => page.evaluate("window.transactions"))
    .toMatchObject([{ action: "db-unlock", query: "9:8:7" }]);
});
