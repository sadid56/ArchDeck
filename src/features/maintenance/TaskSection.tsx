import { Button } from "@/components/ui/Button";
import { Card } from "@/components/ui/Card";
import type { Review } from "@/types";
import type { TaskItem } from "@/features/maintenance/types";

export function TaskSection({
  title,
  items,
  review,
}: {
  title: string;
  items: TaskItem[];
  review: Review;
}) {
  return (
    <Card className="h-full flex flex-col">
      <h2 className="font-semibold text-xs text-text-secondary pb-3">
        {title}
      </h2>
      <div className="divide-y divide-surface-border/70 flex-1">
        {items.map((task) => {
          const Icon = task.icon;
          return (
            <div
              key={task.action}
              className="py-3 first:pt-0 last:pb-0 flex items-center justify-between gap-3"
            >
              <div className="flex items-center gap-3 min-w-0">
                <span className="p-2 rounded-lg bg-surface-subtle border border-surface-border text-text-muted shrink-0">
                  <Icon size={14} />
                </span>
                <div className="min-w-0">
                  <div className="font-medium text-xs text-text-primary truncate">
                    {task.title}
                  </div>
                  <p className="text-[11px] text-text-muted truncate mt-0.5">
                    {task.description}
                  </p>
                </div>
              </div>
              <Button
                size="sm"
                variant="secondary"
                disabled={task.disabled}
                onClick={() =>
                  review({
                    action: task.action,
                    title: task.title + "?",
                    warning: task.description,
                  })
                }
              >
                {task.buttonLabel}
              </Button>
            </div>
          );
        })}
      </div>
    </Card>
  );
}
