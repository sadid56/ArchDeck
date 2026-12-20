import { useEffect, useRef, useState } from "react";
import { Plus, Shield, Trash2, X } from "lucide-react";
import { useFirewallDetails } from "@/api";
import { Button } from "@/components/ui/Button";
import { EmptyState } from "@/components/ui/EmptyState";
import { Input } from "@/components/ui/Input";
import { Skeleton } from "@/components/ui/Skeleton";
import { Status } from "@/components/Status";
import type { Review } from "@/types";
import { ruleBadgeClass, type FirewallService } from "@/features/security/types";

export function FirewallModal({
  fw,
  onClose,
  review,
}: {
  fw: FirewallService;
  onClose: () => void;
  review: Review;
}) {
  const dialog = useRef<HTMLDialogElement>(null);
  const [ruleAction, setRuleAction] = useState<"allow" | "deny" | "limit">("allow");
  const [port, setPort] = useState("");
  const [proto, setProto] = useState<"tcp" | "udp" | "any">("tcp");

  useEffect(() => {
    const el = dialog.current;
    if (el && !el.open) el.showModal();
  }, []);

  const details = useFirewallDetails(fw.name);

  const isActive = fw.active === "active";
  const isUfw = fw.name === "ufw";
  const isFirewalld = fw.name === "firewalld";
  const trimmedPort = port.trim();
  const validPort = /^\d{1,5}(:\d{1,5})?$/.test(trimmedPort);
  const validFwPort = /^\d{1,5}(-\d{1,5})?$/.test(trimmedPort);
  const spec = proto === "any" ? trimmedPort : `${trimmedPort}/${proto}`;
  const fwSpec = `${trimmedPort}/${proto === "any" ? "tcp" : proto}`;

  return (
    <dialog
      ref={dialog}
      aria-label={fw.name}
      onCancel={(e) => {
        e.preventDefault();
        onClose();
      }}
      onClick={(e) => {
        if (e.target === dialog.current) onClose();
      }}
      className="m-auto w-[min(680px,92vw)] rounded-2xl border border-surface-border bg-surface text-text-primary p-0 shadow-2xl backdrop:bg-black/65 backdrop:backdrop-blur-xs overflow-hidden"
    >
      <div className="flex items-center justify-between gap-4 p-5 border-b border-surface-border bg-surface-subtle">
        <div className="flex items-center gap-3 min-w-0">
          <span className="w-10 h-10 rounded-xl shrink-0 flex items-center justify-center bg-surface border border-surface-border text-text-muted">
            <Shield size={18} />
          </span>
          <div className="min-w-0">
            <div className="flex items-center gap-2">
              <h2 className="font-semibold text-base text-text-primary">{fw.name}</h2>
              <span
                className={`px-2 py-0.5 rounded-md text-[11px] font-medium border ${
                  isActive
                    ? "bg-success/10 text-success border-success/25"
                    : "bg-surface text-text-secondary border-surface-border"
                }`}
              >
                {isActive ? "Service active" : fw.active}
              </span>
            </div>
            <p className="text-xs text-text-muted mt-0.5">
              {isUfw
                ? "Uncomplicated Firewall rules (/etc/ufw)"
                : fw.name === "nftables"
                  ? "Kernel packet filtering (/etc/nftables.conf)"
                  : "Dynamic firewall daemon (/etc/firewalld)"}
            </p>
          </div>
        </div>
        <div className="flex items-center gap-2">
          <Button
            size="sm"
            disabled={fw.active === "unknown"}
            variant={isActive ? "danger" : "primary"}
            onClick={() => {
              onClose();
              if (isUfw) {
                review({
                  action: isActive ? "ufw-disable" : "ufw-enable",
                  title: isActive ? "Disable UFW firewall?" : "Enable UFW firewall?",
                  warning: isActive
                    ? "Disabling the firewall exposes listening ports."
                    : "Enabling UFW may disconnect SSH. Confirm that your management port is allowed first.",
                });
              } else {
                review({
                  action: isActive ? "service-stop" : "service-start",
                  title: `${isActive ? "Stop" : "Start"} ${fw.name}?`,
                  package: { id: `${fw.name}.service` },
                });
              }
            }}
          >
            {isActive ? "Disable" : "Enable"}
          </Button>
          <button
            type="button"
            onClick={onClose}
            aria-label="Close"
            className="p-1.5 rounded-lg text-text-muted hover:text-text-primary hover:bg-surface-hover cursor-pointer"
          >
            <X size={16} />
          </button>
        </div>
      </div>

      <div className="p-5 space-y-4">
        {isUfw && (
          <div className="flex gap-2">
            <Button
              size="sm"
              variant="secondary"
              onClick={() => {
                onClose();
                review({
                  action: "ufw-status",
                  title: "Read live UFW status?",
                  warning:
                    "Runs sudo ufw status verbose. The service state alone does not verify active rules.",
                });
              }}
            >
              Live status
            </Button>
            <Button
              size="sm"
              variant="danger"
              leftIcon={<Trash2 size={13} />}
              onClick={() => {
                onClose();
                review({
                  action: "ufw-delete",
                  title: "Review numbered UFW rules?",
                  warning:
                    "Choose a live rule number in the terminal. Check IPv4 or IPv6, source and direction before confirming. Removing access rules can disconnect SSH.",
                });
              }}
            >
              Delete by number
            </Button>
          </div>
        )}
        {details.isLoading ? (
          <div className="space-y-2">
            {[0, 1, 2].map((i) => (
              <Skeleton key={i} height={42} rounded="xl" />
            ))}
          </div>
        ) : details.error && !isUfw ? (
          <Status state={{ error: details.error, isFetching: false }} />
        ) : isUfw ? (
          <>
            {details.error ? (
              <Status state={{ error: details.error, isFetching: false }} />
            ) : (
              <div className="space-y-2">
                <div className="text-xs font-semibold text-text-secondary">
                  Configured rules ({details.data?.ufw_rules.length ?? 0})
                </div>
                {details.data && details.data.ufw_rules.length > 0 ? (
                  <div className="max-h-64 overflow-auto divide-y divide-surface-border rounded-xl border border-surface-border bg-surface-subtle">
                    {details.data.ufw_rules.map((rule, idx) => {
                      const ruleSpec =
                        rule.proto === "any" ? rule.port : `${rule.port}/${rule.proto}`;
                      return (
                        <div
                          key={`${rule.v6 ? "v6" : "v4"}-${rule.action}-${ruleSpec}-${idx}`}
                          className="flex items-center justify-between gap-3 px-3.5 py-2.5"
                        >
                          <div className="flex items-center gap-2.5 min-w-0 flex-wrap">
                            <span
                              className={`px-2 py-0.5 rounded-md text-[10px] font-medium uppercase border ${ruleBadgeClass(rule.action)}`}
                            >
                              {rule.action}
                            </span>
                            <span className="font-mono text-xs text-text-primary">{ruleSpec}</span>
                            <span className="text-[11px] text-text-muted">
                              {rule.direction} · {rule.from} · {rule.v6 ? "IPv6" : "IPv4"}
                            </span>
                            {rule.comment && (
                              <span className="text-[11px] text-text-secondary truncate">
                                · {rule.comment}
                              </span>
                            )}
                          </div>
                        </div>
                      );
                    })}
                  </div>
                ) : (
                  <EmptyState
                    icon={<Shield size={20} />}
                    title="No custom UFW rules"
                    description="Add a port rule below to allow, deny, or rate-limit traffic."
                    className="py-6"
                  />
                )}
              </div>
            )}

            <div className="rounded-xl border border-surface-border bg-surface-subtle p-3.5 space-y-2.5">
              <div className="text-xs font-semibold text-text-secondary">Add rule</div>
              <div className="flex flex-wrap items-center gap-2">
                <div className="inline-flex rounded-lg border border-surface-border bg-surface p-0.5">
                  {(["allow", "deny", "limit"] as const).map((act) => (
                    <button
                      key={act}
                      type="button"
                      onClick={() => setRuleAction(act)}
                      className={`px-2.5 py-1 rounded-md text-xs font-medium capitalize cursor-pointer ${
                        ruleAction === act
                          ? "bg-surface-hover text-text-primary"
                          : "text-text-muted hover:text-text-primary"
                      }`}
                    >
                      {act}
                    </button>
                  ))}
                </div>
                <Input
                  containerClassName="flex-1 min-w-[140px]"
                  placeholder="Port (e.g. 22 or 8000:8010)"
                  value={port}
                  onChange={(e) => setPort(e.target.value)}
                />
                <div className="inline-flex rounded-lg border border-surface-border bg-surface p-0.5">
                  {(["tcp", "udp", "any"] as const).map((p) => (
                    <button
                      key={p}
                      type="button"
                      onClick={() => setProto(p)}
                      className={`px-2.5 py-1 rounded-md text-xs font-mono cursor-pointer ${
                        proto === p
                          ? "bg-surface-hover text-text-primary"
                          : "text-text-muted hover:text-text-primary"
                      }`}
                    >
                      {p}
                    </button>
                  ))}
                </div>
                <Button
                  size="sm"
                  variant="primary"
                  leftIcon={<Plus size={13} />}
                  disabled={!validPort}
                  onClick={() => {
                    onClose();
                    review({
                      action: "ufw-add",
                      title: `Add UFW rule (${ruleAction} ${spec})?`,
                      package: { id: spec, scope: ruleAction },
                    });
                  }}
                >
                  Add
                </Button>
              </div>
            </div>
          </>
        ) : isFirewalld ? (
          <>
            <div className="flex flex-wrap gap-2">
              <Button
                size="sm"
                variant="secondary"
                disabled={!isActive}
                onClick={() => {
                  onClose();
                  review({
                    action: "firewalld-status",
                    title: "Read live firewalld status?",
                    warning: "Runs sudo firewall-cmd --list-all for the active default zone.",
                  });
                }}
              >
                Live status
              </Button>
              <Button
                size="sm"
                variant="secondary"
                disabled={!isActive}
                onClick={() => {
                  onClose();
                  review({
                    action: "firewalld-reload",
                    title: "Reload firewalld?",
                    warning: "Applies saved permanent rules via sudo firewall-cmd --reload.",
                  });
                }}
              >
                Reload
              </Button>
            </div>
            {details.data?.config_preview ? (
              <div className="rounded-xl border border-surface-border bg-background p-3.5">
                <pre className="max-h-56 overflow-auto whitespace-pre-wrap select-text font-mono text-xs leading-5 text-text-secondary">
                  {details.data.config_preview}
                </pre>
              </div>
            ) : (
              <EmptyState
                icon={<Shield size={20} />}
                title="Zone config unavailable"
                description="Use Live status to inspect active firewalld rules."
                className="py-5"
              />
            )}
            <div className="rounded-xl border border-surface-border bg-surface-subtle p-3.5 space-y-2.5">
              <p className="text-xs font-medium text-text-primary">
                Manage permanent port (default zone)
              </p>
              <div className="flex flex-wrap items-center gap-2">
                <Input
                  containerClassName="flex-1 min-w-[140px]"
                  placeholder="Port (e.g. 443 or 8000-8010)"
                  value={port}
                  onChange={(e) => setPort(e.target.value)}
                />
                <div className="inline-flex rounded-lg border border-surface-border bg-surface p-0.5">
                  {(["tcp", "udp"] as const).map((p) => (
                    <button
                      key={p}
                      type="button"
                      onClick={() => setProto(p)}
                      className={`px-2.5 py-1 rounded-md text-xs font-mono cursor-pointer ${
                        (proto === "any" ? "tcp" : proto) === p
                          ? "bg-surface-hover text-text-primary"
                          : "text-text-muted hover:text-text-primary"
                      }`}
                    >
                      {p}
                    </button>
                  ))}
                </div>
                <Button
                  size="sm"
                  variant="primary"
                  leftIcon={<Plus size={13} />}
                  disabled={!isActive || !validFwPort}
                  onClick={() => {
                    onClose();
                    review({
                      action: "firewalld-add-port",
                      title: `Allow firewalld port ${fwSpec}?`,
                      warning: "Adds the port permanently and reloads firewalld.",
                      package: { id: fwSpec },
                    });
                  }}
                >
                  Allow
                </Button>
                <Button
                  size="sm"
                  variant="danger"
                  leftIcon={<Trash2 size={13} />}
                  disabled={!isActive || !validFwPort}
                  onClick={() => {
                    onClose();
                    review({
                      action: "firewalld-remove-port",
                      title: `Remove firewalld port ${fwSpec}?`,
                      warning: "Removes the permanent port rule and reloads firewalld.",
                      package: { id: fwSpec },
                    });
                  }}
                >
                  Remove
                </Button>
              </div>
            </div>
          </>
        ) : details.data?.config_preview ? (
          <div className="rounded-xl border border-surface-border bg-background p-3.5">
            <pre className="max-h-72 overflow-auto whitespace-pre-wrap select-text font-mono text-xs leading-5 text-text-secondary">
              {details.data.config_preview}
            </pre>
          </div>
        ) : (
          <EmptyState
            icon={<Shield size={20} />}
            title="Configuration unavailable"
            description={`No readable configuration file found for ${fw.name}.`}
            className="py-6"
          />
        )}
      </div>
    </dialog>
  );
}
