import { ChevronDown, Cpu, Download, Package as PackageIcon, Sparkles } from "lucide-react";
import { Button } from "@/components/ui/Button";
import { Card } from "@/components/ui/Card";
import type { Review } from "@/types";

export const SOURCE_META: Record<
  string,
  { label: string; description: string; icon: typeof PackageIcon }
> = {
  Pacman: {
    label: "Pacman",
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
  const hasUpdates = count > 0;
  const showFooter = hasUpdates || hasError;

  return (
    <Card
      padding="sm"
      className={`flex flex-col justify-between gap-3 ${
        hasUpdates ? "border-accent/35 bg-accent-soft/15" : ""
      }`}
    >
      <div className="flex items-start justify-between gap-2">
        <div className="flex items-center gap-2.5 min-w-0">
          <span
            className={`p-2 rounded-lg border shrink-0 ${
              hasUpdates
                ? "bg-accent-soft border-accent/25 text-accent"
                : "bg-surface-subtle border-surface-border text-text-muted"
            }`}
          >
            <Icon size={15} />
          </span>
          <div className="min-w-0">
            <div className="font-semibold text-xs text-text-primary truncate">{meta.label}</div>
            <div className="text-[11px] text-text-muted truncate">
              {isFetching
                ? "Checking…"
                : hasError
                  ? "Check failed"
                  : hasUpdates
                    ? `${count} available`
                    : "Up to date"}
            </div>
          </div>
        </div>
        {(isFetching || hasError || hasUpdates) && (
          <span
            className={`shrink-0 px-2 py-0.5 rounded-md text-[10px] font-medium border tabular-nums ${
              hasError
                ? "bg-danger/10 text-danger border-danger/25"
                : hasUpdates
                  ? "bg-accent-soft text-accent border-accent/25"
                  : "bg-surface-subtle text-text-muted border-surface-border"
            }`}
          >
            {isFetching ? "…" : hasError ? "Error" : count}
          </span>
        )}
      </div>

      {showFooter && (
        <div className="flex items-center justify-between gap-2 pt-2 border-t border-surface-border/60">
          <button
            type="button"
            onClick={onToggle}
            className="inline-flex items-center gap-1 text-[11px] text-text-secondary hover:text-accent cursor-pointer transition-colors"
          >
            <ChevronDown
              size={13}
              className={`transition-transform duration-150 ${isOpen ? "rotate-180" : ""}`}
            />
            {isOpen ? "Hide list" : "Show list"}
          </button>
          {source !== "Firmware" && hasUpdates && (
            <Button
              size="sm"
              variant="primary"
              disabled={isFetching || hasError}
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
      )}
    </Card>
  );
}
