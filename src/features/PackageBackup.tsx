import { invoke } from "@tauri-apps/api/core";
import { useQuery } from "@tanstack/react-query";
import { Status } from "../components/Status";
import { Button } from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import type { Review } from "../types";
interface Inventory {
  path: string;
  created: number;
  packages: number;
  missing: string[];
}
export function PackageBackup({ review }: { review: Review }) {
  const state = useQuery({
    queryKey: ["backup"],
    queryFn: () => invoke<Inventory | null>("backup"),
  });
  const saved = state.data;
  return (
    <Card className="space-y-3">
      <h2 className="text-sm font-semibold">Repository package inventory</h2>
      <p className="text-text-secondary">
        Save the names of explicitly installed repository packages. This
        excludes foreign packages, personal files, settings and package
        versions.
      </p>
      <Status state={state} />
      {saved && (
        <>
          <p>
            {saved.packages} packages ·{" "}
            {new Date(saved.created * 1000).toLocaleString()}
          </p>
          <p className="select-text text-text-muted break-all">{saved.path}</p>
          {saved.missing.length ? (
            <details open>
              <summary>Missing packages · {saved.missing.length}</summary>
              <p className="mt-2 max-h-40 overflow-auto select-text">
                {saved.missing.join(", ")}
              </p>
            </details>
          ) : (
            <p>All saved packages are installed.</p>
          )}
        </>
      )}
      <div className="flex gap-2">
        <Button
          disabled={state.isFetching}
          onClick={() =>
            review({
              action: "save-list",
              title: "Save package inventory?",
              warning: "This replaces the previous local inventory.",
            })
          }
        >
          Save inventory
        </Button>
        <Button variant="secondary" onClick={() => state.refetch()}>
          Compare again
        </Button>
        {!!saved?.missing.length && (
          <Button
            disabled={state.isFetching || !!state.error}
            onClick={() =>
              review({
                action: "restore-list",
                title: "Install missing packages?",
                query: saved.missing.join("\n"),
                warning:
                  "Pacman will review the current repository versions and required dependencies.",
              })
            }
          >
            Review restore
          </Button>
        )}
      </div>
    </Card>
  );
}
