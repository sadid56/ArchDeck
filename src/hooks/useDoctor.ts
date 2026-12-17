import { useQueries } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";

interface Check {
  kind: string;
  group: string;
  title: string;
  advice: string;
  manual?: boolean;
}
export const checks: Check[] = [
  {
    kind: "transaction",
    group: "Integrity",
    title: "Last package transaction",
    advice:
      "Check for an active package manager first. If it stopped unexpectedly, inspect package history and verify files before proceeding.",
  },
  {
    kind: "boot",
    group: "Kernel & Drivers",
    title: "Kernel boot warnings",
    advice:
      "Review matching firmware and module messages from the last 500 visible kernel warnings. A warning alone does not prove missing hardware support.",
  },
  {
    kind: "permissions",
    group: "Security",
    title: "System file permissions",
    advice:
      "Checks root ownership and group or public write bits for passwd, group, shadow, pacman.conf and fstab, plus public read access to shadow. Verify local policy before editing permissions.",
  },
  {
    kind: "cache",
    group: "Maintenance",
    title: "Package cache",
    advice:
      "Size of the first configured cache directory. Only older package versions are cleanup candidates.",
  },
  {
    kind: "journal-size",
    group: "Maintenance",
    title: "Journal storage",
    advice: "Review logs before trimming older entries.",
  },
  {
    kind: "headers",
    group: "Kernel & Drivers",
    title: "Kernel headers",
    advice:
      "Headers are needed to build external modules. Match the header package to the kernel you use.",
  },
  {
    kind: "keyring",
    group: "Integrity",
    title: "Keyring package",
    advice:
      "Check package files before troubleshooting signature errors. This check does not validate every signing key.",
  },
  {
    kind: "links",
    group: "Integrity",
    title: "System symlinks",
    manual: true,
    advice: "Inspect the owning package before replacing or deleting links.",
  },
  {
    kind: "database",
    group: "Integrity",
    title: "Package database",
    advice:
      "Inspect dependency conflicts and check Arch news before planning a full upgrade.",
  },
  {
    kind: "lock",
    group: "Integrity",
    title: "Database lock",
    advice:
      "Wait for package operations to finish. Never delete an active lock.",
  },
  {
    kind: "ignored",
    group: "Integrity",
    title: "Upgrade exclusions",
    advice:
      "Review IgnorePkg and IgnoreGroup in pacman.conf. Exclusions can cause version mismatches.",
  },
  {
    kind: "orphans",
    group: "Maintenance",
    title: "Orphan packages",
    advice: "Review the list before removing anything you still use.",
  },
  {
    kind: "space",
    group: "Maintenance",
    title: "Root filesystem",
    advice: "Review cached packages and logs before your next upgrade.",
  },
  {
    kind: "inodes",
    group: "Maintenance",
    title: "Root inodes",
    advice:
      "Too many small files can prevent new files from being created even when space remains.",
  },
  {
    kind: "mirrors",
    group: "Maintenance",
    title: "Mirrorlist",
    advice: "Rank mirrors if package downloads are slow or failing.",
  },
  {
    kind: "configs",
    group: "Configuration",
    title: "Pending merges",
    advice:
      "Compare each file with its active configuration. Preserve your local settings.",
  },
  {
    kind: "mounts",
    group: "Configuration",
    title: "Mount configuration",
    advice:
      "Check the reported fstab entries and device identifiers before rebooting.",
  },
  {
    kind: "kernel",
    group: "Kernel & Drivers",
    title: "Running kernel",
    advice:
      "After a kernel upgrade, verify your boot files and reboot into the installed kernel.",
  },
  {
    kind: "dkms",
    group: "Kernel & Drivers",
    title: "DKMS modules",
    advice: "Check the affected kernel headers and module build logs.",
  },
  {
    kind: "services",
    group: "Services",
    title: "Failed units",
    advice:
      "Inspect the journal before restarting a service. A restart can interrupt dependent applications.",
  },
  {
    kind: "journal",
    group: "System Logs",
    title: "Current boot",
    advice:
      "Only entries visible to your account are shown. Earlier errors may already be resolved.",
  },
  {
    kind: "snapshots",
    group: "Backup & Recovery",
    title: "Snapper root snapshots",
    advice:
      "Review recovery points before major changes. Local snapshots do not protect against drive failure.",
  },
  {
    kind: "files",
    group: "Integrity",
    title: "Package files",
    manual: true,
    advice:
      "Review missing paths and permissions before reinstalling an affected package.",
  },
  {
    kind: "rebuild",
    group: "Integrity",
    title: "Library rebuilds",
    manual: true,
    advice:
      "Review affected packages and rebuild them against the installed libraries.",
  },
  {
    kind: "audit",
    group: "Security",
    title: "Security advisories",
    manual: true,
    advice:
      "Review advisories and available updates. This check uses the Arch security service.",
  },
];
export const levels = [
  "critical",
  "warning",
  "unknown",
  "info",
  "unsupported",
  "passed",
  "pending",
] as const;
export type Level = (typeof levels)[number];
interface Finding {
  level: Level;
  summary: string;
  details: string;
}
export function useDoctor(group?: string) {
  const active = group ? checks.filter((row) => row.group === group) : checks;
  const queries = useQueries({
    queries: active.map(({ kind, manual }) => ({
      queryKey: ["doctor", kind],
      queryFn: () => invoke<Finding>("diagnose", { kind }),
      enabled: !manual,
      staleTime: 120000,
      refetchOnWindowFocus: false,
    })),
  });
  return queries
    .map((query, i) => {
      const result: Finding = query.error
        ? {
            level: "unknown",
            summary: "Could not complete check",
            details: String(query.error),
          }
        : (query.data ?? {
            level: "pending",
            summary: query.isFetching ? "Checking…" : "Run on demand",
            details: "",
          });
      return {
        ...active[i],
        ...result,
        loading: query.isFetching,
        updated: query.dataUpdatedAt,
        scan: () => query.refetch({ cancelRefetch: false }),
      };
    })
    .sort((a, b) => levels.indexOf(a.level) - levels.indexOf(b.level));
}
export type Report = ReturnType<typeof useDoctor>[number];
