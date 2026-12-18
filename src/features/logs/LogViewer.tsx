import { Check, Copy } from "lucide-react";
import { Card } from "@/components/ui/Card";
import { Button } from "@/components/ui/Button";

function lineTone(line: string): string {
  const lower = line.toLowerCase();
  if (
    lower.includes("error") ||
    lower.includes("failed") ||
    lower.includes("crit") ||
    lower.includes("fatal")
  ) {
    return "text-danger";
  }
  if (lower.includes("warn")) {
    return "text-warning";
  }
  return "text-text-secondary";
}

export function LogViewer({
  label,
  lines,
  copied,
  onCopy,
}: {
  label: string;
  lines: string[];
  copied: boolean;
  onCopy: () => void;
}) {
  return (
    <Card padding="none" className="overflow-hidden">
      <div className="flex items-center justify-between px-4 py-2 border-b border-surface-border bg-surface-subtle text-[11px] text-text-muted">
        <span>{label}</span>
        <div className="flex items-center gap-3">
          <span className="tabular-nums">
            {lines.length.toLocaleString()}{" "}
            {lines.length === 1 ? "line" : "lines"}
          </span>
          <Button
            size="xs"
            variant="ghost"
            leftIcon={copied ? <Check size={12} /> : <Copy size={12} />}
            onClick={onCopy}
          >
            {copied ? "Copied" : "Copy"}
          </Button>
        </div>
      </div>
      <div className="max-h-[65vh] overflow-auto bg-[#0c0e14] p-3 font-mono text-xs leading-5">
        {lines.map((line, i) => (
          <div
            key={i}
            className="flex gap-3 px-2 py-0.5 rounded hover:bg-white/5"
          >
            <span className="w-8 shrink-0 text-right text-text-muted/50 select-none tabular-nums">
              {i + 1}
            </span>
            <span
              className={`whitespace-pre-wrap break-all select-text ${lineTone(line)}`}
            >
              {line}
            </span>
          </div>
        ))}
      </div>
    </Card>
  );
}
