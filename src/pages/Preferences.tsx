import { Switch } from "@/components/ui/Switch";
import { Card } from "@/components/ui/Card";
import { Tabs } from "@/components/ui/Tabs";
import { Button } from "@/components/ui/Button";
import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import { open } from "@tauri-apps/plugin-dialog";
import { openUrl } from "@tauri-apps/plugin-opener";
import { Status } from "@/components/Status";
import type { Settings, Review } from "@/types";
export function Preferences({
  settings,
  save,
  review,
}: {
  settings: Settings;
  review: Review;
  save: (s: Settings) => void;
}) {
  const version = useQuery({
    queryKey: ["version"],
    queryFn: () => invoke<string>("version"),
  });
  const latest = useQuery({
    queryKey: ["release"],
    queryFn: () => invoke<string>("release"),
    enabled: false,
  });
  const chaotic = useQuery({
    queryKey: ["chaotic-status"],
    queryFn: () =>
      invoke<{ enabled: boolean; keyring: boolean; mirrorlist: boolean }>(
        "chaotic_status",
      ),
  });
  async function changeIcon(path: string) {
    await invoke("tray_icon", { path });
    save({ ...settings, trayIcon: path });
  }
  return (
    <>
      <Card className="divide-y divide-surface-border">
        <div className="flex items-center justify-between pb-4">
          Preferred AUR helper
          <Tabs
            items={["yay", "paru"].map((id) => ({ id, label: id }))}
            value={settings.helper}
            onChange={(helper) => save({ ...settings, helper })}
          />
        </div>
        {(
          [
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
        <div className="flex justify-between items-center py-4">
          Auto start
          <Switch
            ariaLabel="Auto start"
            checked={settings.launch}
            onChange={async (enabled) => {
              await invoke("autostart", { enabled });
              save({ ...settings, launch: enabled });
            }}
          />
        </div>
        <div className="flex items-center justify-between gap-2 pt-4">
          <span className="flex-1 truncate">
            Tray icon · {settings.trayIcon || "Default"}
          </span>
          {settings.trayIcon && (
            <Button variant="ghost" onClick={() => changeIcon("")}>
              Reset
            </Button>
          )}
          <Button
            variant="secondary"
            onClick={async () => {
              const file = await open({
                title: "Choose PNG icon",
                multiple: false,
                directory: false,
                filters: [{ name: "PNG", extensions: ["png"] }],
              });
              if (file) await changeIcon(file);
            }}
          >
            Choose PNG
          </Button>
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
              {chaotic.data?.enabled ? "Enabled" : "Not configured"}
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
          variant={chaotic.data?.enabled ? "danger" : "secondary"}
          onClick={() =>
            review(
              chaotic.data?.enabled
                ? {
                    action: "chaotic-disable",
                    title: "Disable Chaotic-AUR?",
                    warning:
                      "Removes [chaotic-aur] from /etc/pacman.conf and refreshes package databases.",
                  }
                : {
                    action: "chaotic-enable",
                    title: "Enable Chaotic-AUR?",
                    warning:
                      "Imports the Chaotic-AUR signing key, installs chaotic-keyring & chaotic-mirrorlist, and adds [chaotic-aur] to /etc/pacman.conf.",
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
            onClick={() =>
              openUrl("https://github.com/sadid56/ArchDeck/releases/latest")
            }
          >
            Release notes
          </Button>
          <Button
            variant="secondary"
            onClick={() =>
              review({
                action: "self-update",
                title: "Update ArchDeck using " + settings.helper + "?",
              })
            }
          >
            Update via AUR
          </Button>
        </div>
      </Card>
    </>
  );
}
