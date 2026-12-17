import { AlertModal } from "../components/ui/AlertModal";
import { Status } from "../components/Status";
import { useDetails } from "../hooks/usePackages";
import type { Job } from "../types";
export function ReviewModal({
  job,
  cancel,
  confirm,
}: {
  job: Job;
  cancel: () => void;
  confirm: () => void;
}) {
  const removal = job.action === "remove";
  const pkg = job.package;
  const check = removal && (pkg?.source === "Pacman" || pkg?.source === "AUR");
  const info = useDetails(check ? { ...pkg, source: "Pacman" } : undefined);
  const dependents = info.data?.match(/^Required By\s*:\s*(.+)$/m)?.[1];
  return (
    <AlertModal
      isOpen
      title={job.title}
      variant={removal ? "danger" : "warning"}
      onCancel={cancel}
      onConfirm={confirm}
      confirmDisabled={
        check && (!dependents || info.isFetching || !!info.error)
      }
      confirmLabel={removal ? "Remove" : "Continue"}
    >
      <div className="space-y-3 break-words text-xs text-text-secondary">
        {job.query && <pre className="max-h-48 overflow-auto">{job.query}</pre>}
        {pkg?.id && (
          <div className="font-mono break-all">
            {[pkg.scope, pkg.repo, pkg.id].filter(Boolean).join(" · ")}
          </div>
        )}
        {check && (
          <>
            <Status state={info} />
            {!dependents && !info.isFetching && !info.error && (
              <p className="text-danger">
                Could not verify reverse dependencies. Refresh the package list
                and try again.
              </p>
            )}
            {dependents && (
              <p className={dependents === "None" ? "" : "text-warning"}>
                Required by {dependents}
              </p>
            )}
          </>
        )}
        <p>
          {job.warning ||
            "Review the details and respond to any prompts in the next dialog."}
        </p>
      </div>
    </AlertModal>
  );
}
