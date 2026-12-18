import { useEffect, useRef, useState } from "react";
import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import { Package as Box, ChevronDown, Search } from "lucide-react";
import { Button } from "@/components/ui/Button";
import { Dropdown, DropdownItem } from "@/components/ui/Dropdown";
import { Card } from "@/components/ui/Card";
import { Input } from "@/components/ui/Input";
import { Status } from "@/components/Status";
import { Skeleton } from "@/components/ui/Skeleton";
import { EmptyState } from "@/components/ui/EmptyState";
import { PAGE_SIZE, PackageCard } from "@/features/packages/PackageCard";
import { Pagination } from "@/components/ui/Pagination";
import { PackageModal } from "@/features/packages/PackageModal";
import type { Package, Settings, Review } from "@/types";

export { PackageCard, PackageModal };

interface PageResponse {
  items: Package[];
  total: number;
  page: number;
  page_size: number;
  total_pages: number;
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
  const integrations = useQuery({
    queryKey: ["integrations"],
    queryFn: () =>
      invoke<{ aur: boolean; flatpak: boolean; chaotic_aur: boolean }>(
        "integrations",
      ),
  });

  const sources = [
    "All",
    "Pacman",
    ...(explore
      ? [...(integrations.data?.aur ? ["AUR"] : []), "Chaotic-AUR"]
      : [...(integrations.data?.chaotic_aur ? ["Chaotic-AUR"] : []), "Local"]),
    ...(settings.flatpak && integrations.data?.flatpak ? ["Flatpak"] : []),
  ];

  const [selectedSource, select] = useState("All");
  const source = sources.includes(selectedSource) ? selectedSource : "All";
  const [menuOpen, setMenuOpen] = useState(false);
  const [search, setSearch] = useState("");
  const [query, setQuery] = useState("");
  const [currentPage, setCurrentPage] = useState(1);
  const [selected, setSelected] = useState<Package | null>(null);
  const topRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const t = setTimeout(() => setQuery(search.trim()), 350);
    return () => clearTimeout(t);
  }, [search]);

  const isChaotic = source === "Chaotic-AUR";
  const chaotic = useQuery({
    queryKey: ["chaotic-status"],
    queryFn: () =>
      invoke<{ enabled: boolean; keyring: boolean; mirrorlist: boolean }>(
        "chaotic_status",
      ),
    enabled: isChaotic,
  });

  const action = explore ? "explore" : "installed";
  const pageQuery = useQuery({
    queryKey: [
      "packages-page",
      action,
      source,
      settings.helper,
      settings.flatpak,
      settings.identify,
      query,
      currentPage,
    ],
    queryFn: () =>
      invoke<PageResponse>("list_page", {
        request: {
          action,
          source,
          helper: settings.helper,
          query,
          page: currentPage,
          page_size: PAGE_SIZE,
          flatpak: settings.flatpak,
          identify: settings.identify,
        },
      }),
    enabled: !isChaotic || !!chaotic.data?.enabled,
    placeholderData: keepPreviousData,
  });

  const data = pageQuery.data;
  const visibleRows = data?.items ?? [];
  const total = data?.total ?? 0;
  const totalPages = data?.total_pages ?? 1;
  const safePage = data?.page ?? currentPage;
  const start = (safePage - 1) * PAGE_SIZE;

  function goToPage(next: number) {
    setCurrentPage(next);
    topRef.current?.scrollIntoView({ behavior: "smooth", block: "start" });
  }

  function changeSource(next: string) {
    select(next);
    setCurrentPage(1);
    setMenuOpen(false);
  }

  return (
    <>
      <div ref={topRef} className="flex items-center gap-2.5">
        <Input
          containerClassName="flex-1"
          leftIcon={<Search size={15} />}
          placeholder={`Search ${source === "All" ? "all packages" : source}…`}
          value={search}
          onChange={(e) => {
            setSearch(e.target.value);
            setCurrentPage(1);
          }}
        />
        <div className="relative">
          <Button
            size="sm"
            variant="secondary"
            className="h-8 rounded-lg"
            rightIcon={<ChevronDown size={14} />}
            onMouseDown={(e) => e.stopPropagation()}
            onTouchStart={(e) => e.stopPropagation()}
            onClick={() => setMenuOpen((v) => !v)}
          >
            {source}
          </Button>
          {menuOpen && (
            <Dropdown
              className="absolute right-0 top-full mt-1.5"
              onClose={() => setMenuOpen(false)}
            >
              {sources.map((tab) => (
                <DropdownItem
                  key={tab}
                  label={tab}
                  onClick={() => changeSource(tab)}
                />
              ))}
            </Dropdown>
          )}
        </div>
      </div>

      {isChaotic && chaotic.data && !chaotic.data.enabled ? (
        <Card className="p-5 flex items-center justify-between gap-4">
          <div>
            <h3 className="font-semibold text-sm text-text-primary">
              Chaotic-AUR is not enabled
            </h3>
            <p className="text-xs text-text-muted mt-1">
              Enable the Chaotic-AUR repository in Settings to browse and
              install pre-built AUR packages directly with Pacman.
            </p>
          </div>
          <Button
            size="sm"
            variant="primary"
            onClick={() =>
              review({
                action: "chaotic-enable",
                title: "Enable Chaotic-AUR repository?",
                warning:
                  "Imports the Chaotic-AUR GPG key, installs chaotic-keyring and chaotic-mirrorlist, and adds [chaotic-aur] to /etc/pacman.conf.",
              })
            }
          >
            Enable Chaotic-AUR
          </Button>
        </Card>
      ) : (
        <>
          <Status state={{ ...pageQuery, isFetching: false }} />

          {pageQuery.isFetching && !visibleRows.length ? (
            <div className="space-y-3">
              <Skeleton width={160} height={14} rounded="md" />
              <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-2.5">
                {Array.from({ length: 12 }).map((_, i) => (
                  <Skeleton key={i} height={66} rounded="xl" />
                ))}
              </div>
            </div>
          ) : !pageQuery.isFetching && !pageQuery.error && total === 0 ? (
            <EmptyState
              icon={<Box size={22} />}
              title={
                query
                  ? `No ${source} packages matching "${query}"`
                  : `No ${source} packages found`
              }
              description={
                query
                  ? "Try a different package name, clear your search, or switch sources."
                  : "Nothing to display for this source right now."
              }
              action={
                query ? (
                  <Button
                    size="sm"
                    variant="secondary"
                    onClick={() => {
                      setSearch("");
                      setCurrentPage(1);
                    }}
                  >
                    Clear search
                  </Button>
                ) : undefined
              }
            />
          ) : total > 0 ? (
            <>
              <div className="flex items-center justify-between text-text-muted">
                <span>
                  {`Showing ${start + 1}–${Math.min(start + visibleRows.length, total)} of ${total.toLocaleString()} results · Click a card for details`}
                </span>
                {pageQuery.isFetching && (
                  <span className="text-[11px] text-text-muted">Updating…</span>
                )}
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-2.5">
                {visibleRows.map((pkg) => (
                  <PackageCard
                    key={`${pkg.source}:${pkg.repo}:${pkg.id}:${pkg.scope}`}
                    pkg={pkg}
                    onSelect={() => setSelected(pkg)}
                  />
                ))}
              </div>

              <Pagination
                current={safePage}
                total={totalPages}
                onChange={goToPage}
              />
            </>
          ) : null}
        </>
      )}

      {selected && (
        <PackageModal
          key={[
            selected.source,
            selected.repo,
            selected.id,
            selected.scope,
          ].join(":")}
          pkg={selected}
          onClose={() => setSelected(null)}
          review={review}
        />
      )}
    </>
  );
}
