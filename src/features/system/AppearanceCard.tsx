import { Button } from "@/components/ui/Button";
import { Card } from "@/components/ui/Card";
import { Tabs } from "@/components/ui/Tabs";
import { showToast } from "@/providers/ToastProvider";
import {
  ACCENT_PRESETS,
  START_PAGES,
  sanitizeSettings,
  type AccentKey,
  type Settings,
  type StartPage,
} from "@/types";
import { useRef } from "react";

export function AppearanceCard({
  settings,
  save,
}: {
  settings: Settings;
  save: (next: Settings) => void;
}) {
  const fileRef = useRef<HTMLInputElement>(null);

  function exportSettings() {
    const blob = new Blob([JSON.stringify(settings, null, 2)], { type: "application/json" });
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = "archdeck-settings.json";
    link.click();
    URL.revokeObjectURL(url);
    showToast({ type: "success", message: "Settings exported to archdeck-settings.json" });
  }

  async function importSettings(file: File) {
    try {
      const text = await file.text();
      const parsed: unknown = JSON.parse(text);
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        throw new Error("Invalid settings file format");
      }
      save(sanitizeSettings(parsed));
      showToast({ type: "success", message: "Settings imported" });
    } catch (err) {
      showToast({
        type: "error",
        message: err instanceof Error ? err.message : "Could not import settings",
      });
    } finally {
      if (fileRef.current) {
        fileRef.current.value = "";
      }
    }
  }

  return (
    <Card className="space-y-0">
      <div className="pb-4 border-b border-surface-border">
        <h2 className="font-semibold text-sm text-text-primary">Appearance & startup</h2>
        <p className="text-text-muted text-xs mt-1">
          Personalize accent color, default page, and back up your preferences.
        </p>
      </div>

      <div className="divide-y divide-surface-border">
        <div className="flex flex-wrap items-center justify-between gap-4 py-4">
          <div className="min-w-0">
            <div className="text-sm text-text-primary">Accent color</div>
            <p className="text-xs text-text-muted mt-0.5">Highlight color used across the app.</p>
          </div>
          <div className="flex flex-wrap items-center gap-2">
            {(Object.keys(ACCENT_PRESETS) as AccentKey[]).map((key) => {
              const preset = ACCENT_PRESETS[key];
              const selected = settings.accent === key;
              return (
                <button
                  key={key}
                  type="button"
                  onClick={() => save({ ...settings, accent: key })}
                  className={`flex items-center gap-2 rounded-lg border px-3 py-1.5 text-xs font-medium transition-colors cursor-pointer ${
                    selected
                      ? "bg-accent-soft border-accent text-text-primary"
                      : "bg-surface-subtle border-surface-border text-text-muted hover:text-text-primary hover:bg-surface-hover"
                  }`}
                >
                  <span
                    className="w-2.5 h-2.5 rounded-full shrink-0"
                    style={{ backgroundColor: preset.color }}
                  />
                  {preset.label}
                </button>
              );
            })}
          </div>
        </div>

        <div className="flex flex-wrap items-center justify-between gap-4 py-4">
          <div className="min-w-0">
            <div className="text-sm text-text-primary">Default landing page</div>
            <p className="text-xs text-text-muted mt-0.5">Page opened on normal launch.</p>
          </div>
          <Tabs
            items={START_PAGES.map((p) => ({ id: p.id, label: p.label }))}
            value={settings.startPage}
            onChange={(id) => save({ ...settings, startPage: id as StartPage })}
          />
        </div>

        <div className="flex flex-wrap items-center justify-between gap-4 pt-4">
          <div className="min-w-0">
            <div className="text-sm text-text-primary">Settings backup</div>
            <p className="text-xs text-text-muted mt-0.5">
              Export or restore your preferences as JSON.
            </p>
          </div>
          <div className="flex items-center gap-2">
            <input
              ref={fileRef}
              type="file"
              accept="application/json,.json"
              className="hidden"
              onChange={(e) => {
                const file = e.target.files?.[0];
                if (file) {
                  void importSettings(file);
                }
              }}
            />
            <Button variant="secondary" onClick={() => fileRef.current?.click()}>
              Import JSON
            </Button>
            <Button variant="secondary" onClick={exportSettings}>
              Export JSON
            </Button>
          </div>
        </div>
      </div>
    </Card>
  );
}
