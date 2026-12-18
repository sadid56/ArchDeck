import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import {
  Activity,
  AlertTriangle,
  CheckCircle2,
  Cog,
  RefreshCw,
  Search,
} from "lucide-react";
import { StatCard } from "@/components/ui/StatCard";
import { Button } from "@/components/ui/Button";
import { Input } from "@/components/ui/Input";
import { EmptyState } from "@/components/ui/EmptyState";
import { Skeleton } from "@/components/ui/Skeleton";
import { Status } from "@/components/Status";
import { ServiceCard } from "@/features/services/ServiceCard";
import { ServiceModal } from "@/features/services/ServiceModal";
import type { ServiceFilter, ServiceUnit } from "@/features/services/types";
import type { Review } from "@/types";

export function Services({ review }: { review: Review }) {
  const [filter, setFilter] = useState<ServiceFilter>("all");
  const [search, setSearch] = useState("");
  const [limit, setLimit] = useState(50);
  const [selected, setSelected] = useState<ServiceUnit | null>(null);

  const state = useQuery({
    queryKey: ["services"],
    queryFn: () => invoke<ServiceUnit[]>("services"),
  });

  const units = state.data ?? [];
  const runningCount = units.filter(
    (u) => u.active === "active" && u.sub === "running",
  ).length;
  const failedCount = units.filter(
    (u) => u.active === "failed" || u.sub === "failed",
  ).length;

  const needle = search.trim().toLowerCase();
  const filtered = units.filter((u) => {
    if (
      filter === "running" &&
      !(u.active === "active" && u.sub === "running")
    ) {
      return false;
    }
    if (filter === "failed" && !(u.active === "failed" || u.sub === "failed")) {
      return false;
    }
    if (!needle) return true;
    return (
      u.name.toLowerCase().includes(needle) ||
      u.description.toLowerCase().includes(needle)
    );
  });

  const cards: {
    id: ServiceFilter;
    label: string;
    value: number | undefined;
    icon: typeof Activity;
  }[] = [
    {
      id: "all",
      label: "Total services",
      value: state.data ? units.length : undefined,
      icon: Activity,
    },
    {
      id: "running",
      label: "Running",
      value: state.data ? runningCount : undefined,
      icon: CheckCircle2,
    },
    {
      id: "failed",
      label: "Failed",
      value: state.data ? failedCount : undefined,
      icon: AlertTriangle,
    },
  ];

  return (
    <>
      <div className="grid grid-cols-3 gap-3">
        {cards.map(({ id, label, value, icon }) => (
          <StatCard
            key={id}
            label={label}
            value={value}
            icon={icon}
            active={filter === id}
            onClick={() => {
              setFilter(id);
              setLimit(50);
            }}
          />
        ))}
      </div>

      <div className="flex items-center gap-3">
        <Input
          containerClassName="flex-1"
          leftIcon={<Search size={15} />}
          placeholder="Search services…"
          value={search}
          onChange={(e) => {
            setSearch(e.target.value);
            setLimit(50);
          }}
        />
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
      </div>

      {state.isLoading || (state.isFetching && !state.data) ? (
        <div className="space-y-2.5">
          <Skeleton width={120} height={14} rounded="md" />
          <div className="grid grid-cols-1 md:grid-cols-2 gap-2.5">
            {[0, 1, 2, 3, 4, 5].map((i) => (
              <Skeleton key={i} height={64} rounded="xl" />
            ))}
          </div>
        </div>
      ) : state.error ? (
        <Status state={{ error: state.error, isFetching: false }} />
      ) : (
        <>
          {state.data && (
            <div className="text-text-muted">
              {`${filtered.length} ${filtered.length === 1 ? "service" : "services"}`}
            </div>
          )}

          {state.data && !filtered.length ? (
            <EmptyState
              icon={<Cog size={22} />}
              title="No matching services"
              description={
                filter === "failed"
                  ? "No failed systemd services found."
                  : "Try clearing your search or switching the filter."
              }
              action={
                search.trim() || filter !== "all" ? (
                  <Button
                    size="sm"
                    variant="secondary"
                    onClick={() => {
                      setSearch("");
                      setFilter("all");
                    }}
                  >
                    Reset filters
                  </Button>
                ) : undefined
              }
            />
          ) : (
            <div className="grid grid-cols-1 md:grid-cols-2 gap-2.5">
              {filtered.slice(0, limit).map((unit) => (
                <ServiceCard
                  key={unit.name}
                  unit={unit}
                  onSelect={() => setSelected(unit)}
                />
              ))}
            </div>
          )}

          {filtered.length > limit && (
            <Button fullWidth onClick={() => setLimit(limit + 50)}>
              Show more
            </Button>
          )}
        </>
      )}

      {selected && (
        <ServiceModal
          key={selected.name}
          unit={selected}
          onClose={() => setSelected(null)}
          review={review}
        />
      )}
    </>
  );
}
