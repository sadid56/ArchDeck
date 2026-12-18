import { openUrl } from "@tauri-apps/plugin-opener";
import { ArrowUpRight, ShieldAlert, ShieldCheck } from "lucide-react";
import { Button } from "@/components/ui/Button";
import { Card } from "@/components/ui/Card";
import { EmptyState } from "@/components/ui/EmptyState";
import { Skeleton } from "@/components/ui/Skeleton";
import { Status } from "@/components/Status";
import { SEVERITY_BADGE, type Advisory } from "@/features/security/types";

export function AdvisorySection({
  installed,
  isFetching,
  error,
  advisories,
  onScan,
}: {
  installed?: boolean;
  isFetching: boolean;
  error: unknown;
  advisories?: Advisory[];
  onScan: () => void;
}) {
  return (
    <Card className="space-y-3">
      <div className="flex items-center justify-between gap-3">
        <div>
          <h2 className="font-semibold text-xs text-text-secondary flex items-center gap-2">
            <ShieldAlert size={14} className="text-text-muted" />
            Package vulnerability scan (arch-audit)
          </h2>
          <p className="text-[11px] text-text-muted mt-0.5">
            Check installed packages against Arch Security Advisories.
          </p>
        </div>
        <Button
          size="sm"
          variant="secondary"
          disabled={!installed || isFetching}
          onClick={onScan}
        >
          {isFetching
            ? "Scanning…"
            : advisories !== undefined
              ? "Rescan"
              : "Scan advisories"}
        </Button>
      </div>

      {!installed && (
        <p className="text-[11px] text-text-muted">
          Install <code className="font-mono">arch-audit</code> from Pacman to
          enable vulnerability scanning.
        </p>
      )}

      {isFetching && (
        <div className="space-y-2">
          {[0, 1, 2].map((i) => (
            <Skeleton key={i} height={54} rounded="xl" />
          ))}
        </div>
      )}

      {!!error && <Status state={{ error, isFetching: false }} />}

      {!isFetching &&
        advisories !== undefined &&
        (advisories.length === 0 ? (
          <EmptyState
            icon={<ShieldCheck size={22} className="text-success" />}
            title="No known vulnerabilities"
            description="All installed packages passed the Arch Security Advisory check."
            className="py-8"
          />
        ) : (
          <div className="divide-y divide-surface-border rounded-xl border border-surface-border bg-surface-subtle">
            {advisories.map((item, idx) => (
              <div key={idx} className="p-3.5 space-y-2">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="flex items-center gap-2 min-w-0">
                    <span className="font-semibold text-xs text-text-primary">
                      {item.pkg || "Security advisory"}
                    </span>
                    {item.updateTo && (
                      <span className="text-[11px] font-mono text-text-muted">
                        → {item.updateTo}
                      </span>
                    )}
                  </div>
                  <span
                    className={`px-2 py-0.5 rounded-md text-[10px] font-medium border ${SEVERITY_BADGE[item.severity]}`}
                  >
                    {item.severity} risk
                  </span>
                </div>
                <p className="text-xs text-text-secondary leading-relaxed">
                  {item.raw}
                </p>
                {item.cves.length > 0 && (
                  <div className="flex flex-wrap gap-1.5 pt-0.5">
                    {item.cves.map((cve) => (
                      <button
                        key={cve}
                        type="button"
                        onClick={() =>
                          openUrl(`https://security.archlinux.org/${cve}`)
                        }
                        className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md text-[10px] font-mono bg-surface border border-surface-border text-accent hover:border-accent/40 cursor-pointer"
                      >
                        {cve}
                        <ArrowUpRight size={10} />
                      </button>
                    ))}
                  </div>
                )}
              </div>
            ))}
          </div>
        ))}
    </Card>
  );
}
