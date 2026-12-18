import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import { Package as Box } from "lucide-react";
import { sourceBadgeStyle } from "@/constants/sources";
import type { Package } from "@/types";

function remoteIconUrl(pkg: Package): string {
  const normalized = pkg.id
    .toLowerCase()
    .replace(/-(bin|git|appimage|stable|desktop)$/i, "");
  return `https://raw.githubusercontent.com/PapirusDevelopmentTeam/papirus-icon-theme/master/Papirus/64x64/apps/${encodeURIComponent(normalized)}.svg`;
}

export function SourceBadge({
  source,
  size = "sm",
}: {
  source: string;
  size?: "xs" | "sm";
}) {
  const sizing =
    size === "xs" ? "text-[10px] px-1.5 py-0.5" : "text-[11px] px-2 py-0.5";

  return (
    <span
      className={`shrink-0 rounded-md font-medium border ${sizing} ${sourceBadgeStyle(source)}`}
    >
      {source}
    </span>
  );
}

export function AppIcon({
  pkg,
  size = "md",
}: {
  pkg: Package;
  size?: "md" | "lg";
}) {
  const [remoteFailed, setRemoteFailed] = useState(false);
  const icon = useQuery({
    queryKey: ["package-icon", pkg.id, pkg.name],
    queryFn: () =>
      invoke<string | null>("package_icon", { id: pkg.id, name: pkg.name }),
    staleTime: Infinity,
    retry: false,
  });

  const boxSize =
    size === "lg" ? "w-12 h-12 rounded-xl" : "w-10 h-10 rounded-lg";
  const glyphSize = size === "lg" ? 22 : 18;
  const src =
    icon.data ??
    (!icon.isLoading &&
    !remoteFailed &&
    ["AUR", "Chaotic-AUR", "Pacman"].includes(pkg.source)
      ? remoteIconUrl(pkg)
      : null);

  return (
    <span
      className={`${boxSize} shrink-0 flex items-center justify-center overflow-hidden bg-accent-soft text-accent border border-surface-border/60`}
    >
      {src ? (
        <img
          src={src}
          alt={pkg.name}
          onError={() => setRemoteFailed(true)}
          className="w-full h-full object-contain p-1.5"
        />
      ) : (
        <Box size={glyphSize} />
      )}
    </span>
  );
}
