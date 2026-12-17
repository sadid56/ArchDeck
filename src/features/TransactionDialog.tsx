import { useEffect, useRef } from "react";
import { Terminal } from "@xterm/xterm";
import { FitAddon } from "@xterm/addon-fit";
import "@xterm/xterm/css/xterm.css";
import { invoke } from "@tauri-apps/api/core";
import { listen } from "@tauri-apps/api/event";
import { Button } from "../components/ui/Button";
import { showToast } from "../providers/ToastProvider";

export function TransactionDialog({
  open,
  busy,
  close,
  result,
}: {
  open: boolean;
  busy: boolean;
  close: () => void;
  result: string;
}) {
  const host = useRef<HTMLDivElement>(null);
  const terminal = useRef<Terminal | null>(null);
  useEffect(() => {
    const colors = getComputedStyle(document.documentElement);
    const term = new Terminal({
      theme: {
        background: colors.getPropertyValue("--bg-color").trim(),
        foreground: colors.getPropertyValue("--text-color").trim(),
      },
      fontSize: 13,
      cursorBlink: true,
      scrollback: 3000,
      allowProposedApi: false,
    });
    terminal.current = term;
    const fit = new FitAddon();
    term.loadAddon(fit);
    term.open(host.current!);
    const report = (e: unknown) =>
      showToast({ type: "error", message: String(e) });
    function resize() {
      if (host.current?.clientWidth) {
        fit.fit();
        void invoke("resize", { cols: term.cols, rows: term.rows }).catch(
          report,
        );
      }
    }
    const observer = new ResizeObserver(resize);
    observer.observe(host.current!);
    const subscriptions = [
      listen<number[]>("output", (e) => term.write(Uint8Array.from(e.payload))),
      listen("ready", () => {
        resize();
        term.focus();
      }),
    ];
    // Preserve input order even when an IPC round trip spans several keystrokes.
    let pending = Promise.resolve();
    term.onData((data) => {
      pending = pending
        .then(() => invoke<void>("input", { data }))
        .catch(report);
    });
    return () => {
      observer.disconnect();
      subscriptions.forEach((p) => void p.then((fn) => fn()));
      term.dispose();
    };
  }, []);
  useEffect(() => {
    if (result)
      terminal.current?.writeln("\r\n" + result.replace(/\p{Cc}/gu, " "));
  }, [result]);
  const dialog = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const el = dialog.current!;
    if (open) {
      el.showModal();
      terminal.current?.focus();
    } else {
      el.close();
      terminal.current?.reset();
    }
  }, [open]);
  return (
    <dialog
      ref={dialog}
      aria-label="Transaction details"
      onCancel={(e) => {
        e.preventDefault();
        if (!busy) close();
      }}
      className="m-auto w-[min(800px,90vw)] rounded-xl border border-surface-border bg-background text-text-primary p-5 backdrop:bg-background/80"
    >
      <div className="flex items-center justify-between mb-4">
        <h2 className="font-semibold text-sm">
          {busy ? "Transaction in progress" : "Transaction details"}
        </h2>
        {!busy && (
          <Button size="sm" onClick={close}>
            Done
          </Button>
        )}
      </div>
      <div className="h-[40vh]" ref={host} />
    </dialog>
  );
}
