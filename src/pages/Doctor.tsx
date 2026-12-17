import { readActivity, clearActivity } from "../features/activity";
import { PackageBackup } from "../features/PackageBackup";
import { useState } from "react";
import { useLocation, useNavigate, useSearchParams } from "react-router-dom";
import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import { ChevronRight, RefreshCw, Stethoscope } from "lucide-react";
import { useDoctor, type Report, type Level } from "../hooks/useDoctor";
import { Card } from "../components/ui/Card";
import { Button } from "../components/ui/Button";
import { Tabs } from "../components/ui/Tabs";
import { Status } from "../components/Status";
import { Input } from "../components/ui/Input";
import type { Review } from "../types";

const colors: Record<Level, string> = {
  critical: "text-danger",
  warning: "text-warning",
  passed: "text-success",
  unknown: "text-text-secondary",
  unsupported: "text-text-muted",
  pending: "text-text-muted",
  info: "text-accent",
};
const attention = (row: Report) =>
  row.level === "critical" || row.level === "warning";
function Summary({ rows }: { rows: Report[] }) {
  const groups = [
    ["Need attention", rows.filter(attention).length, "text-warning"],
    [
      "Not run",
      rows.filter((r) => r.level === "pending" && !r.loading).length,
      "text-text-muted",
    ],
    ["Passed", rows.filter((r) => r.level === "passed").length, "text-success"],
    [
      "Unavailable",
      rows.filter((r) => ["unknown", "unsupported"].includes(r.level)).length,
      "text-text-secondary",
    ],
    [
      "Informational",
      rows.filter((r) => r.level === "info").length,
      "text-accent",
    ],
  ] as const;
  return (
    <div className="flex flex-wrap gap-4">
      {groups.map(([label, count, color]) => (
        <span key={label} className="text-text-secondary">
          <b className={color}>{count}</b> {label}
        </span>
      ))}
    </div>
  );
}
export function DoctorOverview({ rows }: { rows: Report[] }) {
  const navigate = useNavigate();
  return (
    <Card className="space-y-4">
      <div className="flex items-center justify-between">
        <h2 className="flex items-center gap-2 font-semibold text-sm">
          <Stethoscope className="text-accent" size={17} />
          System Doctor
        </h2>
        <Button
          size="sm"
          variant="secondary"
          rightIcon={<ChevronRight size={13} />}
          onClick={() => navigate("/doctor")}
        >
          View all checks
        </Button>
      </div>
      <Summary rows={rows} />
      {rows.some((r) => r.loading) && (
        <p className="text-text-muted">Checking your system…</p>
      )}
      {rows
        .filter(attention)
        .slice(0, 3)
        .map((r) => (
          <button
            key={r.kind}
            className="flex items-center text-left w-full gap-3 cursor-pointer hover:text-accent"
            onClick={() => navigate("/doctor?check=" + r.kind)}
          >
            <span className={colors[r.level]}>●</span>
            {r.title}
            <span className="truncate flex-1 text-text-secondary">
              {r.summary}
            </span>
            <ChevronRight size={14} />
          </button>
        ))}
    </Card>
  );
}

function FailedService({ unit, review }: { unit: string; review: Review }) {
  const [show, setShow] = useState(false);
  const logs = useQuery({
    queryKey: ["service-log", unit],
    queryFn: () => invoke<string>("journal", { unit }),
    enabled: show,
  });
  return (
    <div className="space-y-2">
      <div className="flex gap-2 items-center">
        <span className="flex-1 break-all">{unit}</span>
        <Button size="sm" variant="secondary" onClick={() => setShow(!show)}>
          {show ? "Hide logs" : "Inspect logs"}
        </Button>
        <Button
          size="sm"
          onClick={() =>
            review({
              action: "restart",
              package: { id: unit },
              title: "Restart " + unit + "?",
              warning:
                "This may interrupt active connections or dependent applications. Review the service logs first.",
            })
          }
        >
          Restart
        </Button>
      </div>
      {show && (
        <>
          <Status state={logs} />
          <Output value={logs.data || ""} />
        </>
      )}
    </div>
  );
}
function Output({ value }: { value: string }) {
  return value ? (
    <pre className="bg-surface-subtle text-text-secondary leading-5 rounded-lg p-3 whitespace-pre-wrap break-all max-h-64 select-text overflow-auto">
      {value}
    </pre>
  ) : null;
}
function Actions({ row, review }: { row: Report; review: Review }) {
  const navigate = useNavigate();
  const { pathname } = useLocation();
  if (row.loading || row.level === "pending" || row.level === "unsupported")
    return null;
  if (row.kind === "snapshots")
    return (
      <Button
        size="sm"
        onClick={() =>
          review({
            action: "snapshot",
            title: "Create a root snapshot?",
            warning:
              "Uses the existing Snapper root configuration. This consumes space on the same filesystem.",
          })
        }
      >
        Create snapshot
      </Button>
    );
  if (row.level === "unknown" || row.level === "passed") return null;
  if (row.kind === "services")
    return row.details
      .split("\n")
      .map((s) => s.trim().split(/\s+/)[0])
      .filter((id) => id.endsWith(".service"))
      .map((unit) => <FailedService key={unit} unit={unit} review={review} />);
  if (row.kind === "configs")
    return row.details
      .split("\n")
      .filter(Boolean)
      .map((id) => (
        <Button
          size="sm"
          key={id}
          variant="secondary"
          onClick={() =>
            review({
              action: "compare",
              package: { id },
              title: "Compare configuration?",
            })
          }
        >
          Compare {id}
        </Button>
      ));
  const target: Record<string, string> = {
    transaction: "history",
    database: "updates",
    files: "installed",
    audit: "updates",
    rebuild: "installed",
    kernel: "updates",
    orphans: "maintenance",
    space: "maintenance",
    mirrors: "maintenance",
  };
  const path = target[row.kind];
  if (path === "maintenance" && pathname === "/maintenance") return null;
  return path ? (
    <Button size="sm" variant="secondary" onClick={() => navigate("/" + path)}>
      Review {path}
    </Button>
  ) : null;
}
function CheckCard({
  row,
  review,
  expanded,
}: {
  row: Report;
  review: Review;
  expanded: boolean;
}) {
  const [open, setOpen] = useState(expanded);
  return (
    <Card padding="sm" className="space-y-3">
      <div className="flex items-center gap-3">
        <button
          onClick={() => setOpen(!open)}
          aria-expanded={open}
          className="flex-1 flex items-center gap-3 cursor-pointer text-left min-w-0"
        >
          <ChevronRight
            size={15}
            className={open ? "rotate-90 shrink-0" : "shrink-0"}
          />
          <span className="min-w-0">
            <span className="block font-semibold text-sm">{row.title}</span>
            <span className="block mt-1 text-text-secondary break-words">
              {row.summary}
            </span>
          </span>
        </button>
        <span className={colors[row.level] + " capitalize"}>
          {row.loading ? "Checking" : row.level}
        </span>
        <Button
          variant="secondary"
          size="sm"
          disabled={row.loading}
          onClick={() => row.scan()}
        >
          {row.updated ? "Recheck" : "Run"}
        </Button>
      </div>
      {open && (
        <div className="border-t border-surface-border pt-3 space-y-3">
          <p className="text-text-muted">
            {row.group} ·{" "}
            {row.updated
              ? new Date(row.updated).toLocaleString()
              : "Not checked yet"}
          </p>
          <Output value={row.details} />
          {row.level !== "passed" && (
            <p className="text-text-secondary leading-5">{row.advice}</p>
          )}
          <Actions row={row} review={review} />
        </div>
      )}
    </Card>
  );
}

export function Doctor({ group, review }: { group?: string; review: Review }) {
  const rows = useDoctor(group);
  const [filter, setFilter] = useState("All");
  const [params] = useSearchParams();
  const selected = params.get("check");
  const scope = rows;
  const visible = scope.filter(
    (r) =>
      filter === "All" ||
      (filter === "Attention"
        ? attention(r)
        : filter === "Unavailable"
          ? ["unknown", "unsupported"].includes(r.level)
          : r.level === "pending"),
  );
  if (selected)
    visible.sort(
      (a, b) => Number(b.kind === selected) - Number(a.kind === selected),
    );
  const scanning = scope.some((r) => r.loading);
  return (
    <>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <Summary rows={scope} />
        <Button
          disabled={scanning}
          leftIcon={
            <RefreshCw size={14} className={scanning ? "animate-spin" : ""} />
          }
          onClick={() => scope.forEach((r) => void r.scan())}
        >
          {scanning ? "Checking…" : group ? "Check again" : "Run full scan"}
        </Button>
      </div>
      {!group && (
        <>
          <p className="text-text-muted">
            A full scan includes package files, rebuild candidates and an online
            security check.
          </p>
          <Tabs
            items={["All", "Attention", "Unavailable", "Not run"].map((id) => ({
              id,
              label: id,
            }))}
            value={filter}
            onChange={setFilter}
          />
        </>
      )}
      {group === "Security" && (
        <p className="text-text-secondary">
          Run the advisory check to query the Arch security service using
          arch-audit.
        </p>
      )}
      {group === "Backup & Recovery" && <PackageBackup review={review} />}
      {group === "Backup & Recovery" && (
        <Card>
          Root snapshots use an existing Snapper configuration. Check your
          recovery points before upgrades. Restoring the running system is not
          available here.
        </Card>
      )}
      {!visible.length && <Card>No checks match this filter.</Card>}
      <div className="space-y-2">
        {visible.map((row) => (
          <CheckCard
            key={row.kind}
            row={row}
            review={review}
            expanded={!!group || row.kind === selected}
          />
        ))}
      </div>
    </>
  );
}

export function History() {
  const [view, setView] = useState("Pacman");
  const [activity, setActivity] = useState(readActivity);
  return (
    <>
      <Tabs
        items={["Pacman", "ArchDeck"].map((id) => ({ id, label: id }))}
        value={view}
        onChange={setView}
      />
      {view === "Pacman" ? (
        <PackageHistory />
      ) : (
        <Card className="divide-y divide-surface-border">
          <div className="flex justify-between items-center pb-3">
            Last 200 actions on this device
            <Button
              variant="secondary"
              size="sm"
              onClick={() => {
                clearActivity();
                setActivity([]);
              }}
            >
              Clear activity
            </Button>
          </div>
          {!activity.length && <p className="pt-3">No recorded actions.</p>}
          {activity.map((event, i) => (
            <div className="py-3 flex gap-4 items-center" key={i}>
              <span className="text-text-muted">
                {new Date(event.when).toLocaleString()}
              </span>
              <span className="flex-1 break-all">
                {event.action} {event.target}
              </span>
              <span className={event.success ? "text-success" : "text-warning"}>
                {event.success ? "Completed" : "Failed"}
              </span>
            </div>
          ))}
        </Card>
      )}
    </>
  );
}
function PackageHistory() {
  const [query, setQuery] = useState("");
  const state = useQuery({
    queryKey: ["history"],
    queryFn: () => invoke<string[]>("history"),
  });
  const entries = state.data?.filter((line) =>
    line.toLowerCase().includes(query.toLowerCase()),
  );
  return (
    <>
      <div className="flex items-center gap-3">
        <Input
          containerClassName="flex-1"
          placeholder="Filter package changes…"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
        />
        <Button disabled={state.isFetching} onClick={() => state.refetch()}>
          Refresh
        </Button>
      </div>
      <p className="text-text-secondary">
        Up to 500 package changes from the last 10,000 lines of the Pacman log,
        newest first.
      </p>
      <Status state={state} />
      {entries && (
        <Card className="divide-y divide-surface-border">
          {entries.length
            ? entries.map((entry, i) => (
                <div className="py-3 break-words select-text" key={i}>
                  {entry.replace(" [ALPM] ", " · ")}
                </div>
              ))
            : "No matching package changes."}
        </Card>
      )}
    </>
  );
}
