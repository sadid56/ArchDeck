import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import { CheckCircle2, FileCog, RefreshCw } from "lucide-react";
import { Card } from "@/components/ui/Card";
import { Button } from "@/components/ui/Button";
import { EmptyState } from "@/components/ui/EmptyState";
import { Skeleton } from "@/components/ui/Skeleton";
import { Status } from "@/components/Status";
import {
  ConfigRow,
  type ConfigStatus,
} from "@/features/configuration/ConfigRow";
import type { Review } from "@/types";

export function Configuration({ review }: { review: Review }) {
  const state = useQuery({
    queryKey: ["configs"],
    queryFn: () => invoke<ConfigStatus>("configs"),
  });

  const files = state.data?.files ?? [];
  const skipped = state.data?.skipped ?? 0;

  return (
    <>
      <Card className="flex items-center justify-between gap-4" padding="sm">
        <div className="flex items-center gap-3">
          <span className="rounded-lg p-2.5 bg-surface-subtle text-text-muted border border-surface-border">
            <FileCog size={18} />
          </span>
          <div>
            <p className="font-semibold text-sm">
              Pending .pacnew &amp; .pacsave files
            </p>
            <p className="text-text-muted mt-0.5">
              {state.data
                ? files.length
                  ? `${files.length} pending ${files.length === 1 ? "file" : "files"} found in /etc`
                  : "No pending merges in readable /etc paths"
                : "Scanning /etc…"}
              {skipped > 0 ? ` · ${skipped} paths skipped` : ""}
            </p>
          </div>
        </div>
        <Button
          size="sm"
          variant="secondary"
          className="h-8 rounded-lg"
          leftIcon={
            <RefreshCw
              size={14}
              className={state.isFetching ? "animate-spin" : ""}
            />
          }
          disabled={state.isFetching}
          onClick={() => state.refetch()}
        >
          Refresh
        </Button>
      </Card>

      {state.isLoading || (state.isFetching && !state.data) ? (
        <Card className="space-y-3">
          {[0, 1, 2, 3].map((i) => (
            <Skeleton key={i} height={16} rounded="md" />
          ))}
        </Card>
      ) : state.error ? (
        <Status state={{ error: state.error, isFetching: false }} />
      ) : null}

      {state.data &&
        (files.length ? (
          <div className="space-y-2">
            {files.map((file) => (
              <ConfigRow key={file} file={file} review={review} />
            ))}
          </div>
        ) : (
          <EmptyState
            icon={<CheckCircle2 size={22} className="text-success" />}
            title="No pending configuration merges"
            description="All readable configuration files in /etc are up to date."
          />
        ))}
    </>
  );
}
