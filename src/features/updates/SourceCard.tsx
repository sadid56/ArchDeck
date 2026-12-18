import {
  ChevronDown,
  Cpu,
  Download,
  Package as PackageIcon,
  Sparkles,
} from "lucide-react";
import { Button } from "@/components/ui/Button";
import { Card } from "@/components/ui/Card";
import type { Review } from "@/types";

export const SOURCE_META: Record<
  string,
  { label: string; description: string; icon: typeof PackageIcon }
> = {
  Pacman: {
    label: "System (Pacman)",
    description: "Official Arch & configured repositories",
    icon: PackageIcon,
  },
  AUR: {
    label: "AUR",
    description: "Arch User Repository packages",
    icon: Sparkles,
  },
  Flatpak: {
    label: "Flatpak",
    description: "Sandboxed user & system apps",
    icon: Download,
  },
  Firmware: {
    label: "Firmware",
    description: "Device firmware updates via fwupd",
    icon: Cpu,
  },
};

export function SourceCard({
  source,
  count,
  isFetching,
  hasError,
  isOpen,
  onToggle,
  review,
}: {
  source: string;
  count: number;
  isFetching: boolean;
  hasError: boolean;
  isOpen: boolean;
  onToggle: () => void;
  review: Review;
}) {
  const meta = SOURCE_META[source] ?? {
    label: source,
    description: "",
    icon: PackageIcon,
  };
  const Icon = meta.icon;

  return (
    <Card padding="sm" className="space-y-3">
      <div className="flex items-start justify-between gap-2">
        <div className="flex items-center gap-2.5 min-w-0">
          <span className="p-2 rounded-lg bg-surface-subtle border border-surface-border text-text-muted shrink-0">
            <Icon size={15} />
          </span>
          <div className="min-w-0">
            <div className="font-semibold text-xs text-text-primary truncate">
              {meta.label}
            </div>
            <div className="text-[11px] text-text-muted truncate">
              {isFetching
                ? "Checking…"
                : hasError
                  ? "Check failed"
                  : count > 0
                    ? `${count} available`
                    : "Up to date"}
            </div>
          </div>
        </div>
        {(isFetching || hasError || count > 0) && (
          <span
            className={`shrink-0 px-2 py-0.5 rounded-md text-[10px] font-medium border ${
              hasError
                ? "bg-danger/10 text-danger border-danger/25"
                : count > 0
                  ? "bg-accent-soft text-accent border-accent/25"
                  : "bg-surface-subtle text-text-muted border-surface-border"
            }`}
          >
            {isFetching ? "…" : hasError ? "Error" : count}
          </span>
        )}
      </div>

      <div className="flex items-center justify-between gap-2 pt-1 border-t border-surface-border/60">
        <button
          type="button"
          disabled={!count && !hasError}
          onClick={onToggle}
          className="inline-flex items-center gap-1 text-[11px] text-text-secondary hover:text-text-primary disabled:opacity-40 cursor-pointer disabled:cursor-default"
        >
          <ChevronDown
            size={13}
            className={`transition-transform ${isOpen ? "rotate-180" : ""}`}
          />
          {isOpen ? "Hide list" : "Show list"}
        </button>
        {source !== "Firmware" && (
          <Button
            size="sm"
            variant={count > 0 ? "primary" : "secondary"}
            disabled={!count || isFetching || hasError}
            onClick={() =>
              review({
                title: "Upgrade " + source + " packages?",
                action: "upgrade",
                package: { source },
              })
            }
          >
            Update
          </Button>
        )}
      </div>
    </Card>
  );
}
