import { useState } from "react";
import { FileDiff, Replace, Trash2 } from "lucide-react";
import { useConfigDiff } from "@/api";
import { Card } from "@/components/ui/Card";
import { Button } from "@/components/ui/Button";
import { Skeleton } from "@/components/ui/Skeleton";
import { Status } from "@/components/Status";
import type { Review } from "@/types";

export interface ConfigStatus {
  files: string[];
  skipped: number;
}

function DiffViewer({ raw }: { raw: string }) {
  return (
    <div className="max-h-72 overflow-auto rounded-xl border border-surface-border bg-background p-3 font-mono text-xs leading-5">
      {raw.split("\n").map((line, i) => {
        const isAdd = line.startsWith("+") && !line.startsWith("+++");
        const isDel = line.startsWith("-") && !line.startsWith("---");
        const isHunk = line.startsWith("@@");
        return (
          <div
            key={i}
            className={`px-2 py-0.5 whitespace-pre-wrap break-all select-text rounded ${
              isAdd
                ? "bg-success/10 text-success"
                : isDel
                  ? "bg-danger/10 text-danger"
                  : isHunk
                    ? "text-accent font-medium"
                    : "text-text-secondary"
            }`}
          >
            {line || " "}
          </div>
        );
      })}
    </div>
  );
}

export function ConfigRow({ file, review }: { file: string; review: Review }) {
  const [showDiff, setShowDiff] = useState(false);
  const diff = useConfigDiff(file, showDiff);

  const isPacnew = file.endsWith(".pacnew");

  return (
    <Card padding="none" className="overflow-hidden">
      <div className="flex flex-wrap items-center justify-between gap-3 px-4 py-3">
        <div className="flex items-center gap-2.5 min-w-0 flex-1">
          <span className="font-mono text-xs text-text-primary truncate select-text">{file}</span>
          <span
            className={`shrink-0 px-2 py-0.5 rounded-md text-[10px] font-medium border ${
              isPacnew
                ? "bg-warning/12 text-warning border-warning/25"
                : "bg-accent-soft text-accent border-accent/25"
            }`}
          >
            {isPacnew ? ".pacnew" : ".pacsave"}
          </span>
        </div>
        <div className="flex items-center gap-1.5 shrink-0">
          <Button
            size="sm"
            variant="secondary"
            leftIcon={<FileDiff size={13} />}
            onClick={() => setShowDiff(!showDiff)}
          >
            {showDiff ? "Hide diff" : "View diff"}
          </Button>
          <Button
            size="sm"
            variant="secondary"
            leftIcon={<Replace size={13} />}
            onClick={() =>
              review({
                action: "config-use-new",
                title: "Replace active configuration?",
                package: { id: file },
                warning: `Backs up the current file and replaces it with ${file}. Review the diff first to preserve your custom settings.`,
              })
            }
          >
            {isPacnew ? "Use new" : "Restore"}
          </Button>
          <Button
            size="sm"
            variant="danger"
            leftIcon={<Trash2 size={13} />}
            onClick={() =>
              review({
                action: "config-remove",
                title: "Delete pending file?",
                package: { id: file },
                warning: `Deletes ${file} and keeps your current active configuration.`,
              })
            }
          >
            Delete
          </Button>
        </div>
      </div>

      {showDiff && (
        <div className="border-t border-surface-border p-3 bg-surface-subtle">
          {diff.isLoading ? (
            <div className="space-y-2">
              {[0, 1, 2, 3].map((i) => (
                <Skeleton key={i} height={14} rounded="md" />
              ))}
            </div>
          ) : diff.error ? (
            <Status state={{ error: diff.error, isFetching: false }} />
          ) : (
            <DiffViewer raw={diff.data ?? ""} />
          )}
        </div>
      )}
    </Card>
  );
}
