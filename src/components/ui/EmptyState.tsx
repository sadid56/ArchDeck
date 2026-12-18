import React from "react";
import { Inbox } from "lucide-react";
import { Card } from "@/components/ui/Card";

export interface EmptyStateProps {
  icon?: React.ReactNode;
  title: string;
  description?: string;
  action?: React.ReactNode;
  className?: string;
}

export const EmptyState: React.FC<EmptyStateProps> = ({
  icon,
  title,
  description,
  action,
  className = "",
}) => {
  return (
    <Card
      className={`flex flex-col items-center justify-center text-center py-12 px-6 gap-3 ${className}`}
    >
      <span className="w-12 h-12 rounded-2xl bg-surface-subtle border border-surface-border flex items-center justify-center text-text-muted">
        {icon ?? <Inbox size={22} />}
      </span>
      <div className="space-y-1 max-w-sm">
        <p className="font-semibold text-sm text-text-primary">{title}</p>
        {description && (
          <p className="text-xs text-text-muted leading-relaxed">
            {description}
          </p>
        )}
      </div>
      {action && <div className="pt-1">{action}</div>}
    </Card>
  );
};
