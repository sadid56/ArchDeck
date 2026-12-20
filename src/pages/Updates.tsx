import { useState } from "react";
import { useQueryClient } from "@tanstack/react-query";
import { AlertTriangle, CheckCircle2, Download, RefreshCw } from "lucide-react";
import { useChaoticStatus, useIntegrations, useUpdatesQueries } from "@/api";
import { Button } from "@/components/ui/Button";
import { Card } from "@/components/ui/Card";
import { EmptyState } from "@/components/ui/EmptyState";
import { Skeleton } from "@/components/ui/Skeleton";
import { Status } from "@/components/Status";
import { PackageCard } from "@/features/packages/PackageCard";
import { PackageModal } from "@/features/packages/PackageModal";
import { SOURCE_META, SourceCard } from "@/features/updates/SourceCard";
import type { Package, Settings, Review } from "@/types";

export function Updates({ settings, review }: { settings: Settings; review: Review }) {
  const client = useQueryClient();
  const integrations = useIntegrations();
  const tools = integrations.data;
  const sources = [
    "Pacman",
    ...(tools?.aur ? ["AUR"] : []),
    ...(settings.flatpak && tools?.flatpak ? ["Flatpak"] : []),
    ...(tools?.firmware ? ["Firmware"] : []),
  ];

  const chaotic = useChaoticStatus();

  const queries = useUpdatesQueries(sources, settings.helper);

  const [expanded, setExpanded] = useState<Record<string, boolean>>({
    Pacman: true,
    Firmware: true,
  });
  const [selected, setSelected] = useState<Package | null>(null);

  const isAnyFetching = integrations.isFetching || queries.some((q) => q.isFetching);
  const allSettled =
    !integrations.isFetching && queries.every((q) => !q.isLoading && !q.isFetching);
  const seen = new Set<string>();
  const overlaps = new Set<string>();
  const groups = queries.map((q, i) =>
    (q.error ? [] : (q.data ?? [])).filter((pkg) => {
      if (!["Pacman", "AUR"].includes(sources[i])) return true;
      if (seen.has(pkg.id)) {
        overlaps.add(pkg.id);
        return false;
      }
      seen.add(pkg.id);
      return true;
    }),
  );
  const totalUpdates = groups.reduce((total, items) => total + items.length, 0);
  const reviewUpgrade: Review = (job) => {
    const source = job.package?.source;
    if (!settings.warnSwitch || source === "Flatpak") return review(job);
    const native = groups.flatMap((items, i) =>
      ["Pacman", "AUR"].includes(sources[i]) && (source === "All" || source === sources[i])
        ? items
        : [],
    );
    const risks = native.filter(
      (p) =>
        overlaps.has(p.id) ||
        (p.installed_from && p.installed_from !== "Unknown" && p.installed_from !== p.source),
    );
    const unknown = native.filter(
      (p) => !p.installed_from || p.installed_from === "Unknown",
    ).length;
    const warnings = [
      job.warning,
      risks.length
        ? `Possible source changes: ${risks.map((p) => p.id + " (" + (p.installed_from || "Unknown") + " → " + (p.repo || p.source) + ")").join(", ")}.`
        : "",
      unknown ? `Original source unknown for ${unknown} package(s).` : "",
      "Check the terminal targets before accepting. Pacman can replace local builds with repository binaries.",
    ];
    review({ ...job, warning: warnings.filter(Boolean).join(" ") });
  };
  const anyError = !!integrations.error || queries.some((q) => !!q.error);

  function refreshAll() {
    void client.invalidateQueries({ queryKey: ["packages", "updates"] });
  }

  return (
    <>
      <Card padding="sm" className="flex flex-wrap items-center justify-between gap-4">
        <div className="flex items-center gap-3">
          <span
            className={`w-10 h-10 rounded-xl flex items-center justify-center border ${
              totalUpdates > 0
                ? "bg-accent-soft text-accent border-accent/25"
                : "bg-success/10 text-success border-success/25"
            }`}
          >
            {anyError ? (
              <AlertTriangle size={18} className="text-warning" />
            ) : totalUpdates > 0 ? (
              <Download size={18} />
            ) : (
              <CheckCircle2 size={18} />
            )}
          </span>
          <div>
            <div className="flex items-center gap-2">
              <h2 className="font-semibold text-sm text-text-primary">
                {isAnyFetching && totalUpdates === 0
                  ? "Checking for updates…"
                  : totalUpdates > 0
                    ? `${totalUpdates} ${totalUpdates === 1 ? "update" : "updates"} available`
                    : anyError
                      ? "Update checks incomplete"
                      : "System is up to date"}
              </h2>
              {chaotic.data?.enabled && (
                <span className="px-2 py-0.5 rounded-md text-[10px] bg-accent-soft text-accent border border-accent/25">
                  Chaotic-AUR active
                </span>
              )}
            </div>
            <p className="text-text-muted mt-0.5">{sources.join(" · ")}</p>
          </div>
        </div>
        <div className="flex items-center gap-2">
          <Button
            size="sm"
            variant="secondary"
            leftIcon={<RefreshCw size={14} className={isAnyFetching ? "animate-spin" : ""} />}
            disabled={isAnyFetching}
            onClick={refreshAll}
          >
            Refresh
          </Button>
          {totalUpdates > 0 && (
            <Button
              size="sm"
              leftIcon={<Download size={14} />}
              disabled={isAnyFetching}
              onClick={() =>
                reviewUpgrade({
                  title: "Update all packages?",
                  action: "upgrade",
                  package: { source: "All" },
                  query: settings.flatpak ? "flatpak" : "",
                  warning:
                    "Upgrades system packages, AUR packages, and Flatpak apps (if enabled) in the interactive terminal.",
                })
              }
            >
              Update all
            </Button>
          )}
        </div>
      </Card>

      {anyError && (
        <p role="alert" className="text-warning">
          Some checks failed. Counts include only successful sources.
        </p>
      )}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3">
        {sources.map((source, i) => {
          const state = queries[i];
          return (
            <SourceCard
              key={source}
              source={source}
              count={groups[i].length}
              isFetching={state.isFetching}
              hasError={!!state.error}
              isOpen={!!expanded[source]}
              onToggle={() => setExpanded((prev) => ({ ...prev, [source]: !prev[source] }))}
              review={reviewUpgrade}
            />
          );
        })}
      </div>

      {isAnyFetching && totalUpdates === 0 && !anyError && (
        <div className="space-y-2">
          {[0, 1, 2].map((i) => (
            <Skeleton key={i} height={62} rounded="xl" />
          ))}
        </div>
      )}

      {allSettled && totalUpdates === 0 && !anyError && (
        <EmptyState
          icon={<CheckCircle2 size={22} className="text-success" />}
          title="Everything is up to date"
          description="No pending updates were found across your configured package sources."
        />
      )}

      {sources.map((source, i) => {
        const state = queries[i];
        const isOpen = !!expanded[source];
        const items = groups[i];
        if (!isOpen && !state.error) return null;
        if (!state.error && items.length === 0) return null;

        return (
          <div key={source} className="space-y-2">
            <div className="flex items-center justify-between">
              <h3 className="font-semibold text-xs text-text-secondary flex items-center gap-2">
                {state.error && <AlertTriangle size={13} className="text-danger" />}
                {SOURCE_META[source]?.label ?? source}
                {items.length > 0 && (
                  <span className="text-text-muted font-normal">· {items.length}</span>
                )}
              </h3>
            </div>
            {state.error ? (
              <Status state={{ error: state.error, isFetching: false }} />
            ) : (
              <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-2.5">
                {items.map((pkg) => (
                  <PackageCard
                    key={pkg.scope + pkg.id}
                    pkg={pkg}
                    onSelect={() => setSelected(pkg)}
                  />
                ))}
              </div>
            )}
          </div>
        );
      })}

      {selected && (
        <PackageModal
          key={[selected.source, selected.repo, selected.id, selected.scope].join(":")}
          pkg={selected}
          onClose={() => setSelected(null)}
          review={review}
          updates
        />
      )}
    </>
  );
}
