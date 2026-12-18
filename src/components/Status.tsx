import { AlertTriangle } from "lucide-react";
import { Skeleton } from "@/components/ui/Skeleton";

export function Status({
  state,
}: {
  state: { error: unknown; isFetching: boolean };
}) {
  if (state.isFetching) return <Skeleton height={38} rounded="lg" />;
  if (state.error)
    return (
      <div
        role="alert"
        className="flex items-start gap-2 rounded-lg bg-danger/10 px-4 py-3 text-xs text-danger break-all"
      >
        <AlertTriangle size={15} className="shrink-0" />
        {String(state.error)}
      </div>
    );
  return null;
}
