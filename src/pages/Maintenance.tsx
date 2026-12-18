import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import {
  AlertTriangle,
  Database,
  Gauge,
  Globe,
  HardDrive,
  KeyRound,
  LockOpen,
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
import type {
  MaintenanceStats,
  MirrorEntry,
  TaskItem,
} from "@/features/maintenance/types";
import type { Review } from "@/types";

export function Maintenance({ review }: { review: Review }) {
  const stats = useQuery({
    queryKey: ["maintenance-stats"],
    queryFn: () => invoke<MaintenanceStats>("maintenance_stats"),
  });

  const mirrorList = useQuery({
    queryKey: ["mirrors"],
    queryFn: () => invoke<MirrorEntry[]>("mirrors"),
  });

  const data = stats.data;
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
      value: data ? data.orphans_count.toLocaleString() : "—",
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
      disabled: data?.orphans_count === 0,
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
      description: "Sort 10 fastest synced mirrors",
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
    {
      action: "db-unlock",
      title: "Remove stale DB lock",
      description: data?.db_locked
        ? "db.lck file is present"
        : "No database lock found",
      buttonLabel: "Unlock",
      icon: LockOpen,
      disabled: !data?.db_locked,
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
          leftIcon={
            <RefreshCw
              size={14}
              className={stats.isFetching ? "animate-spin" : ""}
            />
          }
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

      {data?.db_locked && (
        <Card className="border-danger/35 bg-danger/5 flex items-center justify-between gap-4">
          <div className="flex items-center gap-3 min-w-0">
            <span className="p-2 rounded-lg bg-danger/10 border border-danger/25 text-danger shrink-0">
              <AlertTriangle size={16} />
            </span>
            <div className="min-w-0">
              <div className="font-semibold text-xs text-text-primary">
                Pacman database is locked
              </div>
              <p className="text-[11px] text-text-muted mt-0.5">
                Remove stale lock file (`/var/lib/pacman/db.lck`) if no package
                manager is running.
              </p>
            </div>
          </div>
          <Button
            size="sm"
            variant="danger"
            onClick={() =>
              review({
                action: "db-unlock",
                title: "Remove stale DB lock?",
                warning:
                  "Only remove db.lck if no Pacman or AUR helper process is currently running.",
              })
            }
          >
            Remove lock
          </Button>
        </Card>
      )}

      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        <TaskSection
          title="Storage & cleanup"
          items={cleanupTasks}
          review={review}
        />
        <TaskSection
          title="Pacman & mirrors"
          items={pacmanTasks}
          review={review}
        />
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
