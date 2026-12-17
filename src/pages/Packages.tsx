import { useEffect, useState } from "react";
import {
  Package as Box,
  ChevronDown,
  Search,
  ArrowDownToLine,
  Trash2,
} from "lucide-react";
import { Button } from "../components/ui/Button";
import { Tabs } from "../components/ui/Tabs";
import { Card } from "../components/ui/Card";
import { Input } from "../components/ui/Input";
import { Status } from "../components/Status";
import { useDetails, usePackages } from "../hooks/usePackages";
import type { Package, Settings, Review } from "../types";

function Details({ pkg }: { pkg: Package }) {
  const [showBuild, setShowBuild] = useState(false);
  const localAur = pkg.installed && pkg.source === "AUR" && !!pkg.repo;
  const info = useDetails(
    localAur && !showBuild ? { ...pkg, source: "Pacman" } : pkg,
  );
  return (
    <div className="p-4 border-t border-surface-border bg-surface-subtle">
      {localAur && (
        <Button
          size="sm"
          className="mb-3"
          onClick={() => setShowBuild(!showBuild)}
        >
          {showBuild ? "Installed details" : "View PKGBUILD"}
        </Button>
      )}
      <Status state={info} />
      <pre className="max-h-72 overflow-auto select-text text-xs leading-5 text-text-secondary">
        {info.data}
      </pre>
    </div>
  );
}
export function PackageRow({
  pkg,
  review,
  updates = false,
}: {
  pkg: Package;
  review: Review;
  updates?: boolean;
}) {
  const [expanded, toggle] = useState(false);
  const remove = pkg.installed;
  const firmware = pkg.source === "Firmware";
  return (
    <Card
      padding="none"
      className="overflow-hidden hover:border-border-strong transition-colors"
    >
      <div className="flex items-center gap-3 px-4 py-3">
        <button
          className="flex flex-1 items-center min-w-0 text-left gap-3 cursor-pointer"
          onClick={() => toggle(!expanded)}
          aria-expanded={expanded}
        >
          <span className="rounded-lg p-2.5 bg-accent-soft text-accent">
            <Box size={18} />
          </span>
          <span className="flex-1 min-w-0">
            <span className="block truncate font-semibold text-sm text-text-primary">
              {pkg.name}
            </span>
            <span className="block truncate mt-1 text-text-muted">
              {[pkg.version, pkg.scope, pkg.description || pkg.repo]
                .filter(Boolean)
                .join(" · ")}
            </span>
          </span>
          <span className="bg-surface-subtle border border-surface-border rounded-md text-[11px] px-2 py-1 text-text-secondary">
            {pkg.source}
          </span>
          <ChevronDown
            size={15}
            className={expanded ? "rotate-180 text-accent" : "text-text-muted"}
          />
        </button>
        {(!updates || firmware) && (
          <Button
            size="sm"
            variant="secondary"
            leftIcon={
              remove ? (
                <Trash2 size={13} className="text-danger" />
              ) : (
                <ArrowDownToLine size={13} />
              )
            }
            onClick={() =>
              review({
                action: firmware ? "firmware" : remove ? "remove" : "install",
                package: pkg,
                title:
                  (firmware ? "Update " : remove ? "Remove " : "Install ") +
                  pkg.name +
                  "?",
                warning:
                  pkg.source === "AUR" && !remove
                    ? "Inspect the PKGBUILD and helper prompts before building community packages."
                    : undefined,
              })
            }
          >
            {firmware ? "Update" : remove ? "Remove" : "Install"}
          </Button>
        )}
      </div>
      {expanded && <Details pkg={pkg} />}
    </Card>
  );
}

export function Packages({
  page,
  settings,
  review,
}: {
  page: string;
  settings: Settings;
  review: Review;
}) {
  const explore = page === "explore";
  const sources = [
    "Pacman",
    explore ? "AUR" : "Local",
    ...(settings.flatpak ? ["Flatpak"] : []),
  ];
  const [source, select] = useState(sources[0]);
  const [search, setSearch] = useState("");
  const [query, setQuery] = useState("");
  const [limit, setLimit] = useState(40);
  useEffect(() => {
    const t = setTimeout(() => setQuery(search.trim()), 350);
    return () => clearTimeout(t);
  }, [search]);
  const aur = source === "AUR";
  const wait = aur && (query.length < 2 || search.trim() !== query);
  const list = usePackages(
    explore ? "explore" : "installed",
    !explore && source === "Pacman" && settings.identify
      ? "Identified"
      : source,
    settings.helper,
    aur ? query : "",
    !wait,
  );
  const needle = search.trim().toLowerCase();
  const rows = (list.error ? [] : list.data || []).filter(
    (p) =>
      aur ||
      [p.id, p.name, p.repo, p.description].some((x) =>
        x.toLowerCase().includes(needle),
      ),
  );
  return (
    <>
      <div className="flex justify-between items-center gap-4">
        <Tabs
          items={sources.map((id) => ({ id, label: id }))}
          value={source}
          onChange={(next) => {
            select(next);
            setLimit(40);
          }}
          size="md"
        />
        <Input
          id="package-search"
          containerClassName="flex-1 max-w-md"
          leftIcon={<Search size={15} />}
          placeholder={"Search " + source + "…"}
          value={search}
          onChange={(e) => {
            setSearch(e.target.value);
            setLimit(40);
          }}
        />
      </div>
      {wait ? (
        <Card>Enter at least two characters to search the AUR.</Card>
      ) : (
        <>
          <Status state={list} />
          {!list.error && list.data && (
            <div className="text-text-muted">
              {rows.length
                ? rows.length.toLocaleString() +
                  (rows.length === 1 ? " result" : " results") +
                  " · Select a row for details"
                : "No matching packages"}
            </div>
          )}
          <div className="space-y-2">
            {rows.slice(0, limit).map((pkg) => (
              <PackageRow
                key={[pkg.source, pkg.repo, pkg.id, pkg.scope].join(":")}
                pkg={pkg}
                review={review}
              />
            ))}
          </div>
          {rows.length > limit && (
            <Button fullWidth onClick={() => setLimit(limit + 40)}>
              Show more
            </Button>
          )}
        </>
      )}
    </>
  );
}
