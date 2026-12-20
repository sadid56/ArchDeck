import { useEffect, useRef, useState } from "react";
import { openUrl } from "@tauri-apps/plugin-opener";
import { ArrowDownToLine, ArrowUpRight, Trash2, X } from "lucide-react";
import { Button } from "@/components/ui/Button";
import { Skeleton } from "@/components/ui/Skeleton";
import { Status } from "@/components/Status";
import { useDetails } from "@/api";
import type { Package, Review } from "@/types";
import { AppIcon, SourceBadge } from "@/features/packages/PackageIcons";
import { PkgbuildViewer } from "@/features/packages/PkgbuildViewer";

const HIDDEN_KEYS = new Set([
  "name",
  "version",
  "description",
  "installed size",
  "download size",
  "size",
  "installed",
  "download",
  "votes",
  "maintainer",
  "licenses",
  "license",
  "architecture",
  "arch",
  "validated by",
  "md5 sum",
  "sha-256 sum",
  "signatures",
  "commit",
]);

function PackageInfoContent({ pkg, showBuild }: { pkg: Package; showBuild: boolean }) {
  const isAur = pkg.source === "AUR";
  const info = useDetails(
    isAur && showBuild ? { id: pkg.id, repo: pkg.repo, source: "PKGBUILD" } : pkg,
  );

  if (info.isLoading || (showBuild && info.isFetching)) {
    return (
      <div className="space-y-3">
        <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
          {[0, 1, 2, 3].map((i) => (
            <Skeleton key={i} height={54} rounded="xl" />
          ))}
        </div>
        <Skeleton height={160} rounded="xl" />
      </div>
    );
  }

  if (info.error) {
    return <Status state={{ error: info.error, isFetching: false }} />;
  }

  const raw = info.data ?? "";
  if (showBuild) {
    return <PkgbuildViewer key={pkg.id} raw={raw} updating={pkg.installed} />;
  }

  const lines = raw.split("\n");
  const fields: { key: string; value: string }[] = [];
  let structured = true;

  for (const line of lines) {
    if (!line.trim()) continue;
    if (
      line.trim() === "Installed files" ||
      /^[\w@.+_-]+\s+\//.test(line) ||
      line.startsWith("/")
    ) {
      break;
    }
    if (/^\s+/.test(line) && fields.length) {
      fields[fields.length - 1].value += "\n" + line.trim();
      continue;
    }
    const match = line.match(/^([A-Za-z0-9 /_-]+?)\s*:\s*(.*)$/);
    if (match) {
      fields.push({ key: match[1].trim(), value: match[2].trim() });
    } else {
      structured = false;
      break;
    }
  }

  if (!structured || fields.length < 2) {
    return (
      <pre className="max-h-[46vh] overflow-auto select-text text-xs leading-5 text-text-secondary bg-surface-subtle p-4 rounded-xl border border-surface-border whitespace-pre-wrap">
        {raw || "No details available."}
      </pre>
    );
  }

  const pick = (names: string[]) => fields.find((f) => names.includes(f.key.toLowerCase()))?.value;
  const aurUninstalled = pkg.source === "AUR" && !pkg.installed;

  const highlights = [
    { label: "Version", value: pick(["version"]) || pkg.version || "—" },
    {
      label: aurUninstalled ? "Votes" : "Size",
      value: aurUninstalled
        ? pick(["votes"]) || "—"
        : pick(["installed size", "download size", "size", "installed", "download"]) || "—",
    },
    { label: "License", value: pick(["licenses", "license"]) || "—" },
    {
      label: aurUninstalled ? "Maintainer" : "Architecture",
      value: aurUninstalled
        ? pick(["maintainer"]) || "—"
        : pick(["architecture", "arch", "repository", "origin"]) || pkg.repo || "—",
    },
  ];

  const rest = fields.filter(
    (f) => !HIDDEN_KEYS.has(f.key.toLowerCase()) && f.value && f.value !== "None",
  );

  return (
    <div className="space-y-3">
      <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
        {highlights.map((item) => (
          <div
            key={item.label}
            className="rounded-xl border border-surface-border bg-surface-subtle px-3 py-2.5"
          >
            <div className="text-[10px] uppercase tracking-wider text-text-muted">{item.label}</div>
            <div className="text-xs font-semibold text-text-primary mt-1 truncate select-text">
              {item.value}
            </div>
          </div>
        ))}
      </div>

      {rest.length > 0 && (
        <div className="max-h-[38vh] overflow-y-auto rounded-xl border border-surface-border bg-surface-subtle p-3.5 grid grid-cols-1 sm:grid-cols-2 gap-x-5 gap-y-2.5">
          {rest.map(({ key, value }, i) => (
            <div key={`${key}-${i}`} className="min-w-0 text-xs">
              <div className="text-[11px] font-medium text-text-muted">{key}</div>
              <div className="text-text-primary select-text break-words whitespace-pre-line mt-0.5">
                {key.toLowerCase() === "url" && value.startsWith("http") ? (
                  <button
                    type="button"
                    onClick={() => openUrl(value)}
                    className="inline-flex items-center gap-1 text-accent hover:underline text-left break-all cursor-pointer"
                  >
                    {value}
                    <ArrowUpRight size={12} className="shrink-0" />
                  </button>
                ) : (
                  value
                )}
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}

export function PackageModal({
  pkg: primary,
  explore = false,
  onClose,
  review,
  updates = false,
}: {
  pkg: Package;
  onClose: () => void;
  review: Review;
  updates?: boolean;
  explore?: boolean;
}) {
  const [index, select] = useState(0);
  const choices = [primary, ...(primary.alternatives ?? [])];
  const pkg = choices[index];
  const dialog = useRef<HTMLDialogElement>(null);
  const [showBuild, setShowBuild] = useState(false);

  useEffect(() => {
    const el = dialog.current;
    if (el && !el.open) el.showModal();
  }, []);

  const remove = pkg.installed;
  const firmware = pkg.source === "Firmware";
  const isAur = pkg.source === "AUR";

  return (
    <dialog
      ref={dialog}
      aria-label={pkg.name}
      onCancel={(e) => {
        e.preventDefault();
        onClose();
      }}
      onClick={(e) => {
        if (e.target === dialog.current) onClose();
      }}
      className={`m-auto ${showBuild ? "w-[min(880px,94vw)]" : "w-[min(720px,92vw)]"} max-h-[94vh] rounded-2xl border border-surface-border bg-surface text-text-primary p-0 shadow-2xl backdrop:bg-black/65 backdrop:backdrop-blur-xs overflow-y-auto`}
    >
      <div className="flex items-start justify-between gap-4 p-5 border-b border-surface-border bg-surface-subtle">
        <div className="flex items-center gap-3.5 min-w-0">
          <AppIcon pkg={pkg} size="lg" />
          <div className="min-w-0">
            <div className="flex items-center gap-2 flex-wrap">
              <h2 className="font-semibold text-base text-text-primary truncate">{pkg.name}</h2>
              <SourceBadge source={pkg.source} />
              {pkg.installed && (
                <span className="rounded-md text-[11px] px-2 py-0.5 bg-accent-soft text-accent border border-accent/25">
                  {pkg.installed_from && pkg.installed_from !== pkg.source
                    ? `Installed · ${pkg.installed_from}`
                    : "Installed"}
                </span>
              )}
            </div>
            <p className="text-text-muted mt-1 truncate tabular-nums">
              {[
                pkg.version,
                pkg.scope,
                pkg.repo && pkg.repo.toLowerCase() !== pkg.name.toLowerCase() ? pkg.repo : "",
              ]
                .filter(Boolean)
                .join(" · ")}
            </p>
          </div>
        </div>
        <button
          type="button"
          onClick={onClose}
          aria-label="Close"
          className="p-1.5 rounded-lg text-text-muted hover:text-text-primary hover:bg-surface-hover cursor-pointer"
        >
          <X size={16} />
        </button>
      </div>

      <div className={showBuild ? "px-5 py-3 space-y-3" : "p-5 space-y-4"}>
        {!showBuild && choices.length > 1 && (
          <label className="flex items-center justify-between gap-3 text-sm">
            Install source
            <select
              className="bg-surface-subtle rounded-md border border-surface-border p-2"
              value={index}
              onChange={(e) => {
                select(Number(e.target.value));
                setShowBuild(false);
              }}
            >
              {choices.map((p, i) => (
                <option key={i} value={i}>
                  {p.source === "Pacman" ? p.repo : p.source} · {p.version}
                </option>
              ))}
            </select>
          </label>
        )}
        {!showBuild && pkg.description && (
          <p className="text-xs text-text-secondary leading-relaxed">{pkg.description}</p>
        )}

        <PackageInfoContent pkg={pkg} showBuild={showBuild} />

        <div className="flex items-center justify-between gap-3 pt-1">
          <div>
            {isAur && (
              <Button
                size="sm"
                variant="secondary"
                onClick={() => {
                  if (dialog.current) dialog.current.scrollTop = 0;
                  setShowBuild((v) => !v);
                }}
              >
                {showBuild ? "Package details" : "View PKGBUILD"}
              </Button>
            )}
          </div>
          <div className="flex items-center gap-2">
            <Button size="sm" variant="ghost" onClick={onClose}>
              Close
            </Button>
            {explore &&
              remove &&
              ["AUR", "Pacman", "Chaotic-AUR"].includes(pkg.source) &&
              pkg.installed_from !== pkg.source && (
                <Button
                  size="sm"
                  variant="secondary"
                  onClick={() => {
                    onClose();
                    review({
                      action: "switch",
                      package: pkg,
                      title: "Change package source?",
                      warning: `Current source: ${pkg.installed_from || "Unknown"}. Install from ${pkg.source} (${pkg.version}). This may reinstall or downgrade ${pkg.id} and replace local changes. ${isAur ? "Review the PKGBUILD before building." : ""}`,
                    });
                  }}
                >
                  Switch source
                </Button>
              )}
            {pkg.source === "AppImage" && pkg.scope === "External" && (
              <span className="text-text-muted">Managed outside ArchDeck</span>
            )}
            {(!updates || firmware) && !(pkg.source === "AppImage" && pkg.scope === "External") && (
              <Button
                size="sm"
                variant={remove && !firmware ? "danger" : "primary"}
                leftIcon={
                  remove && !firmware ? <Trash2 size={13} /> : <ArrowDownToLine size={13} />
                }
                onClick={() => {
                  onClose();
                  review({
                    action: firmware ? "firmware" : remove ? "remove" : "install",
                    package: pkg,
                    title:
                      (firmware ? "Update " : remove ? "Remove " : "Install ") + pkg.name + "?",
                    warning:
                      pkg.source === "AUR" && !remove
                        ? "Inspect the PKGBUILD and helper prompts before building community packages."
                        : undefined,
                  });
                }}
              >
                {firmware ? "Update" : remove ? "Uninstall" : "Install"}
              </Button>
            )}
          </div>
        </div>
      </div>
    </dialog>
  );
}
