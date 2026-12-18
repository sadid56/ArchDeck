import { useEffect } from "react";
import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import { useNavigate } from "react-router-dom";
import { Activity, Database, HardDrive, Package } from "lucide-react";
import { Status } from "@/components/Status";
import { StatCard } from "@/components/ui/StatCard";
import {
  NewsCard,
  QuickActionsCard,
  ResourcesCard,
  SourcesCard,
  type OverviewStats,
} from "@/features/system/OverviewCards";
import { usePackages } from "@/hooks/usePackages";
import type { Settings } from "@/types";

export function Overview({ settings }: { settings: Settings }) {
  const navigate = useNavigate();
  const packages = usePackages("installed", "Pacman", settings.helper);

  useEffect(() => {
    if (packages.data) {
      void invoke("inventory_ready", { count: packages.data.length });
    }
  }, [packages.data]);

  const stats = useQuery({
    queryKey: ["overview-stats"],
    queryFn: () => invoke<OverviewStats>("overview_stats"),
  });

  const integrations = useQuery({
    queryKey: ["integrations"],
    queryFn: () =>
      invoke<{ aur: boolean; flatpak: boolean; chaotic_aur: boolean }>(
        "integrations",
      ),
  });

  const metrics = [
    {
      label: "Installed packages",
      value: packages.data?.length.toLocaleString(),
      icon: Package,
      path: "/installed",
    },
    {
      label: "Package cache",
      value: stats.data?.cache_size,
      icon: HardDrive,
      path: "/maintenance",
    },
    {
      label: "Orphans",
      value: stats.data?.orphans_count,
      icon: Database,
      path: "/maintenance",
    },
    {
      label: "Failed units",
      value: stats.data?.failed_units,
      icon: Activity,
      path: "/services",
    },
  ];

  return (
    <>
      <div className="grid grid-cols-4 gap-3">
        {metrics.map(({ icon, label, value, path }) => (
          <StatCard
            key={label}
            label={label}
            value={value}
            icon={icon}
            onClick={() => navigate(path)}
          />
        ))}
      </div>

      {packages.error && (
        <Status state={{ error: packages.error, isFetching: false }} />
      )}

      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        <ResourcesCard stats={stats.data} />
        <SourcesCard
          aur={!!integrations.data?.aur}
          chaoticAur={!!integrations.data?.chaotic_aur}
          flatpak={!!(settings.flatpak && integrations.data?.flatpak)}
        />
      </div>

      <div className="grid grid-cols-[1.3fr_1fr] gap-4 items-start">
        <NewsCard />
        <QuickActionsCard onNavigate={(path) => navigate(path)} />
      </div>
    </>
  );
}
