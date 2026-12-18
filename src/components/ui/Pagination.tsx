import { ChevronLeft, ChevronRight } from "lucide-react";
import { Button } from "@/components/ui/Button";

export interface PaginationProps {
  current: number;
  total: number;
  onChange: (page: number) => void;
  className?: string;
}

export function Pagination({
  current,
  total,
  onChange,
  className = "",
}: PaginationProps) {
  if (total <= 1) return null;

  const pages: (number | "...")[] = [];
  for (let i = 1; i <= total; i++) {
    if (i === 1 || i === total || (i >= current - 1 && i <= current + 1)) {
      pages.push(i);
    } else if (pages[pages.length - 1] !== "...") {
      pages.push("...");
    }
  }

  return (
    <div
      className={`flex items-center justify-between gap-3 pt-2 ${className}`}
    >
      <Button
        size="sm"
        variant="secondary"
        leftIcon={<ChevronLeft size={14} />}
        disabled={current <= 1}
        onClick={() => onChange(current - 1)}
      >
        Previous
      </Button>
      <div className="flex items-center gap-1">
        {pages.map((p, idx) =>
          p === "..." ? (
            <span key={`ellipsis-${idx}`} className="px-2 text-text-muted">
              …
            </span>
          ) : (
            <button
              key={p}
              type="button"
              onClick={() => onChange(p)}
              className={`min-w-8 h-8 px-2 rounded-lg text-xs font-medium border transition-colors cursor-pointer ${
                p === current
                  ? "bg-accent-soft text-accent border-accent/30"
                  : "text-text-secondary border-transparent hover:bg-surface-hover hover:text-text-primary"
              }`}
            >
              {p}
            </button>
          ),
        )}
      </div>
      <Button
        size="sm"
        variant="secondary"
        rightIcon={<ChevronRight size={14} />}
        disabled={current >= total}
        onClick={() => onChange(current + 1)}
      >
        Next
      </Button>
    </div>
  );
}
