export interface Package {
  id: string;
  name: string;
  version: string;
  description: string;
  repo: string;
  scope: string;
  source: string;
  installed: boolean;
  alternatives?: Package[];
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

export const defaultNotifications = {
  updates: true,
  archNews: true,
  pacnew: true,
  cacheHigh: true,
  orphans: true,
  serviceFailed: true,
  dbLocked: true,
  securityAlert: true,
  rebootRequired: true,
  lowDiskSpace: true,
  journalHigh: true,
  mirrorStale: true,
};

export type NotificationPrefs = typeof defaultNotifications;

export const ACCENT_PRESETS = {
  sky: {
    label: "Sky",
    color: "#38bdf8",
    emphasis: "#0ea5e9",
    soft: "rgba(56, 189, 248, 0.12)",
  },
  violet: {
    label: "Violet",
    color: "#a78bfa",
    emphasis: "#8b5cf6",
    soft: "rgba(167, 139, 250, 0.14)",
  },
  emerald: {
    label: "Emerald",
    color: "#34d399",
    emphasis: "#10b981",
    soft: "rgba(52, 211, 153, 0.14)",
  },
  amber: {
    label: "Amber",
    color: "#fbbf24",
    emphasis: "#f59e0b",
    soft: "rgba(251, 191, 36, 0.14)",
  },
  rose: {
    label: "Rose",
    color: "#fb7185",
    emphasis: "#f43f5e",
    soft: "rgba(251, 113, 133, 0.14)",
  },
} as const;

export type AccentKey = keyof typeof ACCENT_PRESETS;

export const START_PAGES = [
  { id: "/", label: "Overview" },
  { id: "/updates", label: "Updates" },
  { id: "/explore", label: "Explore" },
  { id: "/installed", label: "Installed" },
  { id: "/maintenance", label: "Maintenance" },
] as const;

export type StartPage = (typeof START_PAGES)[number]["id"];

export const defaults = {
  helper: "yay",
  preference: "Automatic",
  mergeSources: true,
  showSources: true,
  warnSwitch: true,
  flatpak: true,
  identify: false,
  tray: false,
  launch: false,
  trayIcon: "",
  accent: "sky" as AccentKey,
  startPage: "/" as StartPage,
  auto: true,
  interval: 6,
  watchInterval: 30,
  notifications: defaultNotifications,
};

export type Settings = typeof defaults;

export function sanitizeSettings(raw: unknown): Settings {
  const parsed =
    raw && typeof raw === "object" ? (raw as Partial<Record<keyof Settings, unknown>>) : {};
  const accent =
    typeof parsed.accent === "string" && parsed.accent in ACCENT_PRESETS
      ? (parsed.accent as AccentKey)
      : defaults.accent;
  const startPage = START_PAGES.some((p) => p.id === parsed.startPage)
    ? (parsed.startPage as StartPage)
    : defaults.startPage;
  const notifications =
    parsed.notifications && typeof parsed.notifications === "object"
      ? {
          ...defaultNotifications,
          ...(parsed.notifications as Partial<NotificationPrefs>),
        }
      : { ...defaultNotifications };

  return {
    ...defaults,
    ...(parsed as Partial<Settings>),
    accent,
    startPage,
    notifications,
  };
}
