import { useDependencies, type DependencyStatus } from "@/api";
import { Status } from "@/components/Status";
import { Button } from "@/components/ui/Button";
import { Card } from "@/components/ui/Card";
import type { Review } from "@/types";

function hasInstalledAlternative(deps: DependencyStatus[], dep: DependencyStatus): boolean {
  if (!dep.alternativeOf) {
    return false;
  }

  return deps.some(
    (other) => other.id !== dep.id && other.alternativeOf === dep.alternativeOf && other.installed,
  );
}

export function DependenciesCard({
  review,
  showWhenReady = false,
}: {
  review: Review;
  showWhenReady?: boolean;
}) {
  const dependencies = useDependencies();
  const list = dependencies.data ?? [];
  const coreTotal = list.filter((d) => d.required).length;
  const coreInstalled = list.filter((d) => d.required && d.installed).length;
  const optionalInstalled = list.filter((d) => !d.required && d.installed).length;
  const optionalTotal = list.filter((d) => !d.required).length;
  const missing = list.filter((d) => !d.installed && !hasInstalledAlternative(list, d));

  // Hide the card completely when every required and optional dependency is satisfied.
  if (!showWhenReady && dependencies.data && !dependencies.error && missing.length === 0) {
    return null;
  }

  return (
    <Card className="space-y-4">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h2 className="font-semibold text-sm text-text-primary">System dependencies</h2>
          <p className="text-text-muted text-xs mt-1">
            {dependencies.data
              ? `${coreInstalled}/${coreTotal} core ready · ${optionalInstalled}/${optionalTotal} optional installed`
              : "Checks core and optional CLI tools used by ArchDeck."}
          </p>
        </div>
        <Button
          variant="secondary"
          disabled={dependencies.isFetching}
          onClick={() => dependencies.refetch()}
        >
          Recheck
        </Button>
      </div>

      <Status state={dependencies} />

      {showWhenReady && dependencies.data && !dependencies.error && missing.length === 0 && (
        <p className="text-sm text-success">
          All required and optional system dependencies are installed.
        </p>
      )}

      {missing.length > 0 && (
        <div className="divide-y divide-surface-border rounded-lg border border-surface-border overflow-hidden">
          {missing.map((dep) => {
            const canInstall = dep.source === "Native";
            const badgeClass = dep.required ? "text-danger" : "text-warning";
            const badgeLabel = dep.required
              ? "Required missing"
              : dep.source === "AUR"
                ? "Optional (AUR)"
                : "Optional";

            return (
              <div
                key={dep.id}
                className="flex items-center justify-between gap-3 px-3.5 py-2.5 bg-surface-subtle"
              >
                <div className="min-w-0">
                  <div className="flex items-center gap-2 flex-wrap">
                    <span className="font-medium text-sm text-text-primary">{dep.package}</span>
                    <span className={`text-xs font-medium ${badgeClass}`}>{badgeLabel}</span>
                  </div>
                  <p className="text-xs text-text-muted truncate">{dep.feature}</p>
                </div>

                {canInstall && (
                  <Button
                    variant="secondary"
                    onClick={() =>
                      review({
                        action: "install",
                        title: `Install ${dep.package}?`,
                        package: {
                          id: dep.package,
                          name: dep.package,
                          source: dep.source,
                          repo: "",
                          scope: "",
                          version: "",
                          description: dep.feature,
                          installed: false,
                        },
                      })
                    }
                  >
                    Install
                  </Button>
                )}
              </div>
            );
          })}
        </div>
      )}
    </Card>
  );
}
