import { invoke } from "@tauri-apps/api/core";
import { useQuery } from "@tanstack/react-query";
import type { Package } from "../types";
export function usePackages(
  action: string,
  source: string,
  helper: string,
  query = "",
  enabled = true,
  interval?: number,
) {
  return useQuery({
    queryKey: ["packages", action, source, helper, query],
    queryFn: () =>
      invoke<Package[]>("list", {
        request: { action, package: { source }, helper, query },
      }),
    enabled,
    refetchInterval: interval,
    refetchIntervalInBackground: true,
  });
}
export function useDetails(pkg?: Partial<Package>) {
  return useQuery({
    queryKey: ["details", pkg],
    queryFn: () => invoke<string>("details", { package: pkg }),
    enabled: !!pkg,
    staleTime: 0,
  });
}
