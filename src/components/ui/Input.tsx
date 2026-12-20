import React from "react";
import { X } from "lucide-react";
import { Label } from "@/components/ui/Label";

export interface InputProps extends React.InputHTMLAttributes<HTMLInputElement> {
  label?: string;
  leftIcon?: React.ReactNode;
  rightSlot?: React.ReactNode;
  onClear?: () => void;
  containerClassName?: string;
  surface?: "default" | "subtle";
}

export const Input = React.forwardRef<HTMLInputElement, InputProps>(
  (
    {
      label,
      leftIcon,
      rightSlot,
      onClear,
      className = "",
      containerClassName = "",
      surface = "default",
      id,
      ...props
    },
    ref,
  ) => {
    const generatedId = React.useId();
    const inputId = id ?? (label ? generatedId : undefined);
    const bgClass = surface === "subtle" ? "bg-surface-subtle" : "bg-surface";
    const showClear = Boolean(onClear && String(props.value ?? "").length > 0);
    const rightContent =
      rightSlot ??
      (showClear ? (
        <button
          type="button"
          aria-label="Clear search"
          onClick={onClear}
          className="p-0.5 rounded-md text-text-muted hover:text-text-primary hover:bg-surface-hover cursor-pointer transition-colors"
        >
          <X size={13} />
        </button>
      ) : null);

    return (
      <div className={containerClassName}>
        {label && (
          <Label htmlFor={inputId} className="mb-1">
            {label}
          </Label>
        )}
        <div className="relative">
          {leftIcon && (
            <span className="absolute left-2.5 top-1/2 -translate-y-1/2 text-text-muted pointer-events-none flex items-center">
              {leftIcon}
            </span>
          )}
          <input
            ref={ref}
            id={inputId}
            className={`w-full h-8 rounded-lg border border-surface-border ${bgClass} ${
              leftIcon ? "pl-8" : "pl-3"
            } ${
              rightContent ? "pr-8" : "pr-3"
            } text-xs text-text-primary placeholder:text-text-muted focus:outline-none focus:border-accent transition-colors ${className}`}
            {...props}
          />
          {rightContent && (
            <span className="absolute right-2 top-1/2 -translate-y-1/2 flex items-center">
              {rightContent}
            </span>
          )}
        </div>
      </div>
    );
  },
);

Input.displayName = "Input";
