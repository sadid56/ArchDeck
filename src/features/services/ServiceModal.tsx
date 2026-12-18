import { useEffect, useRef, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import {
  AlertTriangle,
  Check,
  CheckCircle2,
  Cog,
  Copy,
  Play,
  Power,
  PowerOff,
  RotateCw,
  Square,
  X,
} from "lucide-react";
import { Button } from "@/components/ui/Button";
import { Skeleton } from "@/components/ui/Skeleton";
import { Status } from "@/components/Status";
import type { Review } from "@/types";
import {
  formatUnitName,
  unitBadgeClass,
  type ServiceUnit,
} from "@/features/services/types";

export function ServiceModal({
  unit,
  onClose,
  review,
}: {
  unit: ServiceUnit;
  onClose: () => void;
  review: Review;
}) {
  const dialog = useRef<HTMLDialogElement>(null);
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    const el = dialog.current;
    if (el && !el.open) el.showModal();
  }, []);

  const isFailed = unit.active === "failed" || unit.sub === "failed";
  const isRunning = unit.active === "active" && unit.sub === "running";
  const { base, hasSuffix } = formatUnitName(unit.name);

  const journal = useQuery({
    queryKey: ["service-logs", unit.name],
    queryFn: () => invoke<string>("logs", { source: "", unit: unit.name }),
  });

  function copyLogs() {
    if (!journal.data) return;
    void navigator.clipboard.writeText(journal.data).then(() => {
      setCopied(true);
      setTimeout(() => setCopied(false), 1800);
    });
  }

  return (
    <dialog
      ref={dialog}
      aria-label={unit.name}
      onCancel={(e) => {
        e.preventDefault();
        onClose();
      }}
      onClick={(e) => {
        if (e.target === dialog.current) onClose();
      }}
      className="m-auto w-[min(720px,92vw)] rounded-2xl border border-surface-border bg-surface text-text-primary p-0 shadow-2xl backdrop:bg-black/65 backdrop:backdrop-blur-xs overflow-hidden"
    >
      <div className="flex items-start justify-between gap-4 p-5 border-b border-surface-border bg-surface-subtle">
        <div className="flex items-center gap-3.5 min-w-0">
          <span className="w-11 h-11 rounded-xl shrink-0 flex items-center justify-center bg-surface border border-surface-border text-text-muted">
            {isFailed ? (
              <AlertTriangle size={20} />
            ) : isRunning ? (
              <CheckCircle2 size={20} />
            ) : (
              <Cog size={20} />
            )}
          </span>
          <div className="min-w-0">
            <div className="flex items-center gap-2 flex-wrap">
              <h2 className="font-semibold text-base text-text-primary truncate">
                {base}
                {hasSuffix && (
                  <span className="font-normal text-text-muted">.service</span>
                )}
              </h2>
              <span
                className={`px-2 py-0.5 rounded-md text-[11px] font-medium border ${unitBadgeClass(isFailed, isRunning)}`}
              >
                {unit.active} · {unit.sub}
              </span>
              {unit.enabled && (
                <span className="px-2 py-0.5 rounded-md text-[11px] bg-surface text-text-muted border border-surface-border">
                  {unit.enabled}
                </span>
              )}
            </div>
            {unit.description && (
              <p className="text-xs text-text-muted mt-1 truncate">
                {unit.description}
              </p>
            )}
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

      <div className="p-5 space-y-4">
        <div className="grid grid-cols-3 gap-2.5">
          <div className="rounded-xl border border-surface-border bg-surface-subtle p-3">
            <div className="text-[11px] text-text-muted">Active State</div>
            <div className="text-xs font-medium text-text-primary mt-0.5">
              {unit.active}
            </div>
          </div>
          <div className="rounded-xl border border-surface-border bg-surface-subtle p-3">
            <div className="text-[11px] text-text-muted">Sub State</div>
            <div className="text-xs font-medium text-text-primary mt-0.5">
              {unit.sub}
            </div>
          </div>
          <div className="rounded-xl border border-surface-border bg-surface-subtle p-3">
            <div className="text-[11px] text-text-muted">Boot Startup</div>
            <div className="text-xs font-medium text-text-primary mt-0.5">
              {unit.enabled || unit.load}
            </div>
          </div>
        </div>

        <div className="rounded-xl border border-surface-border bg-[#0c0e14] overflow-hidden">
          <div className="flex items-center justify-between px-3.5 py-2 border-b border-surface-border/70 bg-surface-subtle/40">
            <span className="text-[11px] font-medium text-text-secondary">
              Recent journal logs
            </span>
            {journal.data && (
              <button
                type="button"
                onClick={copyLogs}
                className="inline-flex items-center gap-1.5 px-2 py-1 rounded-md text-[11px] text-text-secondary hover:text-text-primary hover:bg-surface-hover cursor-pointer"
              >
                {copied ? (
                  <>
                    <Check size={12} className="text-success" />
                    Copied
                  </>
                ) : (
                  <>
                    <Copy size={12} />
                    Copy
                  </>
                )}
              </button>
            )}
          </div>
          <div className="p-3.5">
            {journal.isLoading ? (
              <div className="space-y-2">
                {[0, 1, 2, 3].map((i) => (
                  <Skeleton key={i} height={14} rounded="md" />
                ))}
              </div>
            ) : journal.error ? (
              <Status state={{ error: journal.error, isFetching: false }} />
            ) : (
              <pre className="max-h-56 overflow-auto whitespace-pre-wrap select-text font-mono text-xs leading-5 text-text-secondary">
                {journal.data || "No journal entries for this unit."}
              </pre>
            )}
          </div>
        </div>

        <div className="flex items-center justify-between gap-3 pt-1">
          <div>
            {unit.enabled === "disabled" && (
              <Button
                size="sm"
                variant="secondary"
                leftIcon={<Power size={13} />}
                onClick={() => {
                  onClose();
                  review({
                    action: "service-enable",
                    title: "Enable " + unit.name + " at boot?",
                    package: { id: unit.name },
                  });
                }}
              >
                Enable at boot
              </Button>
            )}
            {unit.enabled === "enabled" && (
              <Button
                size="sm"
                variant="secondary"
                leftIcon={<PowerOff size={13} />}
                onClick={() => {
                  onClose();
                  review({
                    action: "service-disable",
                    title: "Disable " + unit.name + " at boot?",
                    package: { id: unit.name },
                  });
                }}
              >
                Disable at boot
              </Button>
            )}
          </div>
          <div className="flex items-center gap-2">
            <Button size="sm" variant="ghost" onClick={onClose}>
              Close
            </Button>
            {isRunning ? (
              <>
                <Button
                  size="sm"
                  variant="secondary"
                  leftIcon={<RotateCw size={13} />}
                  onClick={() => {
                    onClose();
                    review({
                      action: "service-restart",
                      title: "Restart " + unit.name + "?",
                      package: { id: unit.name },
                    });
                  }}
                >
                  Restart
                </Button>
                <Button
                  size="sm"
                  variant="danger"
                  leftIcon={<Square size={12} />}
                  onClick={() => {
                    onClose();
                    review({
                      action: "service-stop",
                      title: "Stop " + unit.name + "?",
                      package: { id: unit.name },
                      warning:
                        "Stopping a system service may interrupt dependent applications.",
                    });
                  }}
                >
                  Stop
                </Button>
              </>
            ) : (
              <>
                {isFailed && (
                  <Button
                    size="sm"
                    variant="secondary"
                    leftIcon={<RotateCw size={13} />}
                    onClick={() => {
                      onClose();
                      review({
                        action: "service-restart",
                        title: "Restart " + unit.name + "?",
                        package: { id: unit.name },
                        warning:
                          "Inspect the journal before restarting a service. A restart can interrupt dependent applications.",
                      });
                    }}
                  >
                    Restart
                  </Button>
                )}
                <Button
                  size="sm"
                  variant="primary"
                  leftIcon={<Play size={12} />}
                  onClick={() => {
                    onClose();
                    review({
                      action: "service-start",
                      title: "Start " + unit.name + "?",
                      package: { id: unit.name },
                    });
                  }}
                >
                  Start
                </Button>
              </>
            )}
          </div>
        </div>
      </div>
    </dialog>
  );
}
