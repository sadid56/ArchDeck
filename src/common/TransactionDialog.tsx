import { resizeTerminal, sendTerminalInput } from "@/api";
import { listen } from "@tauri-apps/api/event";
import { FitAddon } from "@xterm/addon-fit";
import { Terminal } from "@xterm/xterm";
import "@xterm/xterm/css/xterm.css";
import {
  Check,
  Copy,
  CornerDownLeft,
  Eraser,
  OctagonX,
  Terminal as TerminalIcon,
} from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { Button } from "@/components/ui/Button";
import { showToast } from "@/providers/ToastProvider";

const TERMINAL_FONT =
  '"JetBrainsMono Nerd Font Mono", "JetBrainsMono Nerd Font", "JetBrainsMono NFM", "JetBrainsMono NF", monospace';

export function TransactionDialog({
  onReady,
  onError,
  open,
  busy,
  close,
  result,
}: {
  onReady: (ready: boolean) => void;
  onError: (e: unknown) => void;
  open: boolean;
  busy: boolean;
  close: () => void;
  result: string;
}) {
  const host = useRef<HTMLDivElement>(null);
  const terminal = useRef<Terminal | null>(null);
  const fitAddon = useRef<FitAddon | null>(null);
  const openRef = useRef(open);
  const lastSize = useRef<{ cols: number; rows: number }>({ cols: 0, rows: 0 });
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    const term = new Terminal({
      theme: {
        background: "#0b0d13",
        foreground: "#e6edf3",
        cursor: "#38bdf8",
        cursorAccent: "#0b0d13",
        selectionBackground: "rgba(56, 189, 248, 0.25)",
        black: "#1e2230",
        red: "#ff6b81",
        green: "#2ee59d",
        yellow: "#ffd166",
        blue: "#5ea1ff",
        magenta: "#c084fc",
        cyan: "#38bdf8",
        white: "#e2e8f0",
        brightBlack: "#7c8ba1",
        brightRed: "#ff8fa3",
        brightGreen: "#5ef2b8",
        brightYellow: "#ffe08a",
        brightBlue: "#82b7ff",
        brightMagenta: "#d8b4fe",
        brightCyan: "#7dd3fc",
        brightWhite: "#ffffff",
      },
      fontFamily: TERMINAL_FONT,
      fontSize: 13.5,
      lineHeight: 1.45,
      cursorBlink: true,
      cursorStyle: "bar",
      cursorWidth: 2,
      scrollback: 3000,
      allowProposedApi: false,
    });
    terminal.current = term;
    const fit = new FitAddon();
    fitAddon.current = fit;
    term.loadAddon(fit);
    term.open(host.current!);

    const report = (e: unknown) => showToast({ type: "error", message: String(e) });

    let frame = 0;
    function scheduleResize() {
      if (!openRef.current || !host.current?.clientWidth) return;
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => {
        if (!openRef.current || !host.current?.clientWidth) return;
        fit.fit();
        if (term.cols !== lastSize.current.cols || term.rows !== lastSize.current.rows) {
          lastSize.current = { cols: term.cols, rows: term.rows };
          void resizeTerminal(term.cols, term.rows).catch(report);
        }
      });
    }

    const observer = new ResizeObserver(scheduleResize);
    observer.observe(host.current!);
    const subscriptions = [
      listen<number[]>("output", (e) => term.write(Uint8Array.from(e.payload))),
      listen("ready", () => {
        scheduleResize();
        term.focus();
      }),
    ];

    let disposed = false;
    void Promise.all(subscriptions)
      .then(() => {
        if (!disposed) onReady(true);
      })
      .catch(onError);

    // Preserve input order even when an IPC round trip spans several keystrokes.
    let pending = Promise.resolve();
    term.onData((data) => {
      pending = pending.then(() => sendTerminalInput(data)).catch(report);
    });

    return () => {
      cancelAnimationFrame(frame);
      disposed = true;
      observer.disconnect();
      subscriptions.forEach((p) => void p.then((fn) => fn()).catch(() => {}));
      term.dispose();
    };
  }, [onReady, onError]);

  useEffect(() => {
    if (result) terminal.current?.writeln("\r\n" + result.replace(/\p{Cc}/gu, " "));
  }, [result]);

  const dialog = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    openRef.current = open;
    const el = dialog.current!;
    if (open) {
      if (!el.open) el.showModal();
      const frame = requestAnimationFrame(() => {
        if (host.current?.clientWidth && fitAddon.current && terminal.current) {
          fitAddon.current.fit();
          const { cols, rows } = terminal.current;
          if (cols !== lastSize.current.cols || rows !== lastSize.current.rows) {
            lastSize.current = { cols, rows };
            void resizeTerminal(cols, rows).catch(() => {});
          }
          terminal.current.focus();
        }
      });
      return () => cancelAnimationFrame(frame);
    } else if (el.open) {
      el.close();
      lastSize.current = { cols: 0, rows: 0 };
      terminal.current?.reset();
    }
  }, [open]);

  function sendKey(data: string) {
    void sendTerminalInput(data).catch((e) => showToast({ type: "error", message: String(e) }));
    terminal.current?.focus();
  }

  function copyOutput() {
    const term = terminal.current;
    if (!term) return;
    const buffer = term.buffer.active;
    const lines: string[] = [];
    for (let i = 0; i < buffer.length; i++) {
      const line = buffer.getLine(i)?.translateToString(true);
      if (line !== undefined) lines.push(line);
    }
    const text = lines.join("\n").trimEnd();
    if (!text) return;
    void navigator.clipboard.writeText(text).then(() => {
      setCopied(true);
      setTimeout(() => setCopied(false), 1800);
    });
  }

  return (
    <dialog
      ref={dialog}
      aria-label="Transaction details"
      onCancel={(e) => {
        e.preventDefault();
        if (!busy) close();
      }}
      className="m-auto w-[min(920px,94vw)] rounded-2xl border border-surface-border bg-surface text-text-primary p-0 shadow-2xl backdrop:bg-black/70 backdrop:backdrop-blur-xs overflow-hidden"
    >
      <div className="flex items-center justify-between px-4 py-2.5 border-b border-surface-border bg-surface-subtle">
        <div className="flex items-center gap-2">
          <TerminalIcon size={15} className="text-text-muted" />
          <h2 className="font-semibold text-sm text-text-primary">
            {busy ? "Running transaction" : "Transaction details"}
          </h2>
        </div>
        <div className="flex items-center gap-1.5">
          <Button
            size="sm"
            variant="ghost"
            leftIcon={<Eraser size={13} />}
            onClick={() => {
              terminal.current?.clear();
              terminal.current?.focus();
            }}
          >
            Clear
          </Button>
          <Button
            size="sm"
            variant="ghost"
            leftIcon={copied ? <Check size={13} /> : <Copy size={13} />}
            onClick={copyOutput}
          >
            {copied ? "Copied" : "Copy"}
          </Button>
          {!busy && (
            <Button size="sm" onClick={close}>
              Done
            </Button>
          )}
        </div>
      </div>

      <div className="p-2 bg-surface">
        <div className="rounded-xl border border-surface-border/90 bg-[#0b0d13] px-3 py-2 overflow-hidden">
          <div className="h-[54vh] min-h-[360px] w-full" ref={host} />
        </div>
      </div>

      <div className="px-5 py-2.5 border-t border-surface-border bg-surface-subtle text-[11px] text-text-muted flex flex-wrap items-center justify-between gap-2">
        <span>
          {busy
            ? "Interactive PTY · Type password or respond to prompts directly."
            : "Process finished."}
        </span>
        {busy && (
          <div className="flex items-center gap-1.5">
            <Button size="xs" variant="secondary" onClick={() => sendKey("y\r")}>
              Yes (y)
            </Button>
            <Button size="xs" variant="secondary" onClick={() => sendKey("n\r")}>
              No (n)
            </Button>
            <Button
              size="xs"
              variant="secondary"
              leftIcon={<CornerDownLeft size={11} />}
              onClick={() => sendKey("\r")}
            >
              Enter
            </Button>
            <Button
              size="xs"
              variant="danger"
              leftIcon={<OctagonX size={11} />}
              onClick={() => sendKey("\x03")}
            >
              Abort (Ctrl+C)
            </Button>
          </div>
        )}
      </div>
    </dialog>
  );
}
