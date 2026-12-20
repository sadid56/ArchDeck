import { useState } from "react";
import { Input } from "@/components/ui/Input";
import { Status } from "@/components/Status";
import { AlertModal } from "@/components/ui/AlertModal";
import { useDetails } from "@/api";
import type { Job } from "@/types";

interface RiskGuidance {
  level: "danger" | "warning";
  heading: string;
  checks: string[];
}

const RISK_GUIDANCE: Record<string, RiskGuidance> = {
  "config-use-new": {
    level: "danger",
    heading: "System configuration overwrite",
    checks: [
      "Compare the diff before replacing /etc files (especially fstab, pacman.conf, mkinitcpio.conf, sudoers, or passwd).",
      "Blindly replacing auth or boot configs can lock you out or prevent booting.",
    ],
  },
  "config-remove": {
    level: "warning",
    heading: "Remove pending config file",
    checks: ["Make sure you already merged any needed changes from this .pacnew / .pacsave file."],
  },
  "chaotic-enable": {
    level: "danger",
    heading: "Modifies pacman.conf & runs full upgrade",
    checks: [
      "Adds [chaotic-aur] and immediately runs pacman -Syu.",
      "Review every package replacement in the terminal prompt before confirming.",
    ],
  },
  "chaotic-disable": {
    level: "danger",
    heading: "Modifies pacman.conf & runs full upgrade",
    checks: [
      "Removes [chaotic-aur] and immediately runs pacman -Syu.",
      "Check which installed packages came from Chaotic-AUR before proceeding.",
    ],
  },
  firmware: {
    level: "danger",
    heading: "Do not interrupt firmware flashing",
    checks: [
      "Keep your laptop connected to AC power until the update completes.",
      "Power loss during flashing can damage or brick hardware.",
    ],
  },
  "ufw-enable": {
    level: "warning",
    heading: "Verify remote access first",
    checks: [
      "If you use SSH or remote desktop, confirm those ports are allowed before enabling the firewall.",
    ],
  },
  "ufw-disable": {
    level: "warning",
    heading: "Firewall protection will be turned off",
    checks: ["Your system will stop filtering incoming connections while UFW is disabled."],
  },
  "ufw-delete": {
    level: "warning",
    heading: "Double-check rule number",
    checks: ["Confirm the selected rule number matches the exact entry you want to delete."],
  },
  "firewalld-remove-port": {
    level: "warning",
    heading: "Removes permanent firewall rule",
    checks: [
      "Verify removing this port will not disconnect SSH or a service you actively rely on.",
    ],
  },
  "service-stop": {
    level: "warning",
    heading: "Check active session impact",
    checks: [
      "Stopping NetworkManager, display-manager, dbus, or sshd can drop connectivity or close your session.",
    ],
  },
  "service-disable": {
    level: "warning",
    heading: "Disables service on next boot",
    checks: [
      "Make sure this unit is not required for networking, login, audio, or display startup.",
    ],
  },
  orphans: {
    level: "warning",
    heading: "Inspect the removal list",
    checks: [
      "Optional dependencies or build tools you still use can appear as orphans.",
      "Review every package listed by pacman in the terminal before typing Y.",
    ],
  },
};

export function ReviewModal({
  job,
  terminalReady,
  cancel,
  confirm,
}: {
  job: Job;
  terminalReady: boolean;
  cancel: () => void;
  confirm: () => void;
}) {
  const unlock = job.action === "db-unlock";
  const [phrase, setPhrase] = useState("");
  const removal = job.action === "remove";
  const guidance = RISK_GUIDANCE[job.action];
  const isDanger = removal || unlock || guidance?.level === "danger";
  const pkg = job.package;
  const check =
    removal && (pkg?.source === "Pacman" || pkg?.source === "AUR" || pkg?.source === "Chaotic-AUR");
  const info = useDetails(check ? { ...pkg, source: "Pacman" } : undefined);
  const dependents = info.data?.match(/^Required By\s*:\s*(.+)$/m)?.[1];

  return (
    <AlertModal
      isOpen
      title={job.title}
      variant={isDanger ? "danger" : "warning"}
      onCancel={cancel}
      onConfirm={confirm}
      confirmDisabled={
        !terminalReady ||
        (unlock && (phrase !== "UNLOCK" || !job.query)) ||
        (check && (!dependents || info.isFetching || !!info.error))
      }
      confirmLabel={
        unlock
          ? "Recheck and remove lock"
          : removal
            ? "Remove"
            : job.action === "switch"
              ? "Switch source"
              : "Continue"
      }
    >
      <div className="space-y-3 break-words text-xs text-text-secondary">
        {guidance && (
          <div
            className={`rounded-lg border px-3 py-2.5 space-y-1.5 ${
              guidance.level === "danger"
                ? "bg-danger/10 border-danger/30 text-danger"
                : "bg-warning/10 border-warning/30 text-warning"
            }`}
          >
            <p className="font-semibold">{guidance.heading}</p>
            <ul className="list-disc pl-4 space-y-1 text-text-secondary">
              {guidance.checks.map((item) => (
                <li key={item}>{item}</li>
              ))}
            </ul>
          </div>
        )}
        {!unlock && job.query && <pre className="max-h-48 overflow-auto">{job.query}</pre>}
        {pkg?.id && (
          <div className="font-mono break-all">
            {[pkg.source, pkg.scope, pkg.repo, pkg.id].filter(Boolean).join(" · ")}
          </div>
        )}
        {check && (
          <>
            <Status state={info} />
            {!dependents && !info.isFetching && !info.error && (
              <p className="text-danger">
                Could not verify reverse dependencies. Refresh the package list and try again.
              </p>
            )}
            {dependents && (
              <p className={dependents === "None" ? "" : "text-warning"}>
                Required by {dependents}
              </p>
            )}
          </>
        )}
        <p>{job.warning || "Review the details and respond to any prompts in the next dialog."}</p>
        {unlock && (
          <Input
            label="Type UNLOCK to confirm"
            autoComplete="off"
            spellCheck={false}
            value={phrase}
            onChange={(e) => setPhrase(e.target.value)}
          />
        )}
      </div>
    </AlertModal>
  );
}
