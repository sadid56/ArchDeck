export interface Package {
  id: string;
  name: string;
  version: string;
  description: string;
  repo: string;
  scope: string;
  source: string;
  installed: boolean;
  installed_from?: string;
}
export interface Job {
  action: string;
  title: string;
  package?: Partial<Package>;
  warning?: string;
  query?: string;
}
export type Review = (job: Job) => void;
export const defaults = {
  helper: "yay",
  flatpak: true,
  identify: false,
  tray: false,
  launch: false,
  trayIcon: "",
  auto: true,
  interval: 6,
};
export type Settings = typeof defaults;
