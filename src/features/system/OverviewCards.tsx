import { openUrl } from "@tauri-apps/plugin-opener";
import { useNews } from "@/api";
import {
  ArrowDownToLine,
  ArrowUpRight,
  ChevronRight,
  Compass,
  Cpu,
  Layers,
  RefreshCw,
  ShieldCheck,
} from "lucide-react";
import { Status } from "@/components/Status";
import { Card } from "@/components/ui/Card";
import { Skeleton } from "@/components/ui/Skeleton";
import { sourceBadgeStyle } from "@/constants/sources";

export interface OverviewStats {
  cache_size: string;
  orphans_count: number | null;
  failed_units: number | null;
  kernel: string;
  uptime: string;
  boot_pct: number;
  boot_avail: string;
  disk_pct: number;
  disk_avail: string;
}

export function NewsCard() {
  const news = useNews();

  return (
    <Card className="space-y-3">
      <h2 className="text-sm font-semibold">Arch Linux news</h2>
      {news.isLoading || (news.isFetching && !news.data) ? (
        <div className="space-y-2.5">
          {[0, 1, 2, 3, 4].map((i) => (
            <Skeleton key={i} height={18} rounded="md" />
          ))}
        </div>
      ) : news.error ? (
        <Status state={{ error: news.error, isFetching: false }} />
      ) : null}
      {news.data?.map((item) => (
        <button
          key={item.link}
          className="flex items-center w-full gap-2 cursor-pointer text-text-secondary hover:text-accent text-left"
          onClick={() => openUrl(item.link)}
        >
          <ArrowUpRight className="shrink-0 text-accent" size={14} />
          {item.title}
        </button>
      ))}
    </Card>
  );
}

export function ResourcesCard({ stats }: { stats?: OverviewStats }) {
  return (
    <Card className="space-y-4">
      <div className="flex items-center justify-between">
        <h2 className="font-semibold text-sm flex items-center gap-2">
          <Cpu size={15} className="text-text-muted" />
          System resources
        </h2>
        <span className="text-[11px] text-text-muted">Uptime {stats?.uptime ?? "—"}</span>
      </div>
      <div className="space-y-3">
        <div className="space-y-1.5">
          <div className="flex justify-between text-xs">
            <span className="text-text-secondary">Boot storage</span>
            <span className="text-text-primary tabular-nums">
              {stats && stats.boot_avail !== "—"
                ? `${stats.boot_pct}% used · ${stats.boot_avail} free`
                : "—"}
            </span>
          </div>
          <div className="h-1.5 rounded-full bg-track overflow-hidden">
            <div
              className={`h-full rounded-full transition-all duration-300 ${
                (stats?.boot_pct ?? 0) >= 90 ? "bg-danger" : "bg-accent"
              }`}
              style={{ width: `${stats?.boot_pct ?? 0}%` }}
            />
          </div>
        </div>
        <div className="space-y-1.5">
          <div className="flex justify-between text-xs">
            <span className="text-text-secondary">Root storage</span>
            <span className="text-text-primary tabular-nums">
              {stats && stats.disk_avail !== "—"
                ? `${stats.disk_pct}% used · ${stats.disk_avail} free`
                : "—"}
            </span>
          </div>
          <div className="h-1.5 rounded-full bg-track overflow-hidden">
            <div
              className={`h-full rounded-full transition-all duration-300 ${
                (stats?.disk_pct ?? 0) >= 90 ? "bg-danger" : "bg-accent-purple"
              }`}
              style={{ width: `${stats?.disk_pct ?? 0}%` }}
            />
          </div>
        </div>
        <div className="pt-1 flex items-center justify-between text-xs border-t border-surface-border/60">
          <span className="text-text-muted">Kernel</span>
          <span className="font-mono text-[11px] text-text-secondary">{stats?.kernel ?? "—"}</span>
        </div>
      </div>
    </Card>
  );
}

export function SourcesCard({
  pacman,
  aur,
  chaoticAur,
  flatpak,
}: {
  pacman?: boolean;
  aur: boolean;
  chaoticAur: boolean;
  flatpak: boolean;
}) {
  const sources = [
    { name: "Pacman", active: pacman },
    { name: "AUR", active: aur },
    { name: "Chaotic-AUR", active: chaoticAur },
    { name: "Flatpak", active: flatpak },
  ];

  return (
    <Card className="space-y-4">
      <div className="flex items-center justify-between">
        <h2 className="font-semibold text-sm flex items-center gap-2">
          <Layers size={15} className="text-text-muted" />
          Package sources
        </h2>
      </div>
      <div className="grid grid-cols-2 gap-2.5">
        {sources.map((item) => (
          <div
            key={item.name}
            className="rounded-xl border border-surface-border bg-surface-subtle p-2.5 flex flex-col gap-1.5"
          >
            <span
              className={`self-start px-2 py-0.5 rounded-md text-[10px] font-medium border ${
                item.active
                  ? sourceBadgeStyle(item.name)
                  : "bg-surface text-text-muted border-surface-border"
              }`}
            >
              {item.name}
            </span>
            <span className="text-[11px] text-text-muted truncate">
              {item.active === undefined ? "Unknown" : item.active ? "Enabled" : "Disabled"}
            </span>
          </div>
        ))}
      </div>
    </Card>
  );
}

export function QuickActionsCard({ onNavigate }: { onNavigate: (path: string) => void }) {
  const actions = [
    { label: "Explore packages", path: "/explore", icon: Compass },
    { label: "Check for updates", path: "/updates", icon: RefreshCw },
    {
      label: "Install a local file",
      path: "/installer",
      icon: ArrowDownToLine,
    },
    { label: "Security & firewall", path: "/security", icon: ShieldCheck },
  ];

  return (
    <Card className="space-y-2.5">
      <h2 className="font-semibold text-sm pb-0.5">Quick actions</h2>
      {actions.map(({ label, path, icon: Icon }) => (
        <button
          key={path}
          onClick={() => onNavigate(path)}
          className="flex justify-between cursor-pointer items-center w-full rounded-lg px-3 py-2.5 bg-surface-subtle text-text-secondary hover:text-accent transition-colors"
        >
          <span className="flex items-center gap-2.5">
            <Icon size={14} className="text-text-muted" />
            {label}
          </span>
          <ChevronRight size={14} />
        </button>
      ))}
    </Card>
  );
}
