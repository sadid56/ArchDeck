import {
  setAutostart,
  setTrayIcon,
  useChaoticStatus,
  useIntegrations,
  useLatestRelease,
  useVersion,
} from "@/api";
import { Switch } from "@/components/ui/Switch";
import { Card } from "@/components/ui/Card";
import { Tabs } from "@/components/ui/Tabs";
import { Button } from "@/components/ui/Button";
import { openUrl } from "@tauri-apps/plugin-opener";
import { Status } from "@/components/Status";
import { AppearanceCard } from "@/features/system/AppearanceCard";
import { DependenciesCard } from "@/features/system/DependenciesCard";
import { TrayIconPicker } from "@/features/system/TrayIconPicker";
import type { NotificationPrefs, Settings, Review } from "@/types";
import { useState } from "react";

type SettingsSection = "general" | "appearance" | "notifications" | "dependencies";

const SETTINGS_SECTIONS: { id: SettingsSection; label: string }[] = [
  { id: "general", label: "General" },
  { id: "appearance", label: "Appearance" },
  { id: "notifications", label: "Notifications" },
  { id: "dependencies", label: "Dependencies" },
];

const NOTIFICATION_ITEMS: { key: keyof NotificationPrefs; label: string; hint: string }[] = [
  { key: "updates", label: "System updates", hint: "New Pacman updates available" },
  { key: "archNews", label: "Arch Linux news", hint: "New manual intervention or news posts" },
  {
    key: "rebootRequired",
    label: "Reboot required",
    hint: "Kernel modules replaced by an upgrade",
  },
  { key: "dbLocked", label: "Database locked", hint: "/var/lib/pacman/db.lck detected" },
  { key: "serviceFailed", label: "Failed services", hint: "Systemd units entering failed state" },
  {
    key: "securityAlert",
    label: "Security alerts",
    hint: "Bad file permissions or arch-audit CVEs",
  },
  { key: "lowDiskSpace", label: "Low disk space", hint: "/ or /boot usage at 90% or higher" },
  { key: "pacnew", label: "Config merges", hint: "Pending .pacnew or .pacsave files in /etc" },
  { key: "cacheHigh", label: "Package cache", hint: "Pacman cache exceeds 1 GiB" },
  { key: "orphans", label: "Orphan packages", hint: "Unneeded dependency packages found" },
  { key: "journalHigh", label: "Journal storage", hint: "Systemd journal exceeds 1 GiB" },
  { key: "mirrorStale", label: "Mirrorlist age", hint: "Mirrorlist is older than 30 days" },
];
export function Preferences({
  settings,
  save,
  review,
}: {
  settings: Settings;
  review: Review;
  save: (s: Settings) => void;
}) {
  const tools = useIntegrations();
  const version = useVersion();
  const latest = useLatestRelease();
  const chaotic = useChaoticStatus();
  const [section, setSection] = useState<SettingsSection>("general");
  async function changeIcon(path: string) {
    await setTrayIcon(path);
    save({ ...settings, trayIcon: path });
  }
  return (
    <div className="space-y-4">
      <Tabs
        items={SETTINGS_SECTIONS}
        value={section}
        onChange={(id) => setSection(id as SettingsSection)}
      />

      {section === "general" && (
        <>
          <Card className="divide-y divide-surface-border">
            <div className="flex items-center justify-between pb-4">
              Preferred AUR helper
              {tools.data?.helpers?.length ? (
                <Tabs
                  items={tools.data.helpers.map((id) => ({ id, label: id }))}
                  value={settings.helper}
                  onChange={(helper) => save({ ...settings, helper })}
                />
              ) : (
                <span className="text-text-muted">
                  {tools.isFetching ? "Checking…" : "Install yay or paru"}
                </span>
              )}
            </div>
            <div className="flex items-center justify-between gap-4 py-4">
              <div>
                Preferred source in Explore
                <p className="text-xs text-text-muted">
                  Official packages first. Automatic prefers Chaotic-AUR over AUR.
                </p>
              </div>
              <Tabs
                items={["Automatic", "Chaotic-AUR", "AUR"].map((id) => ({
                  id,
                  label: id,
                }))}
                value={settings.preference}
                onChange={(preference) => save({ ...settings, preference })}
              />
            </div>
            {(
              [
                ["mergeSources", "Merge matching native packages in All"],
                ["showSources", "Show alternative sources on package cards"],
                ["warnSwitch", "Warn about possible source changes during updates"],
                [
                  "identify",
                  "Check foreign package names against the AUR (shares names with aur.archlinux.org)",
                ],
                ["flatpak", "Flatpak integration"],
                ["tray", "Close to lightweight tray"],
                ["auto", "Check Pacman updates in the background"],
              ] as const
            ).map(([key, label]) => (
              <div className="flex justify-between items-center py-4" key={key}>
                {label}
                <Switch
                  ariaLabel={label}
                  checked={settings[key]}
                  onChange={(value) => save({ ...settings, [key]: value })}
                />
              </div>
            ))}
            {settings.auto && (
              <div className="flex items-center justify-between pt-4">
                Check interval
                <Tabs
                  items={["1", "3", "6", "12", "24"].map((id) => ({
                    id,
                    label: id + "h",
                  }))}
                  value={String(settings.interval)}
                  onChange={(v) => save({ ...settings, interval: Number(v) })}
                />
              </div>
            )}
            <div className="flex justify-between items-center pt-4">
              Auto start
              <Switch
                ariaLabel="Auto start"
                checked={settings.launch}
                onChange={async (enabled) => {
                  await setAutostart(enabled);
                  save({ ...settings, launch: enabled });
                }}
              />
            </div>
          </Card>
          <Card className="flex items-center justify-between gap-4">
            <div>
              <div className="flex items-center gap-2">
                <h2 className="font-semibold text-sm">Chaotic-AUR repository</h2>
                <span
                  className={`px-2 py-0.5 rounded-md text-[11px] border ${
                    chaotic.data?.enabled
                      ? "bg-success/10 text-success border-success/25"
                      : "bg-surface-subtle text-text-muted border-surface-border"
                  }`}
                >
                  {chaotic.error
                    ? "Check failed"
                    : !chaotic.data
                      ? "Checking…"
                      : chaotic.data.enabled
                        ? "Enabled"
                        : "Not configured"}
                </span>
              </div>
              <p className="text-text-muted mt-1">
                Pre-built binary repository for popular AUR packages.
                {chaotic.data
                  ? ` Keyring: ${chaotic.data.keyring ? "installed" : "missing"} · Mirrorlist: ${chaotic.data.mirrorlist ? "installed" : "missing"}`
                  : ""}
              </p>
            </div>
            <Button
              disabled={!chaotic.data || !!chaotic.error || chaotic.isFetching}
              variant={chaotic.data?.enabled ? "danger" : "secondary"}
              onClick={() =>
                review(
                  chaotic.data?.enabled
                    ? {
                        action: "chaotic-disable",
                        title: "Disable Chaotic-AUR?",
                        warning:
                          "Removes [chaotic-aur] from /etc/pacman.conf and runs a full system upgrade (pacman -Syu). Review the targets because repository packages can replace local builds.",
                      }
                    : {
                        action: "chaotic-enable",
                        title: "Enable Chaotic-AUR?",
                        warning:
                          "Imports the Chaotic-AUR signing key, installs chaotic-keyring & chaotic-mirrorlist, and adds [chaotic-aur] to /etc/pacman.conf. Then runs a full system upgrade (pacman -Syu). Review the targets because repository packages can replace local builds.",
                      },
                )
              }
            >
              {chaotic.data?.enabled ? "Disable" : "Enable Chaotic-AUR"}
            </Button>
          </Card>
          <Card className="space-y-3">
            <h2 className="font-semibold text-sm">ArchDeck {version.data}</h2>
            <Status state={latest} />
            {latest.data && <p>Latest GitHub release · {latest.data}</p>}
            <div className="flex gap-3">
              <Button onClick={() => latest.refetch()}>Check release</Button>
              <Button
                variant="secondary"
                onClick={() => openUrl("https://github.com/sadid56/ArchDeck/releases/latest")}
              >
                Release notes
              </Button>
            </div>
          </Card>
        </>
      )}

      {section === "appearance" && (
        <div className="space-y-4">
          <AppearanceCard settings={settings} save={save} />
          <Card>
            <TrayIconPicker value={settings.trayIcon} onChange={changeIcon} />
          </Card>
        </div>
      )}

      {section === "notifications" && (
        <Card className="divide-y divide-surface-border">
          <div className="pb-4 space-y-3">
            <div>
              <h2 className="font-semibold text-sm">Notifications</h2>
            </div>
            <div className="flex flex-wrap items-center justify-between gap-3 pt-1">
              <div>
                <p className="text-text-primary">OS watcher interval</p>
                <p className="text-text-muted text-[11px] mt-0.5">
                  Detects terminal pacman changes, db.lck, /etc merges, and systemd unit changes
                </p>
              </div>
              <Tabs
                items={[
                  { id: "0", label: "Off" },
                  { id: "10", label: "10s" },
                  { id: "30", label: "30s" },
                  { id: "60", label: "1m" },
                  { id: "300", label: "5m" },
                ]}
                value={String(settings.watchInterval)}
                onChange={(v) => save({ ...settings, watchInterval: Number(v) })}
              />
            </div>
          </div>
          {NOTIFICATION_ITEMS.map(({ key, label, hint }) => (
            <div className="flex justify-between items-center gap-4 py-3" key={key}>
              <div className="min-w-0">
                <p className="text-text-primary">{label}</p>
                <p className="text-text-muted text-[11px] mt-0.5">{hint}</p>
              </div>
              <Switch
                ariaLabel={label}
                checked={settings.notifications[key]}
                onChange={(value) =>
                  save({
                    ...settings,
                    notifications: { ...settings.notifications, [key]: value },
                  })
                }
              />
            </div>
          ))}
        </Card>
      )}

      {section === "dependencies" && <DependenciesCard review={review} showWhenReady />}
    </div>
  );
}
