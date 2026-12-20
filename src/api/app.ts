import { invoke } from "@tauri-apps/api/core";
import { useQuery } from "@tanstack/react-query";
import type { NotificationPrefs, Package } from "@/types";

export interface BackgroundOptions {
  tray: boolean;
  auto: boolean;
  interval: number;
  watchInterval: number;
  trayIcon: string;
  notifications: NotificationPrefs;
}

export interface TransactionRequest {
  action: string;
  query?: string;
  package?: Partial<Package>;
  helper: string;
}

export function useVersion() {
  return useQuery({
    queryKey: ["version"],
    queryFn: () => invoke<string>("version"),
  });
}

export function useLatestRelease() {
  return useQuery({
    queryKey: ["release"],
    queryFn: () => invoke<string>("release"),
    enabled: false,
  });
}

export const configureBackground = (options: BackgroundOptions) =>
  invoke<void>("configure_background", { options });

export const guardWindow = (active: boolean) => invoke<void>("guard_window", { active });

export const takePendingRoute = () => invoke<string | null>("take_pending_route");

export const inventoryReady = (count: number) => invoke<void>("inventory_ready", { count });

export const runTransaction = (request: TransactionRequest) =>
  invoke<string>("transaction", { request });

export const setAutostart = (enabled: boolean) => invoke<void>("autostart", { enabled });

export const setTrayIcon = (path: string) => invoke<void>("tray_icon", { path });

export const sendTerminalInput = (data: string) => invoke<void>("input", { data });

export const resizeTerminal = (cols: number, rows: number) =>
  invoke<void>("resize", { cols, rows });

export const notifyDesktop = (title: string, body: string) =>
  invoke<void>("notify_desktop", { title, body });
