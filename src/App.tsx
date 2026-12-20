import { useQueryClient } from "@tanstack/react-query";
import {
  configureBackground,
  getIntegrations,
  guardWindow,
  runTransaction,
  takePendingRoute,
} from "@/api";
import { listen } from "@tauri-apps/api/event";
import { useCallback, useEffect, useRef, useState } from "react";
import { Route, Routes, useLocation, useNavigate } from "react-router-dom";
import { ReviewModal } from "@/common/Review";
import type { TransactionDialog as Dialog } from "@/common/TransactionDialog";
import { LeftSidebar } from "@/layout/LeftSidebar";
import { Configuration } from "@/pages/Configuration";
import { Installer } from "@/pages/Installer";
import { Logs } from "@/pages/Logs";
import { Maintenance } from "@/pages/Maintenance";
import { Packages } from "@/pages/Packages";
import { Preferences } from "@/pages/Preferences";
import { Security } from "@/pages/Security";
import { Services } from "@/pages/Services";
import { Overview } from "@/pages/System";
import { Updates } from "@/pages/Updates";
import { ToastProvider, showToast } from "@/providers/ToastProvider";
import { ACCENT_PRESETS, defaults, sanitizeSettings, type Job, type Settings } from "@/types";

function loadSettings(): Settings {
  try {
    return sanitizeSettings(JSON.parse(localStorage.getItem("settings") || "{}"));
  } catch {
    return defaults;
  }
}
export default function App() {
  const { pathname } = useLocation();
  const navigate = useNavigate();
  const client = useQueryClient();
  const [settings, save] = useState(loadSettings);
  useEffect(() => {
    void getIntegrations()
      .then(({ helpers }) => {
        if (helpers?.length)
          save((old) => (helpers.includes(old.helper) ? old : { ...old, helper: helpers[0] }));
      })
      .catch(() => {});
  }, []);
  const [TransactionDialog, setDialog] = useState<typeof Dialog>();
  const [terminalReady, setTerminalReady] = useState(false);
  const [job, setJob] = useState<Job>();
  const [busy, setBusy] = useState(false);
  const [visible, setVisible] = useState(false);
  const [result, setResult] = useState("");
  const [errors, setErrors] = useState<string[]>([]);

  const report = useCallback((e: unknown) => {
    const message = String(e);
    setErrors((old) => [new Date().toLocaleString() + " · " + message, ...old].slice(0, 100));
    showToast({ type: "error", message: message.slice(0, 200) });
  }, []);

  useEffect(() => {
    const handler = (event: PromiseRejectionEvent) => report(event.reason);
    window.addEventListener("unhandledrejection", handler);
    const unsubscribe = client.getQueryCache().subscribe((e) => {
      if (e.type === "updated" && e.action.type === "error") report(e.action.error);
    });
    return () => {
      window.removeEventListener("unhandledrejection", handler);
      unsubscribe();
    };
  }, [client, report]);

  useEffect(() => {
    localStorage.setItem("settings", JSON.stringify(settings));
    const { tray, auto, interval, watchInterval, trayIcon, notifications } = settings;
    void configureBackground({
      tray,
      auto,
      interval,
      watchInterval,
      trayIcon,
      notifications,
    }).catch(report);
  }, [settings, report]);

  useEffect(() => {
    const preset = ACCENT_PRESETS[settings.accent] ?? ACCENT_PRESETS.sky;
    const root = document.documentElement;
    root.style.setProperty("--accent-color", preset.color);
    root.style.setProperty("--accent-emphasis-color", preset.emphasis);
    root.style.setProperty("--accent-soft-color", preset.soft);
  }, [settings.accent]);

  const appliedStartPage = useRef(false);
  const startPage = settings.startPage;

  useEffect(() => {
    void takePendingRoute()
      .then((route) => {
        if (route) {
          appliedStartPage.current = true;
          navigate(route);
        } else if (!appliedStartPage.current && startPage !== "/") {
          appliedStartPage.current = true;
          navigate(startPage, { replace: true });
        } else {
          appliedStartPage.current = true;
        }
      })
      .catch(() => {});

    const unlistenNav = listen<string>("navigate", ({ payload: route }) => {
      if (route) navigate(route);
    });

    const unlistenNotice = listen<{
      title: string;
      body: string;
      urgency: "low" | "normal" | "critical";
    }>("archdeck-notice", ({ payload }) => {
      showToast({
        type: payload.urgency === "critical" ? "error" : "info",
        message: `${payload.title}: ${payload.body}`,
      });
    });
    return () => {
      void unlistenNav.then((fn) => fn()).catch(() => {});
      void unlistenNotice.then((fn) => fn()).catch(() => {});
    };
  }, [navigate, startPage]);

  const protectedWindow = !!job || busy;
  useEffect(() => {
    void guardWindow(protectedWindow).catch(report);
  }, [protectedWindow, report]);

  const review = useCallback(
    (next: Job) => {
      if (busy) {
        setVisible(true);
        return;
      }
      if (!TransactionDialog) {
        void import("@/common/TransactionDialog")
          .then(({ TransactionDialog }) => setDialog(() => TransactionDialog))
          .catch(report);
      }
      setJob(next);
    },
    [busy, TransactionDialog, report],
  );

  async function confirm() {
    if (!job || busy || !terminalReady) return;
    setJob(undefined);
    setVisible(true);
    setBusy(true);
    setResult("");
    let succeeded = false;
    try {
      const message = await runTransaction({
        action: job.action,
        query: job.query,
        package: job.package,
        helper: settings.helper,
      });
      succeeded = true;
      setResult(message);
      showToast({ type: "success", message });
    } catch (e) {
      setResult(String(e));
      report(e);
    } finally {
      setBusy(false);
      if (
        succeeded &&
        ![
          "db-unlock",
          "ufw-status",
          "ufw-delete",
          "config-use-new",
          "config-remove",
          "chaotic-enable",
          "chaotic-disable",
          "mirrors",
        ].includes(job.action)
      )
        setVisible(false);
      await client.invalidateQueries();
      if (succeeded && job.action === "restart") {
        const units = client.getQueryData<{ name: string; active: string; sub: string }[]>([
          "services",
        ]);
        const restarted = units?.find((u) => u.name === job.package?.id);
        if (!units) report("Could not verify service state");
        else if (restarted && (restarted.active === "failed" || restarted.sub === "failed"))
          report("The service still appears in failed units");
        else
          showToast({
            type: "success",
            message: "Service no longer listed as failed",
          });
      }
    }
  }
  const props = { settings, review };
  return (
    <div className="h-screen flex bg-background text-xs text-text-primary">
      <ToastProvider />
      <LeftSidebar />
      <main className="flex flex-col flex-1 min-w-0">
        <div className="flex-1 overflow-y-auto" key={pathname}>
          <div className="max-w-6xl mx-auto p-6 space-y-4">
            <Routes>
              <Route path="/" element={<Overview settings={settings} />} />
              {["installed", "explore"].map((page) => (
                <Route key={page} path={"/" + page} element={<Packages page={page} {...props} />} />
              ))}
              <Route path="/services" element={<Services review={review} />} />
              <Route path="/configuration" element={<Configuration review={review} />} />
              <Route path="/updates" element={<Updates {...props} />} />
              <Route path="/maintenance" element={<Maintenance review={review} />} />
              <Route path="/security" element={<Security review={review} />} />
              <Route path="/installer" element={<Installer review={review} />} />
              <Route
                path="/settings"
                element={<Preferences settings={settings} save={save} review={review} />}
              />
              <Route
                path="/logs"
                element={<Logs errors={errors} clearErrors={() => setErrors([])} />}
              />
            </Routes>
          </div>
        </div>
        {TransactionDialog && (
          <TransactionDialog
            onReady={setTerminalReady}
            onError={report}
            open={visible}
            close={() => setVisible(false)}
            busy={busy}
            result={result}
          />
        )}
      </main>
      {job && (
        <ReviewModal
          key={job.action === "db-unlock" ? job.query : job.action}
          job={job}
          terminalReady={terminalReady}
          cancel={() => setJob(undefined)}
          confirm={confirm}
        />
      )}
    </div>
  );
}
