import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import {
  ChevronDown,
  RefreshCw,
  ScrollText,
  Search,
  Trash2,
} from "lucide-react";
import { Card } from "@/components/ui/Card";
import { Button } from "@/components/ui/Button";
import { Input } from "@/components/ui/Input";
import { Dropdown, DropdownItem } from "@/components/ui/Dropdown";
import { EmptyState } from "@/components/ui/EmptyState";
import { Skeleton } from "@/components/ui/Skeleton";
import { Status } from "@/components/Status";
import { LogViewer } from "@/features/logs/LogViewer";

const LOG_SOURCES = [
  { id: "boot-errors", label: "System Errors (Boot)" },
  { id: "boot-all", label: "All Boot Logs" },
  { id: "kernel", label: "Kernel / dmesg" },
  { id: "pacman", label: "Pacman Logs" },
  { id: "app-errors", label: "App Error Logs" },
] as const;

type LogSource = (typeof LOG_SOURCES)[number]["id"];

export function Logs({
  errors,
  clearErrors,
}: {
  errors: string[];
  clearErrors: () => void;
}) {
  const [source, setSource] = useState<LogSource>("boot-errors");
  const [menuOpen, setMenuOpen] = useState(false);
  const [search, setSearch] = useState("");
  const [copied, setCopied] = useState(false);

  const isAppErrors = source === "app-errors";
  const state = useQuery({
    queryKey: ["logs", source],
    queryFn: () => invoke<string>("logs", { source, unit: "" }),
    enabled: !isAppErrors,
  });

  const activeLabel =
    LOG_SOURCES.find((s) => s.id === source)?.label ?? "Select log source";

  const rawText = isAppErrors ? errors.join("\n") : (state.data ?? "");
  const needle = search.trim().toLowerCase();
  const lines = rawText
    .split("\n")
    .filter((line) => line.trim() !== "")
    .filter((line) => !needle || line.toLowerCase().includes(needle));

  function copyLogs() {
    if (!lines.length) return;
    void navigator.clipboard.writeText(lines.join("\n")).then(() => {
      setCopied(true);
      setTimeout(() => setCopied(false), 1800);
    });
  }

  return (
    <>
      <div className="flex flex-wrap items-center gap-3">
        <div className="relative">
          <Button
            size="sm"
            variant="secondary"
            className="h-8 rounded-lg"
            rightIcon={<ChevronDown size={14} />}
            onMouseDown={(e) => e.stopPropagation()}
            onTouchStart={(e) => e.stopPropagation()}
            onClick={() => setMenuOpen((o) => !o)}
          >
            {activeLabel}
          </Button>
          {menuOpen && (
            <Dropdown
              className="absolute left-0 top-full mt-1.5"
              onClose={() => setMenuOpen(false)}
            >
              {LOG_SOURCES.map((item) => (
                <DropdownItem
                  key={item.id}
                  label={item.label}
                  onClick={() => {
                    setSource(item.id);
                    setMenuOpen(false);
                  }}
                />
              ))}
            </Dropdown>
          )}
        </div>

        <Input
          containerClassName="flex-1 min-w-48"
          leftIcon={<Search size={15} />}
          placeholder="Filter log lines…"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
        />

        {isAppErrors ? (
          <Button
            size="sm"
            variant="secondary"
            className="h-8 rounded-lg"
            leftIcon={<Trash2 size={14} />}
            disabled={!errors.length}
            onClick={clearErrors}
          >
            Clear
          </Button>
        ) : (
          <Button
            size="sm"
            variant="secondary"
            className="h-8 rounded-lg"
            leftIcon={
              <RefreshCw
                size={14}
                className={state.isFetching ? "animate-spin" : ""}
              />
            }
            disabled={state.isFetching}
            onClick={() => state.refetch()}
          >
            Refresh
          </Button>
        )}
      </div>

      {!isAppErrors && state.isLoading ? (
        <Card padding="none" className="overflow-hidden">
          <div className="flex items-center justify-between px-4 py-2 border-b border-surface-border bg-surface-subtle">
            <Skeleton width={140} height={14} rounded="md" />
            <Skeleton width={70} height={14} rounded="md" />
          </div>
          <div className="bg-[#0c0e14] p-4 space-y-2.5">
            {[92, 78, 86, 64, 95, 72, 84, 60, 88, 76].map((w, i) => (
              <Skeleton key={i} width={`${w}%`} height={14} rounded="md" />
            ))}
          </div>
        </Card>
      ) : !isAppErrors && state.error ? (
        <Status state={{ error: state.error, isFetching: false }} />
      ) : lines.length ? (
        <LogViewer
          label={activeLabel}
          lines={lines}
          copied={copied}
          onCopy={copyLogs}
        />
      ) : (
        <EmptyState
          icon={<ScrollText size={22} />}
          title={
            isAppErrors ? "No errors this session" : "No matching log entries"
          }
          description={
            search.trim()
              ? `No log lines matched "${search.trim()}".`
              : isAppErrors
                ? "Runtime and IPC errors will appear here if any occur."
                : "Try selecting a different log source from the dropdown."
          }
          action={
            search.trim() ? (
              <Button
                size="sm"
                variant="secondary"
                onClick={() => setSearch("")}
              >
                Clear filter
              </Button>
            ) : undefined
          }
        />
      )}
    </>
  );
}
