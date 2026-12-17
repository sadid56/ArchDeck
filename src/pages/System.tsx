import { useDoctor } from "../hooks/useDoctor";
import { DoctorOverview, Doctor } from "./Doctor";
import { useEffect } from "react";
import { useNavigate } from "react-router-dom";
import { useQuery } from "@tanstack/react-query";
import { invoke } from "@tauri-apps/api/core";
import { openUrl } from "@tauri-apps/plugin-opener";
import {
  Activity,
  Database,
  Package,
  HardDrive,
  ChevronRight,
  ArrowUpRight,
} from "lucide-react";
import { Button } from "../components/ui/Button";
import { Card } from "../components/ui/Card";
import { Status } from "../components/Status";
import { usePackages } from "../hooks/usePackages";
import type { Settings, Review } from "../types";

export function News() {
  const news = useQuery({
    queryKey: ["news"],
    queryFn: () => invoke<{ title: string; link: string }[]>("news"),
  });
  return (
    <Card className="space-y-3">
      <h2 className="text-sm font-semibold">Arch Linux news</h2>
      <Status state={news} />
      {news.data?.map((item) => (
        <button
          key={item.link}
          className="flex items-center w-full gap-2 cursor-pointer text-text-secondary hover:text-accent text-left"
          onClick={() => openUrl(item.link)}
        >
          <ArrowUpRight className="shrink-0 text-accent" size={14} />
          {item.title}
        </button>
      ))}
    </Card>
  );
}
export function Overview({ settings }: { settings: Settings }) {
  const navigate = useNavigate();
  const packages = usePackages("installed", "Pacman", settings.helper);
  useEffect(() => {
    if (packages.data)
      void invoke("inventory_ready", { count: packages.data.length });
  }, [packages.data]);
  const rows = useDoctor();
  const find = (kind: string) => rows.find((row) => row.kind === kind);
  function count(kind: string) {
    const item = find(kind);
    return item && ["passed", "warning", "info"].includes(item.level)
      ? item.details.split("\n").filter(Boolean).length
      : undefined;
  }
  const failed = count("services");
  const cache = find("cache");
  const metrics = [
    {
      label: "Installed packages",
      value: packages.data?.length.toLocaleString(),
      icon: Package,
      color: "text-accent",
      path: "/installed",
    },
    {
      label: "Package cache",
      value: cache?.level === "info" ? cache.summary : undefined,
      icon: HardDrive,
      color: "text-accent-purple",
      path: "/maintenance",
    },
    {
      label: "Orphans",
      value: count("orphans"),
      icon: Database,
      color: "text-warning",
      path: "/maintenance",
    },
    {
      label: "Failed units",
      value: failed,
      icon: Activity,
      color:
        failed === undefined
          ? "text-text-muted"
          : failed
            ? "text-danger"
            : "text-success",
      path: "/services",
    },
  ];
  return (
    <>
      <div className="grid grid-cols-4 gap-3">
        {metrics.map(({ icon: Icon, label, value, color, path }) => (
          <Card
            key={label}
            variant="interactive"
            as="button"
            padding="sm"
            onClick={() => navigate(path)}
          >
            <div className="flex justify-between items-center text-text-secondary gap-1">
              {label}
              <Icon size={16} className={color} />
            </div>
            <div className="mt-4 font-semibold text-2xl tabular-nums truncate">
              {value ?? "—"}
            </div>
          </Card>
        ))}
      </div>
      <DoctorOverview rows={rows} />
      <Status state={packages} />
      <div className="grid grid-cols-[1.3fr_1fr] gap-4 items-start">
        <News />
        <Card className="space-y-3">
          <h2 className="font-semibold text-sm">Quick actions</h2>
          {[
            ["Explore packages", "/explore"],
            ["Check for updates", "/updates"],
            ["Install a local file", "/installer"],
            ["Run a security audit", "/security"],
          ].map(([label, path]) => (
            <button
              key={path}
              onClick={() => navigate(path)}
              className="flex justify-between cursor-pointer items-center w-full rounded-lg p-3 bg-surface-subtle text-text-secondary hover:text-accent"
            >
              {label}
              <ChevronRight size={14} />
            </button>
          ))}
        </Card>
      </div>
    </>
  );
}
const actions = [
  [
    "cache",
    "Clean package cache",
    "Keep the two most recent versions per package.",
  ],
  [
    "orphans",
    "Remove orphan packages",
    "Review unneeded dependencies in Pacman.",
  ],
  [
    "journal",
    "Trim system journal",
    "Remove archived logs older than two weeks.",
  ],
  [
    "keys",
    "Refresh signing keys",
    "Refresh the Pacman keyring from keyservers.",
  ],
  [
    "mirrors",
    "Rank mirrors",
    "Replace the mirrorlist using the ten most recent HTTPS mirrors, sorted by speed.",
  ],
];
export function Maintenance({ review }: { review: Review }) {
  return (
    <>
      <Doctor group="Maintenance" review={review} />
      {actions.map(([action, title, warning]) => (
        <Card
          key={action}
          className="flex items-center justify-between gap-5"
          padding="sm"
        >
          <div>
            <p className="font-semibold text-sm">{title}</p>
            <p className="text-text-muted mt-1">{warning}</p>
          </div>
          <Button
            variant="secondary"
            onClick={() => review({ action, title: title + "?", warning })}
          >
            Review
          </Button>
        </Card>
      ))}
    </>
  );
}
export function Security({ review }: { review: Review }) {
  const state = useQuery({
    queryKey: ["security"],
    queryFn: () => invoke<string>("audit"),
  });
  return (
    <>
      <Card className="space-y-3">
        <h2 className="font-semibold text-sm">Firewall services</h2>
        <Status state={state} />
        <pre className="text-text-secondary whitespace-pre-wrap">
          {state.data}
        </pre>
      </Card>
      <Doctor group="Security" review={review} />
    </>
  );
}
