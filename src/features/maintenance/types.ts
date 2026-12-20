import type { HardDrive } from "lucide-react";

export interface MaintenanceStats {
  cache_size: string;
  orphans_count: number | null;
  journal_size: string;
  standard_mirrors: boolean;
  mirror_age_days: number | null;
  db_lock?: { path: string; age_seconds: number; minimum_seconds: number; identity: string } | null;
  db_locked: boolean | null;
}

export interface MirrorEntry {
  repo: string;
  url: string;
  host: string;
  latency_ms: number | null;
}

export interface TaskItem {
  action: string;
  title: string;
  description: string;
  buttonLabel: string;
  icon: typeof HardDrive;
  disabled?: boolean;
}

export function pingClass(ms: number | null) {
  if (ms === null || ms >= 250) {
    return "bg-danger/10 text-danger border-danger/25";
  }
  if (ms < 100) {
    return "bg-success/10 text-success border-success/25";
  }
  return "bg-surface-subtle text-text-secondary border-surface-border";
}
