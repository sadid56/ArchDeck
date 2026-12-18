import { useState } from "react";
import { ChevronDown, Globe, RefreshCw } from "lucide-react";
import { Button } from "@/components/ui/Button";
import { Card } from "@/components/ui/Card";
import { EmptyState } from "@/components/ui/EmptyState";
import { Skeleton } from "@/components/ui/Skeleton";
import { Status } from "@/components/Status";
import { pingClass, type MirrorEntry } from "@/features/maintenance/types";

export function MirrorsCard({
  mirrors,
  isLoading,
  isFetching,
  error,
  onPing,
}: {
  mirrors: MirrorEntry[];
  isLoading: boolean;
  isFetching: boolean;
  error: unknown;
  onPing: () => void;
}) {
  const [open, setOpen] = useState(true);

  return (
    <Card padding="none" className="overflow-hidden">
      <div className="flex items-center justify-between gap-3 px-4 py-3 border-b border-surface-border/70">
        <button
          type="button"
          onClick={() => setOpen((v) => !v)}
          className="flex items-center gap-2 text-left cursor-pointer min-w-0"
        >
          <ChevronDown
            size={14}
            className={`text-text-muted transition-transform ${open ? "" : "-rotate-90"}`}
          />
          <span className="font-semibold text-xs text-text-secondary">
            Active mirrors
          </span>
          {mirrors.length > 0 && (
            <span className="text-[11px] text-text-muted">
              · {mirrors.length}
            </span>
          )}
        </button>
        <Button
          size="sm"
          variant="ghost"
          leftIcon={
            <RefreshCw size={13} className={isFetching ? "animate-spin" : ""} />
          }
          disabled={isFetching}
          onClick={onPing}
        >
          Ping
        </Button>
      </div>

      {open &&
        (isLoading ? (
          <div className="p-4 space-y-2">
            {[0, 1, 2].map((i) => (
              <Skeleton key={i} height={28} rounded="lg" />
            ))}
          </div>
        ) : error ? (
          <div className="p-4">
            <Status state={{ error, isFetching: false }} />
          </div>
        ) : mirrors.length === 0 ? (
          <div className="p-4">
            <EmptyState
              icon={<Globe size={20} />}
              title="No active mirrors found"
              description="No active Server entries found in Pacman mirrorlists."
            />
          </div>
        ) : (
          <div className="divide-y divide-surface-border/60">
            {mirrors.map((mirror, index) => (
              <div
                key={`${mirror.repo}:${mirror.url}`}
                className="flex items-center justify-between gap-3 px-4 py-2.5"
              >
                <div className="flex items-center gap-2.5 min-w-0">
                  <span className="w-5 text-[11px] font-mono text-text-muted shrink-0">
                    {index + 1}.
                  </span>
                  <span className="text-xs font-medium text-text-primary truncate">
                    {mirror.host}
                  </span>
                  <span className="text-[11px] text-text-muted shrink-0">
                    · {mirror.repo}
                  </span>
                </div>
                <span
                  className={`shrink-0 px-2 py-0.5 rounded-md text-[11px] font-mono font-medium border tabular-nums ${pingClass(mirror.latency_ms)}`}
                >
                  {mirror.latency_ms !== null
                    ? `${mirror.latency_ms} ms`
                    : "Timeout"}
                </span>
              </div>
            ))}
          </div>
        ))}
    </Card>
  );
}
