import { useMaintenanceStats, useMirrors } from "@/api";
import {
  AlertTriangle,
  Database,
  Gauge,
  Globe,
  HardDrive,
  KeyRound,
  RefreshCw,
  ScrollText,
  ShieldCheck,
  Trash2,
} from "lucide-react";
import { Button } from "@/components/ui/Button";
import { Card } from "@/components/ui/Card";
import { StatCard } from "@/components/ui/StatCard";
import { Skeleton } from "@/components/ui/Skeleton";
import { TaskSection } from "@/features/maintenance/TaskSection";
import { MirrorsCard } from "@/features/maintenance/MirrorsCard";
import type { TaskItem } from "@/features/maintenance/types";
import type { Review } from "@/types";

export function Maintenance({ review }: { review: Review }) {
  const stats = useMaintenanceStats();

  const mirrorList = useMirrors();

  const data = stats.data;
  const lock = data?.db_lock;
  const recent = lock && lock.age_seconds < lock.minimum_seconds;
  const mirrorLabel =
    data?.mirror_age_days === null || data?.mirror_age_days === undefined
      ? "—"
      : data.mirror_age_days === 0
        ? "Today"
        : `${data.mirror_age_days}d ago`;

  const metrics = [
    {
      label: "Package cache",
      value: data?.cache_size ?? "—",
      icon: HardDrive,
    },
    {
      label: "Orphan packages",
      value: data?.orphans_count?.toLocaleString() ?? "—",
      icon: Database,
    },
    {
      label: "System journal",
      value: data?.journal_size ?? "—",
      icon: ScrollText,
    },
    {
      label: "Mirrorlist age",
      value: mirrorLabel,
      icon: Globe,
    },
  ];

  const cleanupTasks: TaskItem[] = [
    {
      action: "cache",
      title: "Clean package cache",
      description: "Keep 2 latest versions per package (paccache -rk2)",
      buttonLabel: "Clean",
      icon: HardDrive,
    },
    {
      action: "orphans",
      title: "Remove orphan packages",
      description: "Uninstall unused dependencies",
      buttonLabel: "Remove",
      icon: Trash2,
      disabled: !data?.orphans_count,
    },
    {
      action: "journal",
      title: "Trim system journal",
      description: "Shrink archived logs to 50 MiB",
      buttonLabel: "Trim",
      icon: ScrollText,
    },
  ];

  const pacmanTasks: TaskItem[] = [
    {
      action: "keys",
      title: "Refresh signing keys",
      description: "Update Pacman PGP keyring",
      buttonLabel: "Refresh",
      icon: KeyRound,
    },
    {
      action: "mirrors",
      title: "Rank HTTPS mirrors",
      description: data?.standard_mirrors
        ? "Back up the mirrorlist and rank 10 recent HTTPS mirrors"
        : "Custom or unavailable mirrorlist. Review manually.",
      disabled: !data?.standard_mirrors,
      buttonLabel: "Rank",
      icon: Gauge,
    },
    {
      action: "db-check",
      title: "Verify package database",
      description: "Check local DB integrity (pacman -Dk)",
      buttonLabel: "Verify",
      icon: ShieldCheck,
    },
  ];

  return (
    <>
      <div className="flex items-center justify-between gap-3">
        <span className="text-text-muted">
          Storage cleanup, keyring maintenance, and mirror optimization
        </span>
        <Button
          size="sm"
          variant="secondary"
          className="h-8 rounded-lg"
          leftIcon={<RefreshCw size={14} className={stats.isFetching ? "animate-spin" : ""} />}
          disabled={stats.isFetching}
          onClick={() => stats.refetch()}
        >
          Refresh
        </Button>
      </div>

      {stats.isLoading ? (
        <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
          {[0, 1, 2, 3].map((i) => (
            <Skeleton key={i} height={92} rounded="xl" />
          ))}
        </div>
      ) : (
        <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
          {metrics.map(({ label, value, icon }) => (
            <StatCard key={label} label={label} value={value} icon={icon} />
          ))}
        </div>
      )}

      {stats.error || data?.db_locked === null || (data?.db_locked && !lock) ? (
        <Card className="border-warning/40 text-warning" role="alert">
          Cannot verify the Pacman database lock. Recovery is disabled. Refresh to check again.
        </Card>
      ) : (
        lock && (
          <Card className="border-warning/35 bg-warning/5 flex items-center justify-between gap-4">
            <div className="flex items-start gap-3 min-w-0">
              <AlertTriangle size={16} className="text-warning shrink-0" />
              <div className="min-w-0 space-y-1">
                <div className="font-semibold text-xs text-text-primary">
                  Pacman lock detected · {Math.floor(lock.age_seconds / 60)} min old at last check
                </div>
                <p className="font-mono text-text-secondary break-all">{lock.path}</p>
                <p className="text-xs text-text-secondary">
                  {recent
                    ? `Recovery disabled for the first ${Math.ceil(lock.minimum_seconds / 60)} minutes. Refresh later.`
                    : "A lock can be normal during an update. Only recover after an interrupted transaction and when all package managers have stopped."}
                </p>
              </div>
            </div>
            <Button
              size="sm"
              variant="danger"
              disabled={!!recent || stats.isFetching}
              onClick={() =>
                review({
                  action: "db-unlock",
                  title: "Recover an interrupted Pacman transaction?",
                  query: lock.identity,
                  package: { id: lock.path },
                  warning:
                    "Removing an active lock can corrupt the database. Confirm that no package manager is running. ArchDeck will recheck the file and running processes after authentication.",
                })
              }
            >
              Review lock
            </Button>
          </Card>
        )
      )}

      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        <TaskSection title="Storage & cleanup" items={cleanupTasks} review={review} />
        <TaskSection title="Pacman & mirrors" items={pacmanTasks} review={review} />
      </div>

      <MirrorsCard
        mirrors={mirrorList.data ?? []}
        isLoading={mirrorList.isLoading}
        isFetching={mirrorList.isFetching}
        error={mirrorList.error}
        onPing={() => mirrorList.refetch()}
      />
    </>
  );
}
