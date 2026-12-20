import { AlertTriangle, CheckCircle2, Cog } from "lucide-react";
import { Card } from "@/components/ui/Card";
import { formatUnitName, unitBadgeClass, type ServiceUnit } from "@/features/services/types";

export function ServiceCard({ unit, onSelect }: { unit: ServiceUnit; onSelect: () => void }) {
  const isFailed = unit.active === "failed" || unit.sub === "failed";
  const isRunning = unit.active === "active" && unit.sub === "running";
  const { base, hasSuffix } = formatUnitName(unit.name);

  return (
    <Card
      variant="interactive"
      as="button"
      padding="none"
      className="p-3.5 flex items-center text-left hover:border-accent/40 hover:bg-accent-soft/15 hover:ring-1 hover:ring-accent/20"
      onClick={onSelect}
    >
      <div className="flex items-center gap-3 min-w-0 w-full">
        <span className="w-9 h-9 rounded-lg shrink-0 flex items-center justify-center bg-surface-subtle border border-surface-border text-text-muted">
          {isFailed ? (
            <AlertTriangle size={16} />
          ) : isRunning ? (
            <CheckCircle2 size={16} />
          ) : (
            <Cog size={16} />
          )}
        </span>
        <div className="min-w-0 flex-1">
          <div className="flex items-center justify-between gap-2">
            <span className="font-semibold text-sm text-text-primary truncate">
              {base}
              {hasSuffix && <span className="font-normal text-text-muted">.service</span>}
            </span>
            <span
              className={`shrink-0 px-2 py-0.5 rounded-md text-[10px] font-medium border ${unitBadgeClass(isFailed, isRunning)}`}
            >
              {isFailed ? "failed" : isRunning ? "running" : unit.sub}
            </span>
          </div>
          <div className="text-[11px] text-text-muted truncate mt-0.5">
            {[unit.description, unit.enabled].filter(Boolean).join(" · ") || unit.load}
          </div>
        </div>
      </div>
    </Card>
  );
}
