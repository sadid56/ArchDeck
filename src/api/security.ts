import { invoke } from "@tauri-apps/api/core";
import { useQuery } from "@tanstack/react-query";
import type { FirewallDetails, SecurityStatus } from "@/features/security/types";

export function useSecurityStatus() {
  return useQuery({
    queryKey: ["security-status"],
    queryFn: () => invoke<SecurityStatus>("security_status"),
  });
}

export function useFirewallDetails(name: string) {
  return useQuery({
    queryKey: ["firewall-details", name],
    queryFn: () => invoke<FirewallDetails>("firewall_details", { name }),
  });
}

export function useArchAudit(enabled: boolean) {
  return useQuery({
    queryKey: ["arch-audit"],
    queryFn: () => invoke<string>("arch_audit"),
    enabled,
  });
}
