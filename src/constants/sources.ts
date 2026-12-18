const LOCAL_BADGE = "bg-accent-blue/12 text-accent-blue border-accent-blue/25";

export const SOURCE_BADGE_STYLES: Record<string, string> = {
  Pacman: "bg-accent-soft text-accent border-accent/25",
  AUR: "bg-accent-purple/12 text-accent-purple border-accent-purple/25",
  "Chaotic-AUR": "bg-warning/12 text-warning border-warning/25",
  Flatpak: "bg-success/12 text-success border-success/25",
  AppImage: LOCAL_BADGE,
  Archive: LOCAL_BADGE,
  Local: LOCAL_BADGE,
  Firmware: "bg-accent-soft text-accent border-accent/25",
};

export function sourceBadgeStyle(source: string): string {
  return (
    SOURCE_BADGE_STYLES[source] ??
    "bg-surface-subtle text-text-secondary border-surface-border"
  );
}
