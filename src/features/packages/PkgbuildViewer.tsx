import {
  AlertTriangle,
  Check,
  ChevronLeft,
  ChevronRight,
  Copy,
  FileCode2,
  Fingerprint,
  Globe,
  Layers,
} from "lucide-react";
import { useEffect, useMemo, useRef, useState } from "react";
import { reviewPkgbuild, type Section } from "./pkgbuildReview";

const sections = {
  attention: { title: "Review first", icon: AlertTriangle, color: "text-warning" },
  sources: { title: "Sources", icon: Globe, color: "text-accent" },
  checks: { title: "Verification", icon: Fingerprint, color: "text-accent-teal" },
  scripts: { title: "Scripts", icon: FileCode2, color: "text-accent-purple" },
  dependencies: { title: "Dependencies", icon: Layers, color: "text-accent-blue" },
};
type Topic = keyof typeof sections;
const topics = Object.keys(sections) as Topic[];

const tones: Record<Section, string> = {
  sources: "border-accent/60 bg-accent/[.045]",
  checks: "border-accent-teal/55 bg-accent-teal/[.04]",
  scripts: "border-accent-purple/60 bg-accent-purple/[.05]",
  dependencies: "border-accent-blue/55 bg-accent-blue/[.04]",
};

function highlightHosts(value: string) {
  return value.split(/(https?:\/\/[^\s'"/?#)]+)/gi).map((part, i) =>
    i % 2 ? (
      <strong key={i} className="text-accent underline decoration-accent/50 underline-offset-2">
        {part}
      </strong>
    ) : (
      part
    ),
  );
}

function CodeLine({ row }: { row: ReturnType<typeof reviewPkgbuild>["lines"][number] }) {
  const { code, text, key, func, flag, group } = row;
  const token = flag?.token || func || key;
  const start = token ? code.indexOf(token) : -1;
  const color = group ? sections[group].color : "text-text-secondary";
  return (
    <span className="min-w-0 whitespace-pre select-text">
      {start >= 0 && token ? (
        <>
          {highlightHosts(code.slice(0, start))}
          <strong
            className={
              flag
                ? flag.urgent
                  ? "text-danger bg-danger/20"
                  : "text-warning bg-warning/20"
                : color
            }
          >
            {token}
          </strong>
          {highlightHosts(code.slice(start + token.length))}
        </>
      ) : (
        highlightHosts(code)
      )}
      <span className="text-text-muted italic">{text.slice(code.length)}</span>
    </span>
  );
}

export function PkgbuildViewer({ raw, updating }: { raw: string; updating: boolean }) {
  const { lines, targets } = useMemo(() => reviewPkgbuild(raw), [raw]);
  const initial = topics.find((t) => targets[t].length);
  const [selection, select] = useState<{ topic: Topic; position: number }>({
    topic: initial ?? "sources",
    position: 0,
  });
  const [copied, setCopied] = useState(false);
  const { topic, position } = selection;

  function copyRaw() {
    void navigator.clipboard.writeText(raw).then(() => {
      setCopied(true);
      setTimeout(() => setCopied(false), 1800);
    });
  }
  const positions = useMemo(
    () => new Map(targets.attention.map((line, i) => [line, i])),
    [targets],
  );
  const list = targets[topic];
  const active = list[position];
  const current = lines[active]?.flag;
  const panel = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const viewport = panel.current;
    if (!viewport) return;
    const line = viewport.children[active] as HTMLElement | undefined;
    viewport.scrollTop = line
      ? Math.max(0, line.offsetTop - Math.floor(viewport.clientHeight / 72) * 24 - 8)
      : 0;
  }, [selection, active]);
  const step = (delta: number) =>
    select({ topic, position: (position + delta + list.length) % list.length });
  const emphasis = topic === "attention" && current?.urgent ? "text-danger" : sections[topic].color;
  return (
    <section aria-label="PKGBUILD review" className="space-y-2">
      <div className="flex items-center justify-between gap-2">
        <h3 className="font-semibold text-sm">
          {updating ? "Review before updating" : "Review before installing"}
        </h3>
        <div className="flex items-center gap-3">
          <span className="text-[11px] text-text-muted tabular-nums">
            Latest PKGBUILD · {lines.length} lines
          </span>
          <button
            type="button"
            onClick={copyRaw}
            className="inline-flex items-center gap-1 px-2 py-1 rounded-md text-[11px] text-text-secondary border border-surface-border hover:text-text-primary hover:border-accent/40 hover:bg-accent-soft/20 cursor-pointer transition-colors"
          >
            {copied ? (
              <>
                <Check size={12} className="text-accent" />
                Copied
              </>
            ) : (
              <>
                <Copy size={12} />
                Copy
              </>
            )}
          </button>
        </div>
      </div>
      <div className="flex flex-wrap gap-1.5" role="group" aria-label="Jump to section">
        {topics.map((t) => {
          const { icon: Icon, title, color } = sections[t];
          const count = targets[t].length;
          if (t === "attention" && !count) return null;
          return (
            <button
              key={t}
              type="button"
              disabled={!count}
              aria-pressed={topic === t && !!count}
              onClick={() => select({ topic: t, position: 0 })}
              className={`inline-flex items-center gap-1.5 px-2.5 py-1.5 text-xs rounded-lg border cursor-pointer disabled:cursor-default disabled:opacity-55 ${color} ${topic === t && count ? "border-current bg-current/10" : "border-surface-border hover:bg-surface-hover"}`}
            >
              <Icon size={14} />
              {title}
              <span className="text-[11px] tabular-nums">{count || "—"}</span>
            </button>
          );
        })}
      </div>
      <div className="overflow-hidden rounded-xl border border-surface-border">
        <div className="flex items-center justify-between gap-3 px-3 py-2.5 bg-surface-subtle border-b border-surface-border">
          <div aria-live="polite" className="text-xs flex items-center gap-2">
            <strong className={emphasis}>
              {topic === "attention"
                ? current?.label
                : (lines[active]?.key ?? lines[active]?.func ?? "Manual review")}
            </strong>
            {active !== undefined && (
              <span className="text-text-muted tabular-nums">Line {active + 1}</span>
            )}
          </div>
          {list.length > 1 && (
            <div className="flex items-center shrink-0 gap-1.5 tabular-nums">
              <button
                type="button"
                aria-label="Previous highlight"
                onClick={() => step(-1)}
                className="p-1 rounded-md hover:bg-surface-hover border border-surface-border cursor-pointer"
              >
                <ChevronLeft size={15} />
              </button>
              {position + 1} / {list.length}
              <button
                type="button"
                aria-label="Next highlight"
                onClick={() => step(1)}
                className="p-1 rounded-md hover:bg-surface-hover border border-surface-border cursor-pointer"
              >
                <ChevronRight size={15} />
              </button>
            </div>
          )}
        </div>
        <div
          ref={panel}
          role="region"
          aria-label="PKGBUILD source"
          tabIndex={0}
          className="relative h-[clamp(168px,37vh,500px)] overflow-auto bg-background py-2 font-mono text-xs leading-5 text-text-primary"
        >
          {lines.map((row, i) => {
            const selected = i === active;
            const flag = row.flag;
            const tone = flag
              ? flag.urgent
                ? "border-danger bg-danger/10"
                : "border-warning bg-warning/10"
              : row.group && row.code.trim()
                ? tones[row.group]
                : "border-transparent";
            return (
              <div
                key={i}
                aria-current={selected ? "true" : undefined}
                className={`flex min-w-full w-max gap-3 px-3 py-0.5 ${
                  selected
                    ? "border-l-[3px] border-accent bg-accent/15 ring-1 ring-inset ring-accent/60"
                    : `border-l-2 ${tone}`
                }`}
              >
                <span
                  className={`w-8 shrink-0 text-right select-none tabular-nums ${selected ? "text-accent font-bold" : "text-text-muted"}`}
                >
                  {i + 1}
                </span>
                <CodeLine row={row} />
                {flag && (
                  <button
                    type="button"
                    onClick={() => select({ topic: "attention", position: positions.get(i) ?? 0 })}
                    className={`ml-auto self-start shrink-0 text-[10px] font-semibold cursor-pointer hover:underline ${flag.urgent ? "text-danger" : "text-warning"}`}
                  >
                    {flag.label}
                  </button>
                )}
              </div>
            );
          })}
        </div>
      </div>
    </section>
  );
}
