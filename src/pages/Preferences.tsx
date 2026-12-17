import { Switch } from "../components/ui/Switch";
import { Card } from "../components/ui/Card";
import { Tabs } from "../components/ui/Tabs";
import { Button } from "../components/ui/Button";
import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import { open } from "@tauri-apps/plugin-dialog";
import { openUrl } from "@tauri-apps/plugin-opener";
import { Status } from "../components/Status";
import type { Settings, Review } from "../types";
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
          Start in lightweight tray at login
          <Switch
            ariaLabel="Start in lightweight tray at login"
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
                filters: [{ name: "PNG", extensions: ["png"] }],
              });
              if (file) await changeIcon(file);
            }}
          >
            Choose PNG
          </Button>
        </div>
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
