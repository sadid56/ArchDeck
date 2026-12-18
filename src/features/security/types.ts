export interface FirewallService {
  name: string;
  active: string;
  load: string;
}

export interface FilePermission {
  path: string;
  ok: boolean;
  detail: string;
}

export interface SecurityStatus {
  firewalls: FirewallService[];
  permissions: FilePermission[];
  arch_audit_installed: boolean;
}

export interface UfwRule {
  action: string;
  proto: string;
  port: string;
  from: string;
  direction: string;
  comment: string;
  v6: boolean;
}

export interface FirewallDetails {
  name: string;
  ufw_rules: UfwRule[];
  config_preview: string | null;
}

export interface Advisory {
  pkg: string;
  severity: "Critical" | "High" | "Medium" | "Low" | "Info";
  cves: string[];
  updateTo?: string;
  raw: string;
}

const SEVERITY_ORDER: Record<Advisory["severity"], number> = {
  Critical: 0,
  High: 1,
  Medium: 2,
  Low: 3,
  Info: 4,
};

export const SEVERITY_BADGE: Record<Advisory["severity"], string> = {
  Critical: "bg-danger/15 text-danger border-danger/30",
  High: "bg-danger/10 text-danger border-danger/25",
  Medium: "bg-warning/10 text-warning border-warning/25",
  Low: "bg-accent-soft text-accent border-accent/25",
  Info: "bg-surface-subtle text-text-secondary border-surface-border",
};

export function parseAdvisories(raw: string): Advisory[] {
  return raw
    .split("\n")
    .map((l) => l.trim())
    .filter(Boolean)
    .map((line) => {
      const pkgMatch = line.match(/^Package\s+([^\s]+)\s+is\s+affected/i);
      const cves = line.match(/CVE-\d{4}-\d+/g) ?? [];
      const updateMatch = line.match(/Update\s+to\s+([^\s!]+)/i);
      const lower = line.toLowerCase();
      const severity: Advisory["severity"] = lower.includes("critical")
        ? "Critical"
        : lower.includes("high")
          ? "High"
          : lower.includes("medium")
            ? "Medium"
            : lower.includes("low")
              ? "Low"
              : "Info";

      return {
        pkg: pkgMatch?.[1] ?? "",
        severity,
        cves: Array.from(new Set(cves)),
        updateTo: updateMatch?.[1],
        raw: line,
      };
    })
    .sort((a, b) => SEVERITY_ORDER[a.severity] - SEVERITY_ORDER[b.severity]);
}

export function ruleBadgeClass(action: string) {
  if (action === "allow") return "bg-success/10 text-success border-success/25";
  if (action === "deny" || action === "reject") {
    return "bg-danger/10 text-danger border-danger/25";
  }
  return "bg-warning/10 text-warning border-warning/25";
}

export function formatPermissionDetail(detail: string) {
  return detail.replace(/^UID 0\b/, "root");
}
