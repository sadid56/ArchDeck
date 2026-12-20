import React, { useRef } from "react";
import { Check } from "lucide-react";
import { useOutsideClick } from "@/hooks/useOutsideClick";

export interface DropdownItemProps {
  icon?: React.ReactNode;
  label: React.ReactNode;
  onClick: () => void;
  active?: boolean;
  variant?: "default" | "danger" | "warning";
  disabled?: boolean;
}

export interface DropdownDividerProps {}

export interface DropdownContainerProps {
  x?: number;
  y?: number;
  header?: React.ReactNode;
  onClose: () => void;
  children: React.ReactNode;
  width?: string;
  className?: string;
}

export const DropdownItem: React.FC<DropdownItemProps> = ({
  icon,
  label,
  onClick,
  active = false,
  variant = "default",
  disabled = false,
}) => {
  const variantStyles = {
    default: active
      ? "bg-accent-soft text-accent border-accent/25"
      : "text-text-secondary border-transparent hover:bg-accent-soft/50 hover:text-text-primary hover:border-accent/25",
    danger: "text-danger border-transparent hover:bg-danger/15 hover:text-danger",
    warning: "text-warning border-transparent hover:bg-warning/15 hover:text-warning",
  };

  return (
    <button
      type="button"
      role="menuitem"
      onClick={onClick}
      disabled={disabled}
      className={`w-full px-2.5 py-2 rounded-lg border flex items-center gap-2 text-xs font-medium transition-colors duration-100 cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed select-none ${variantStyles[variant]}`}
    >
      {icon && <span className="shrink-0">{icon}</span>}
      <span className="truncate flex-1 text-left">{label}</span>
      {active && <Check size={13} className="shrink-0 text-accent" />}
    </button>
  );
};

export const DropdownDivider: React.FC = () => {
  return <div className="h-px bg-surface-border my-1" />;
};

export const Dropdown: React.FC<DropdownContainerProps> = ({
  x,
  y,
  header,
  onClose,
  children,
  width = "w-52",
  className = "",
}) => {
  const menuRef = useRef<HTMLDivElement | null>(null);
  useOutsideClick(menuRef, onClose);

  const style: React.CSSProperties = {};
  if (x !== undefined && y !== undefined) {
    const adjustedX = Math.min(x, window.innerWidth - 220);
    const adjustedY = Math.min(y, window.innerHeight - 280);
    style.left = `${adjustedX}px`;
    style.top = `${adjustedY}px`;
    style.position = "fixed";
  }

  return (
    <div
      ref={menuRef}
      role="menu"
      style={style}
      className={`z-50 ${width} bg-surface/95 backdrop-blur-xl border border-border-strong/60 rounded-xl shadow-[0_12px_32px_rgba(0,0,0,0.45)] p-1.5 space-y-0.5 text-xs select-none ${className}`}
    >
      {header && (
        <div className="px-2.5 pb-2 pt-1 border-b border-surface-border text-[11px] font-semibold text-text-secondary truncate mb-1.5">
          {header}
        </div>
      )}
      {children}
    </div>
  );
};
