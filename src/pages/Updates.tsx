import { useState } from "react";
import { Button } from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import { usePackages } from "../hooks/usePackages";
import { PackageRow } from "./Packages";
import { News } from "./System";
import { Status } from "../components/Status";
import type { Settings, Review } from "../types";

function Source({
  source,
  settings,
  review,
}: {
  source: string;
  settings: Settings;
  review: Review;
}) {
  const state = usePackages("updates", source, settings.helper);
  const [open, setOpen] = useState(source === "Firmware");
  return (
    <div className="space-y-2">
      <Card padding="sm" className="flex items-center justify-between">
        <button
          className="text-left cursor-pointer flex-1"
          onClick={() => setOpen(!open)}
        >
          <span className="text-sm font-semibold">{source}</span>
          <span className="ml-3 text-text-secondary">
            {state.error
              ? "Check failed"
              : state.data?.length
                ? state.data.length + " available · " + (open ? "Hide" : "Show")
                : state.data
                  ? "Up to date"
                  : ""}
          </span>
        </button>
        {source !== "Firmware" && (
          <Button
            variant="secondary"
            disabled={!state.data?.length || state.isFetching || !!state.error}
            onClick={() =>
              review({
                title: "Upgrade " + source + " packages?",
                action: "upgrade",
                package: { source },
              })
            }
          >
            Upgrade
          </Button>
        )}
      </Card>
      <Status state={state} />
      {!state.error &&
        open &&
        state.data?.map((pkg) => (
          <PackageRow
            key={pkg.scope + pkg.id}
            pkg={pkg}
            review={review}
            updates
          />
        ))}
    </div>
  );
}
export function Updates({
  settings,
  review,
}: {
  settings: Settings;
  review: Review;
}) {
  return (
    <>
      <News />
      {[
        "Pacman",
        "AUR",
        ...(settings.flatpak ? ["Flatpak"] : []),
        "Firmware",
      ].map((source) => (
        <Source
          source={source}
          key={source}
          settings={settings}
          review={review}
        />
      ))}
    </>
  );
}
