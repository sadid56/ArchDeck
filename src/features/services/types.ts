export interface ServiceUnit {
  name: string;
  load: string;
  active: string;
  sub: string;
  description: string;
  enabled?: string;
}

export type ServiceFilter = "all" | "running" | "failed";

export function formatUnitName(name: string) {
  const hasSuffix = name.endsWith(".service");
  return {
    base: hasSuffix ? name.slice(0, -8) : name,
    hasSuffix,
  };
}

export function unitBadgeClass(isFailed: boolean, isRunning: boolean) {
  if (isFailed) return "text-danger bg-danger/10 border-danger/25";
  if (isRunning) return "text-success bg-success/10 border-success/25";
  return "text-text-muted bg-surface-subtle border-surface-border";
}
