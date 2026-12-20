import { useEffect, useMemo, useRef, useState } from "react";
import {
  AlertTriangle,
  ChevronLeft,
  ChevronRight,
  FileCode2,
  Fingerprint,
  Globe,
  Layers,
} from "lucide-react";
import { reviewPkgbuild, type Section } from "./pkgbuildReview";

const sections = {
  attention: { title: "Review first", icon: AlertTriangle, color: "text-amber-300", hint: "" },
  sources: {
    title: "Sources",
    icon: Globe,
    color: "text-sky-300",
    hint: "Check the download domain, version and patches against the upstream project.",
  },
  checks: {
    title: "Verification",
    icon: Fingerprint,
    color: "text-teal-300",
    hint: "Match hashes to source files in order. Compare signing keys with the publisher’s keys.",
  },
  scripts: {
    title: "Scripts",
    icon: FileCode2,
    color: "text-violet-300",
    hint: "Read the commands in each function. Look for extra downloads and writes outside the build directory.",
  },
  dependencies: {
    title: "Dependencies",
    icon: Layers,
    color: "text-blue-300",
    hint: "Check what gets installed, replaced or marked as conflicting.",
  },
};
type Topic = keyof typeof sections;
const topics = Object.keys(sections) as Topic[];
const tones: Record<Section, string> = {
  sources: "border-sky-400/70 bg-sky-400/[.07]",
  checks: "border-teal-400/60 bg-teal-400/[.06]",
  scripts: "border-violet-400/70 bg-violet-400/[.08]",
  dependencies: "border-blue-400/60 bg-blue-400/[.06]",
};

function highlightHosts(value: string) {
  return value.split(/(https?:\/\/[^\s'"/?#)]+)/gi).map((part, i) =>
    i % 2 ? (
      <strong key={i} className="text-sky-200 underline decoration-sky-400/50 underline-offset-2">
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
  const color = group ? sections[group].color : "text-slate-300";
  return (
    <span className="min-w-0 whitespace-pre-wrap break-all select-text">
      {start >= 0 && token ? (
        <>
          {highlightHosts(code.slice(0, start))}
          <strong
            className={
              flag
                ? flag.urgent
                  ? "text-rose-200 bg-rose-400/25"
                  : "text-amber-200 bg-amber-400/20"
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
      <span className="text-slate-400 italic">{text.slice(code.length)}</span>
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
  const { topic, position } = selection;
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
  const emphasis =
    topic === "attention" && current?.urgent ? "text-rose-300" : sections[topic].color;
  return (
    <section aria-label="PKGBUILD review" className="space-y-2">
      <div className="flex items-baseline justify-between gap-2">
        <h3 className="font-semibold text-sm">
          {updating ? "Review before updating" : "Review before installing"}
        </h3>
        <span className="text-[11px] text-text-secondary">
          Latest PKGBUILD · {lines.length} lines
        </span>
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
      <div className="overflow-hidden rounded-xl border border-border-strong">
        <div className="flex items-center justify-between gap-3 px-3 py-2.5 bg-surface-subtle border-b border-surface-border">
          <div aria-live="polite" className="space-y-0.5 text-xs">
            <div className="flex items-center gap-2">
              <strong className={emphasis}>
                {topic === "attention"
                  ? current?.label
                  : (lines[active]?.key ?? lines[active]?.func ?? "Manual review")}
              </strong>
              {active !== undefined && (
                <span className="text-text-muted tabular-nums">Line {active + 1}</span>
              )}
            </div>
            <p className="text-text-secondary leading-4">
              {!initial
                ? "No familiar sections detected. Read the complete file."
                : topic === "attention"
                  ? current?.hint
                  : sections[topic].hint}
            </p>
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
          className="relative h-[clamp(168px,37vh,500px)] overflow-auto bg-background py-2 font-mono text-xs leading-5 text-slate-200"
        >
          {lines.map((row, i) => {
            const selected = i === active;
            const flag = row.flag;
            const tone = flag
              ? flag.urgent
                ? "border-rose-400 bg-rose-400/10"
                : "border-amber-400 bg-amber-400/10"
              : row.group && row.code.trim()
                ? tones[row.group]
                : "border-transparent";
            return (
              <div
                key={i}
                aria-current={selected ? "true" : undefined}
                className={`flex gap-3 border-l-[3px] px-2.5 py-0.5 ${tone} ${selected ? "ring-1 ring-inset ring-white/40" : ""}`}
              >
                <span
                  className={`w-8 shrink-0 text-right select-none tabular-nums ${selected ? "text-white font-bold" : "text-slate-500"}`}
                >
                  {i + 1}
                </span>
                <CodeLine row={row} />
                {flag && (
                  <button
                    type="button"
                    onClick={() => select({ topic: "attention", position: positions.get(i) ?? 0 })}
                    className={`ml-auto self-start shrink-0 text-[10px] font-semibold cursor-pointer hover:underline ${flag.urgent ? "text-rose-300" : "text-amber-300"}`}
                  >
                    {flag.label}
                  </button>
                )}
              </div>
            );
          })}
        </div>
      </div>
      <p className="text-[11px] text-text-secondary">
        Highlights are hints only.{" "}
        {updating
          ? "Compare the changes in your AUR helper before accepting the update."
          : "Read the whole file and any linked scripts before building."}
      </p>
    </section>
  );
}
