import {
  LayoutGrid,
  Cog,
  FileCog,
  Compass,
  Package,
  ArrowDownToLine,
  RefreshCw,
  Wrench,
  ShieldCheck,
  ScrollText,
} from "lucide-react";

export const sidebarItems = [
  { label: "Overview", icon: LayoutGrid, path: "/" },
  { label: "Explore", icon: Compass, path: "/explore" },
  { label: "Installed", icon: Package, path: "/installed" },
  { label: "Updates", icon: RefreshCw, path: "/updates" },
  { label: "Local installer", icon: ArrowDownToLine, path: "/installer" },
  { label: "Services", icon: Cog, path: "/services" },
  { label: "Configuration", icon: FileCog, path: "/configuration" },
  { label: "Maintenance", icon: Wrench, path: "/maintenance" },
  { label: "Security", icon: ShieldCheck, path: "/security" },
  { label: "Logs", icon: ScrollText, path: "/logs" },
];
