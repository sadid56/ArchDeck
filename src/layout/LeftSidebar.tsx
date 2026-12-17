import React from "react";
import { useNavigate, useLocation } from "react-router-dom";
import { Settings, MessageSquare, LucideIcon } from "lucide-react";
import { sidebarItems } from "../routes";
import { openUrl } from "@tauri-apps/plugin-opener";
import LogoIcon from "../assets/icon.svg";
interface SidebarNavButtonProps {
  label: string;
  icon: LucideIcon;
  isActive?: boolean;
  onClick: () => void;
}

const SidebarNavButton: React.FC<SidebarNavButtonProps> = ({
  label,
  icon: IconComponent,
  isActive = false,
  onClick,
}) => (
  <button
    type="button"
    onClick={onClick}
    className={`group w-full flex items-center gap-3 px-3 h-9 rounded-lg text-xs font-medium border transition-[background-color,border-color,color] duration-100 ease-out cursor-pointer ${
      isActive
        ? "bg-accent-soft text-text-primary border-accent/25"
        : "text-text-secondary border-transparent hover:bg-surface-hover hover:text-text-primary hover:border-surface-border/70"
    }`}
  >
    <IconComponent
      className={`w-4 h-4 shrink-0 transition-colors duration-100 ease-out ${
        isActive
          ? "text-accent"
          : "text-text-muted group-hover:text-text-primary"
      }`}
    />
    <span className="truncate">{label}</span>
  </button>
);

export const LeftSidebar: React.FC = () => {
  const navigate = useNavigate();
  const location = useLocation();
  const currentPath = location.pathname;

  const bottomSidebarItems = [
    { label: "Settings", icon: Settings, path: "/settings" },
  ];

  return (
    <aside className="w-60 border-r border-surface-border bg-surface-subtle flex flex-col justify-between p-3.5 shrink-0 select-none relative overflow-auto">
      <div className="space-y-5">
        {/* Logo area */}
        <button
          type="button"
          onClick={() => {
            navigate("/");
          }}
          className="flex items-center gap-2.5 px-2.5 py-1.5 hover:opacity-90 text-left w-full cursor-pointer bg-transparent border-none focus:outline-none transition-opacity duration-100"
        >
          <img
            src={LogoIcon}
            className="w-8 h-8 shrink-0"
            alt="ArchDeck Logo"
          />
          <h1 className="font-semibold text-sm text-text-primary tracking-tight">
            ArchDeck
          </h1>
        </button>

        {/* Navigation Menu */}
        <nav className="space-y-1">
          {sidebarItems.map((item) => {
            const isActive =
              item.path === "/"
                ? currentPath === "/"
                : currentPath.startsWith(item.path);

            return (
              <SidebarNavButton
                key={item.label}
                label={item.label}
                icon={item.icon}
                isActive={isActive}
                onClick={() => {
                  navigate(item.path);
                }}
              />
            );
          })}
        </nav>
      </div>

      {/* Bottom Navigation Menu */}
      <div className="pt-3 border-t border-surface-border/60">
        <nav className="space-y-1">
          {bottomSidebarItems.map((item) => (
            <SidebarNavButton
              key={item.label}
              label={item.label}
              icon={item.icon}
              isActive={currentPath.startsWith(item.path)}
              onClick={() => navigate(item.path)}
            />
          ))}
          <SidebarNavButton
            label="Feedback"
            icon={MessageSquare}
            onClick={() =>
              openUrl("https://github.com/sadid56/ArchDeck/issues")
            }
          />
        </nav>
      </div>
    </aside>
  );
};
