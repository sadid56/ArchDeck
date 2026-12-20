import { Card } from "@/components/ui/Card";
import type { Package } from "@/types";
import { AppIcon, SourceBadge } from "@/features/packages/PackageIcons";

export const PAGE_SIZE = 24;

export function PackageCard({
  pkg,
  onSelect,
  showSources = true,
}: {
  pkg: Package;
  showSources?: boolean;
  onSelect: () => void;
}) {
  return (
    <Card
      variant="interactive"
      as="button"
      padding="none"
      className="p-3 flex items-center text-left"
      onClick={onSelect}
    >
      <div className="flex items-center gap-2.5 min-w-0 w-full">
        <AppIcon pkg={pkg} />
        <div className="min-w-0 flex-1">
          <div className="flex items-center justify-between gap-2">
            <span className="font-semibold text-sm text-text-primary truncate">{pkg.name}</span>
            <SourceBadge source={pkg.source} size="xs" />
          </div>
          <div className="text-[11px] text-text-muted truncate mt-0.5">
            {[pkg.version, pkg.repo || pkg.scope].filter(Boolean).join(" · ")}
          </div>
          {showSources && pkg.alternatives?.length ? (
            <div className="text-[11px] text-accent truncate">
              Also available ·{" "}
              {pkg.alternatives.map((p) => (p.source === "Pacman" ? p.repo : p.source)).join(", ")}
            </div>
          ) : null}
        </div>
      </div>
    </Card>
  );
}
