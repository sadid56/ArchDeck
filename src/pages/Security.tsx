import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import {
  ChevronRight,
  FileLock2,
  Flame,
  RefreshCw,
  Shield,
  ShieldCheck,
} from "lucide-react";
import { Button } from "@/components/ui/Button";
import { Card } from "@/components/ui/Card";
import { StatCard } from "@/components/ui/StatCard";
import { Skeleton } from "@/components/ui/Skeleton";
import { Status } from "@/components/Status";
import { FirewallModal } from "@/features/security/FirewallModal";
import { AdvisorySection } from "@/features/security/AdvisorySection";
import {
  formatPermissionDetail,
  parseAdvisories,
  type FirewallService,
  type SecurityStatus,
} from "@/features/security/types";
import type { Review } from "@/types";

export function Security({ review }: { review: Review }) {
  const [selectedFw, setSelectedFw] = useState<FirewallService | null>(null);

  const status = useQuery({
    queryKey: ["security-status"],
    queryFn: () => invoke<SecurityStatus>("security_status"),
  });

  const data = status.data;
  const audit = useQuery({
    queryKey: ["arch-audit"],
    queryFn: () => invoke<string>("arch_audit"),
    enabled: !!data?.arch_audit_installed,
  });

  const activeFirewall = data?.firewalls.find((f) => f.active === "active");
  const badPerms = data?.permissions.filter((p) => !p.ok).length ?? 0;
  const advisories =
    audit.data !== undefined ? parseAdvisories(audit.data) : undefined;

  return (
    <>
      <div className="flex items-center justify-between gap-3">
        <div className="text-text-muted">
          Firewall status, critical file permissions, and package advisories
        </div>
        <Button
          size="sm"
          variant="secondary"
          className="h-8 rounded-lg"
          leftIcon={
            <RefreshCw
              size={14}
              className={status.isFetching ? "animate-spin" : ""}
            />
          }
          disabled={status.isFetching}
          onClick={() => status.refetch()}
        >
          Refresh
        </Button>
      </div>

      {status.isLoading ? (
        <div className="space-y-4">
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
            {[0, 1, 2].map((i) => (
              <Skeleton key={i} height={92} rounded="xl" />
            ))}
          </div>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            <Skeleton height={180} rounded="xl" />
            <Skeleton height={180} rounded="xl" />
          </div>
          <Skeleton height={96} rounded="xl" />
        </div>
      ) : status.error ? (
        <Status state={{ error: status.error, isFetching: false }} />
      ) : (
        <>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
            <StatCard
              label="Firewall"
              value={activeFirewall ? activeFirewall.name : "Inactive"}
              icon={Flame}
            />
            <StatCard
              label="System permissions"
              value={badPerms === 0 ? "Protected" : `${badPerms} issues`}
              icon={FileLock2}
            />
            <StatCard
              label="Security advisories"
              value={
                data?.arch_audit_installed
                  ? advisories !== undefined
                    ? advisories.length > 0
                      ? `${advisories.length} found`
                      : "Clean"
                    : "Not scanned"
                  : "Not installed"
              }
              icon={ShieldCheck}
            />
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            <Card className="space-y-2">
              <h2 className="font-semibold text-xs text-text-secondary flex items-center gap-2 pb-1">
                <Shield size={14} className="text-text-muted" />
                Firewall services
              </h2>
              <div className="divide-y divide-surface-border/70">
                {data?.firewalls.map((fw) => {
                  const isActive = fw.active === "active";
                  const notInstalled = fw.load === "not-found";
                  return (
                    <button
                      key={fw.name}
                      type="button"
                      disabled={notInstalled}
                      onClick={() => setSelectedFw(fw)}
                      className="w-full py-2.5 first:pt-1 last:pb-0 flex items-center justify-between gap-3 text-left cursor-pointer disabled:cursor-default hover:opacity-90"
                    >
                      <div className="min-w-0">
                        <div className="font-medium text-xs text-text-primary">
                          {fw.name}
                        </div>
                        <div className="text-[11px] text-text-muted">
                          {notInstalled
                            ? "Unit not installed"
                            : isActive
                              ? "Click to view & edit rules"
                              : `Loaded (${fw.active}) · Click to manage`}
                        </div>
                      </div>
                      <div className="flex items-center gap-2 shrink-0">
                        <span
                          className={`px-2 py-0.5 rounded-md text-[11px] font-medium border ${
                            isActive
                              ? "bg-success/10 text-success border-success/25"
                              : notInstalled
                                ? "bg-surface-subtle text-text-muted border-surface-border opacity-70"
                                : "bg-surface-subtle text-text-secondary border-surface-border"
                          }`}
                        >
                          {isActive
                            ? "Active"
                            : notInstalled
                              ? "Not installed"
                              : "Inactive"}
                        </span>
                        {!notInstalled && (
                          <ChevronRight size={14} className="text-text-muted" />
                        )}
                      </div>
                    </button>
                  );
                })}
              </div>
            </Card>

            <Card className="space-y-2">
              <h2 className="font-semibold text-xs text-text-secondary flex items-center gap-2 pb-1">
                <FileLock2 size={14} className="text-text-muted" />
                Critical file permissions
              </h2>
              <div className="divide-y divide-surface-border/70">
                {data?.permissions.map((perm) => (
                  <div
                    key={perm.path}
                    className="py-2.5 first:pt-1 last:pb-0 flex items-center justify-between gap-3"
                  >
                    <div className="min-w-0">
                      <div className="font-mono text-xs text-text-primary truncate">
                        {perm.path}
                      </div>
                      <div className="text-[11px] text-text-muted font-mono">
                        {formatPermissionDetail(perm.detail)}
                      </div>
                    </div>
                    <span
                      className={`shrink-0 px-2 py-0.5 rounded-md text-[11px] font-medium border ${
                        perm.ok
                          ? "bg-success/10 text-success border-success/25"
                          : "bg-danger/10 text-danger border-danger/25"
                      }`}
                    >
                      {perm.ok ? "Protected" : "Issue"}
                    </span>
                  </div>
                ))}
              </div>
            </Card>
          </div>

          <AdvisorySection
            installed={data?.arch_audit_installed}
            isFetching={audit.isFetching}
            error={audit.error}
            advisories={advisories}
            onScan={() => audit.refetch()}
          />
        </>
      )}

      {selectedFw && (
        <FirewallModal
          key={selectedFw.name}
          fw={selectedFw}
          onClose={() => setSelectedFw(null)}
          review={review}
        />
      )}
    </>
  );
}
