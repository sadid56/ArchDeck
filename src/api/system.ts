import { invoke } from "@tauri-apps/api/core";
import { useQuery } from "@tanstack/react-query";
import type { ConfigStatus } from "@/features/configuration/ConfigRow";
import type { MaintenanceStats, MirrorEntry } from "@/features/maintenance/types";
import type { ServiceUnit } from "@/features/services/types";
import type { OverviewStats } from "@/features/system/OverviewCards";

export interface NewsItem {
  title: string;
  link: string;
}

export interface DependencyStatus {
  id: string;
  package: string;
  binary: string;
  feature: string;
  required: boolean;
  installed: boolean;
  source: string;
  alternativeOf: string | null;
}

export function useDependencies() {
  return useQuery({
    queryKey: ["dependencies"],
    queryFn: () => invoke<DependencyStatus[]>("dependencies"),
  });
}

export function useOverviewStats() {
  return useQuery({
    queryKey: ["overview-stats"],
    queryFn: () => invoke<OverviewStats>("overview_stats"),
  });
}

export function useMaintenanceStats() {
  return useQuery({
    queryKey: ["maintenance-stats"],
    queryFn: () => invoke<MaintenanceStats>("maintenance_stats"),
  });
}

export function useMirrors() {
  return useQuery({
    queryKey: ["mirrors"],
    queryFn: () => invoke<MirrorEntry[]>("mirrors"),
  });
}

export function useServices() {
  return useQuery({
    queryKey: ["services"],
    queryFn: () => invoke<ServiceUnit[]>("services"),
  });
}

export function useConfigs() {
  return useQuery({
    queryKey: ["configs"],
    queryFn: () => invoke<ConfigStatus>("configs"),
  });
}

export function useConfigDiff(file: string, enabled: boolean) {
  return useQuery({
    queryKey: ["config-diff", file],
    queryFn: () => invoke<string>("config_diff", { path: file }),
    enabled,
  });
}

export function useLogs(source: string, unit = "", enabled = true) {
  return useQuery({
    queryKey: unit ? ["service-logs", unit] : ["logs", source],
    queryFn: () => invoke<string>("logs", { source, unit }),
    enabled,
  });
}

export function useNews() {
  return useQuery({
    queryKey: ["news"],
    queryFn: () => invoke<NewsItem[]>("news"),
  });
}
