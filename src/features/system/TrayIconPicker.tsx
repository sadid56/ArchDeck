import { Button } from "@/components/ui/Button";
import { open } from "@tauri-apps/plugin-dialog";
import type { ReactNode } from "react";

interface TrayPreset {
  value: string;
  label: string;
  icon: ReactNode;
}

const TRAY_PRESETS: TrayPreset[] = [
  {
    value: "",
    label: "Default",
    icon: (
      <svg viewBox="0 0 512 512" className="w-6 h-6" fill="currentColor">
        <path d="M 256 80 L 106 364 L 176 364 L 256 210 Z" />
        <path d="M 256 80 L 406 364 L 336 364 L 256 210 Z" opacity="0.82" />
        <rect x="106" y="396" width="300" height="34" rx="17" />
      </svg>
    ),
  },
  {
    value: "preset:bot",
    label: "Bot",
    icon: (
      <svg
        viewBox="0 0 512 512"
        className="w-6 h-6"
        fill="none"
        stroke="currentColor"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <line x1="256" y1="146" x2="256" y2="114" strokeWidth="34" />
        <path d="M 228 48 A 38 38 0 1 0 284 48" strokeWidth="32" />
        <line x1="56" y1="268" x2="92" y2="268" strokeWidth="48" />
        <line x1="420" y1="268" x2="456" y2="268" strokeWidth="48" />
        <rect x="96" y="146" width="320" height="252" rx="100" strokeWidth="36" />
        <path d="M 168 264 Q 198 218 228 264" strokeWidth="32" />
        <path d="M 284 264 Q 314 218 344 264" strokeWidth="32" />
        <path d="M 228 316 Q 256 344 284 316" strokeWidth="26" />
      </svg>
    ),
  },
  {
    value: "preset:gear",
    label: "Gear",
    icon: (
      <svg
        viewBox="0 0 512 512"
        className="w-6 h-6"
        fill="none"
        stroke="currentColor"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <path
          strokeWidth="36"
          d="M 218 68 Q 256 46 294 68 L 312 108 Q 340 118 364 138 L 406 122 Q 444 136 446 176 L 422 214 Q 428 242 428 256 Q 428 270 422 298 L 446 336 Q 444 376 406 390 L 364 374 Q 340 394 312 404 L 294 444 Q 256 466 218 444 L 200 404 Q 172 394 148 374 L 106 390 Q 68 376 66 336 L 90 298 Q 84 270 84 256 Q 84 242 90 214 L 66 176 Q 68 136 106 122 L 148 138 Q 172 118 200 108 Z"
        />
        <path d="M 174 254 Q 204 208 234 254" strokeWidth="32" />
        <path d="M 278 254 Q 308 208 338 254" strokeWidth="32" />
        <path d="M 230 304 Q 256 332 282 304" strokeWidth="26" />
      </svg>
    ),
  },
  {
    value: "preset:cat",
    label: "Kitty",
    icon: (
      <svg
        viewBox="0 0 512 512"
        className="w-6 h-6"
        fill="none"
        stroke="currentColor"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <path d="M 124 212 L 146 98 L 224 174" strokeWidth="34" />
        <path d="M 388 212 L 366 98 L 288 174" strokeWidth="34" />
        <rect x="98" y="164" width="316" height="260" rx="110" strokeWidth="36" />
        <path d="M 168 278 Q 198 232 228 278" strokeWidth="32" />
        <path d="M 284 278 Q 314 232 344 278" strokeWidth="32" />
        <path d="M 226 326 Q 241 350 256 326 Q 271 350 286 326" strokeWidth="24" />
      </svg>
    ),
  },
  {
    value: "preset:shield",
    label: "Shield",
    icon: (
      <svg
        viewBox="0 0 512 512"
        className="w-6 h-6"
        fill="none"
        stroke="currentColor"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <path
          strokeWidth="36"
          d="M 110 124 Q 256 72 402 124 Q 416 260 386 326 Q 348 402 256 444 Q 164 402 126 326 Q 96 260 110 124 Z"
        />
        <path d="M 170 250 Q 200 204 230 250" strokeWidth="32" />
        <path d="M 282 250 Q 312 204 342 250" strokeWidth="32" />
        <path d="M 228 304 Q 256 332 284 304" strokeWidth="26" />
      </svg>
    ),
  },
  {
    value: "preset:box",
    label: "Box",
    icon: (
      <svg
        viewBox="0 0 512 512"
        className="w-6 h-6"
        fill="none"
        stroke="currentColor"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <path d="M 256 146 Q 194 72 162 126 Q 194 154 256 146" strokeWidth="28" />
        <path d="M 256 146 Q 318 72 350 126 Q 318 154 256 146" strokeWidth="28" />
        <rect x="104" y="150" width="304" height="268" rx="44" strokeWidth="36" />
        <line x1="108" y1="206" x2="404" y2="206" strokeWidth="28" />
        <rect x="222" y="148" width="68" height="60" rx="12" strokeWidth="24" />
        <path d="M 172 294 Q 202 248 232 294" strokeWidth="32" />
        <path d="M 280 294 Q 310 248 340 294" strokeWidth="32" />
        <path d="M 228 342 Q 256 370 284 342" strokeWidth="26" />
      </svg>
    ),
  },
];

export function TrayIconPicker({
  value,
  onChange,
}: {
  value: string;
  onChange: (next: string) => Promise<void> | void;
}) {
  const isCustomFile = value !== "" && !value.startsWith("preset:");
  const activeLabel = isCustomFile
    ? value.split("/").pop() || value
    : (TRAY_PRESETS.find((p) => p.value === value)?.label ?? "Default");

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="min-w-0">
          <span className="text-text-primary text-sm">Tray icon</span>
          <p className="text-xs text-text-muted truncate">Current: {activeLabel}</p>
        </div>
        <div className="flex items-center gap-2">
          {value && (
            <Button variant="ghost" onClick={() => onChange("")}>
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
              if (file) await onChange(file);
            }}
          >
            Choose PNG
          </Button>
        </div>
      </div>

      <div className="grid grid-cols-3 sm:grid-cols-6 gap-2">
        {TRAY_PRESETS.map((preset) => {
          const selected = value === preset.value;
          return (
            <button
              key={preset.label}
              type="button"
              onClick={() => onChange(preset.value)}
              className={`flex flex-col items-center justify-center gap-1.5 rounded-lg border px-2 py-2.5 text-xs font-medium transition-colors cursor-pointer ${
                selected
                  ? "bg-accent-soft border-accent text-text-primary"
                  : "bg-surface-subtle border-surface-border text-text-muted hover:text-text-primary hover:bg-surface-hover hover:border-border-strong"
              }`}
            >
              {preset.icon}
              <span>{preset.label}</span>
            </button>
          );
        })}
      </div>
    </div>
  );
}
