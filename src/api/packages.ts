import { invoke } from "@tauri-apps/api/core";
import { keepPreviousData, useQueries, useQuery } from "@tanstack/react-query";
import type { Package } from "@/types";

export interface Integrations {
  pacman: boolean;
  aur: boolean;
  firmware: boolean;
  flatpak: boolean;
  chaotic_aur: boolean;
  helpers: string[];
}

export interface ChaoticStatus {
  enabled: boolean;
  keyring: boolean;
  mirrorlist: boolean;
}

export interface PageResponse {
  items: Package[];
  warnings?: string[];
  total: number;
  page: number;
  page_size: number;
  total_pages: number;
}

export interface PackagesPageRequest {
  action: string;
  source: string;
  helper: string;
  query: string;
  page: number;
  page_size: number;
  flatpak: boolean;
  identify: boolean;
  preference: string;
  separate_sources: boolean;
}

export const getIntegrations = () => invoke<Integrations>("integrations");

export function useIntegrations() {
  return useQuery({
    queryKey: ["integrations"],
    queryFn: getIntegrations,
  });
}

export function useChaoticStatus(enabled = true) {
  return useQuery({
    queryKey: ["chaotic-status"],
    queryFn: () => invoke<ChaoticStatus>("chaotic_status"),
    enabled,
  });
}

export function usePackages(
  action: string,
  source: string,
  helper: string,
  query = "",
  enabled = true,
) {
  return useQuery({
    queryKey: ["packages", action, source, helper, query],
    queryFn: () =>
      invoke<Package[]>("list", {
        request: { action, package: { source }, helper, query },
      }),
    enabled,
  });
}

export function useUpdatesQueries(sources: string[], helper: string) {
  return useQueries({
    queries: sources.map((source) => ({
      queryKey: ["packages", "updates", source, helper, ""],
      queryFn: () =>
        invoke<Package[]>("list", {
          request: { action: "updates", package: { source }, helper, query: "" },
        }),
    })),
  });
}

export function usePackagesPage(request: PackagesPageRequest, enabled: boolean) {
  return useQuery({
    queryKey: [
      "packages-page",
      request.action,
      request.source,
      request.helper,
      request.flatpak,
      request.identify,
      request.preference,
      request.separate_sources,
      request.query,
      request.page,
    ],
    queryFn: () => invoke<PageResponse>("list_page", { request }),
    enabled,
    placeholderData: keepPreviousData,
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

export function usePackageIcon(id: string, name: string, enabled = true) {
  return useQuery({
    queryKey: ["package-icon", id, name],
    queryFn: () => invoke<string | null>("package_icon", { id, name }),
    enabled,
    staleTime: Infinity,
  });
}
