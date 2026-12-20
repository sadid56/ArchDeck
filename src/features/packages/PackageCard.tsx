import { CheckCircle2 } from "lucide-react";
import { Card } from "@/components/ui/Card";
import type { Package } from "@/types";
import { AppIcon, SourceBadge } from "@/features/packages/PackageIcons";

export const PAGE_SIZE = 24;

export function PackageCard({
  pkg,
  onSelect,
  showSources = true,
  showInstalled = false,
}: {
  pkg: Package;
  showSources?: boolean;
  showInstalled?: boolean;
  onSelect: () => void;
}) {
  const origin = pkg.repo || pkg.scope;
  const distinctOrigin = origin && origin.toLowerCase() !== pkg.name.toLowerCase() ? origin : "";
  const versionDiff = pkg.version.includes(" -> ") ? pkg.version.split(" -> ") : null;

  return (
    <Card
      variant="interactive"
      as="button"
      padding="none"
      className="p-3.5 flex items-center text-left hover:border-accent/40 hover:bg-accent-soft/15 hover:ring-1 hover:ring-accent/20"
      onClick={onSelect}
    >
      <div className="flex items-center gap-3 min-w-0 w-full">
        <AppIcon pkg={pkg} />
        <div className="min-w-0 flex-1">
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-1.5 min-w-0">
              <span className="font-semibold text-[13px] text-text-primary truncate">
                {pkg.name}
              </span>
              {showInstalled && pkg.installed && (
                <CheckCircle2 size={13} className="shrink-0 text-accent" aria-label="Installed" />
              )}
            </div>
            <SourceBadge source={pkg.source} size="xs" />
          </div>
          <div className="text-[11px] text-text-muted truncate mt-0.5 tabular-nums">
            {versionDiff ? (
              <>
                <span>{versionDiff[0]}</span>
                <span className="mx-1 text-text-muted/60">→</span>
                <span className="text-accent font-medium">{versionDiff[1]}</span>
                {distinctOrigin && <span> · {distinctOrigin}</span>}
              </>
            ) : (
              [pkg.version, distinctOrigin].filter(Boolean).join(" · ") || pkg.source
            )}
          </div>
          {showSources && pkg.alternatives?.length ? (
            <div className="text-[11px] text-accent truncate mt-0.5">
              Also available ·{" "}
              {pkg.alternatives.map((p) => (p.source === "Pacman" ? p.repo : p.source)).join(", ")}
            </div>
          ) : null}
        </div>
      </div>
    </Card>
  );
}
