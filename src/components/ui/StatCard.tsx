import React from "react";
import type { LucideIcon } from "lucide-react";
import { Card } from "@/components/ui/Card";

export interface StatCardProps {
  label: string;
  value: React.ReactNode;
  icon: LucideIcon;
  color?: string;
  active?: boolean;
  onClick?: () => void;
  className?: string;
}

export const StatCard: React.FC<StatCardProps> = ({
  label,
  value,
  icon: Icon,
  active = false,
  onClick,
  className = "",
}) => {
  return (
    <Card
      variant={onClick ? "interactive" : "default"}
      as={onClick ? "button" : "div"}
      padding="sm"
      onClick={onClick}
      className={`${
        active ? "border-accent/50 bg-accent-soft/30" : ""
      } ${className}`}
    >
      <div className="flex justify-between items-center text-text-secondary gap-1">
        <span className="truncate">{label}</span>
        <Icon size={16} className="shrink-0 text-text-muted" />
      </div>
      <div className="mt-4 font-semibold text-2xl tabular-nums truncate text-left">
        {value ?? "—"}
      </div>
    </Card>
  );
};
