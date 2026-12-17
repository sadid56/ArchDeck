import { recordActivity } from "./features/activity";
import { Doctor, History } from "./pages/Doctor";
import { useState, useEffect, useCallback } from "react";
import { invoke } from "@tauri-apps/api/core";
import { useQueryClient } from "@tanstack/react-query";
import { Routes, Route, useLocation } from "react-router-dom";
import { LeftSidebar } from "./layout/LeftSidebar";
import { sidebarItems } from "./routes";
import { ToastProvider, showToast } from "./providers/ToastProvider";
import { Overview, Maintenance, Security } from "./pages/System";
import { Packages } from "./pages/Packages";
import { Updates } from "./pages/Updates";
import { Installer } from "./pages/Installer";
import { Preferences } from "./pages/Preferences";
import { TransactionDialog } from "./features/TransactionDialog";
import { ReviewModal } from "./features/Review";
import { Button } from "./components/ui/Button";
import { Card } from "./components/ui/Card";
import { listen } from "@tauri-apps/api/event";
import { defaults, type Job, type Settings } from "./types";

function loadSettings(): Settings {
  try {
    return {
      ...defaults,
      ...JSON.parse(localStorage.getItem("settings") || "{}"),
    };
  } catch {
    return defaults;
  }
}
export default function App() {
  const { pathname } = useLocation();
  const client = useQueryClient();
  const [settings, save] = useState(loadSettings);
  const [job, setJob] = useState<Job>();
  const [busy, setBusy] = useState(false);
  const [visible, setVisible] = useState(false);
  const [result, setResult] = useState("");
  const [errors, setErrors] = useState<string[]>([]);
  const report = useCallback((e: unknown) => {
    const message = String(e);
    setErrors((old) =>
      [new Date().toLocaleString() + " · " + message, ...old].slice(0, 100),
    );
    showToast({ type: "error", message: message.slice(0, 200) });
  }, []);
  useEffect(() => {
    const handler = (event: PromiseRejectionEvent) => report(event.reason);
    window.addEventListener("unhandledrejection", handler);
    const unsubscribe = client.getQueryCache().subscribe((e) => {
      if (e.type === "updated" && e.action.type === "error")
        report(e.action.error);
    });
    return () => {
      window.removeEventListener("unhandledrejection", handler);
      unsubscribe();
    };
  }, [client, report]);
  useEffect(() => {
    localStorage.setItem("settings", JSON.stringify(settings));
    const { tray, auto, interval, trayIcon } = settings;
    void invoke("configure_background", {
      options: { tray, auto, interval, trayIcon },
    }).catch(report);
  }, [settings, report]);
  useEffect(() => {
    const unlisten = listen<number>("system-updates", ({ payload: count }) => {
      showToast({
        type: "info",
        message:
          count === 1
            ? "1 system update available"
            : count + " system updates available",
      });
    });
    return () => {
      void unlisten.then((fn) => fn()).catch(report);
    };
  }, [report]);
  const protectedWindow = !!job || busy;
  useEffect(() => {
    void invoke("guard_window", { active: protectedWindow }).catch(report);
  }, [protectedWindow, report]);
  const review = useCallback(
    (next: Job) => {
      if (busy) {
        setVisible(true);
        return;
      }
      setJob(next);
    },
    [busy],
  );
  async function confirm() {
    if (!job || busy) return;
    setJob(undefined);
    setVisible(true);
    setBusy(true);
    setResult("");
    let succeeded = false;
    try {
      const message = await invoke<string>("transaction", {
        request: {
          action: job.action,
          query: job.query,
          package: job.package,
          helper: settings.helper,
        },
      });
      succeeded = true;
      setResult(message);
      showToast({ type: "success", message });
    } catch (e) {
      setResult(String(e));
      report(e);
    } finally {
      setBusy(false);
      try {
        recordActivity(job, succeeded);
      } catch {
        report("Activity history could not be saved");
      }
      await client.invalidateQueries();
      if (succeeded && job.action === "restore-list") {
        const current = client.getQueryData<{ missing: string[] }>(["backup"]);
        if (client.getQueryState(["backup"])?.status !== "success" || !current)
          report("Unable to verify package inventory");
        else if (current.missing.length)
          report("Some saved packages are still missing");
        else
          showToast({
            type: "success",
            message: "All saved packages are now installed",
          });
      }
      if (succeeded && job.action === "restart") {
        const service = client.getQueryData<{ level: string; details: string }>(
          ["doctor", "services"],
        );
        if (!service || !["warning", "passed"].includes(service.level))
          report("Could not verify service state");
        else if (
          service.details
            .split("\n")
            .some((line) => line.trim().split(/\s+/)[0] === job.package?.id)
        )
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
            <h1 className="font-semibold tracking-tight text-xl mb-5">
              {sidebarItems.find((item) => item.path === pathname)?.label ||
                "Settings"}
            </h1>
            <Routes>
              <Route path="/" element={<Overview settings={settings} />} />
              {["installed", "explore"].map((page) => (
                <Route
                  key={page}
                  path={"/" + page}
                  element={<Packages page={page} {...props} />}
                />
              ))}
              <Route path="/doctor" element={<Doctor review={review} />} />
              <Route path="/history" element={<History />} />
              {Object.entries({
                integrity: "Integrity",
                kernel: "Kernel & Drivers",
                services: "Services",
                configuration: "Configuration",
                recovery: "Backup & Recovery",
                journal: "System Logs",
              }).map(([path, group]) => (
                <Route
                  key={path}
                  path={"/" + path}
                  element={<Doctor key={path} group={group} review={review} />}
                />
              ))}
              <Route path="/updates" element={<Updates {...props} />} />
              <Route
                path="/maintenance"
                element={<Maintenance review={review} />}
              />
              <Route path="/security" element={<Security review={review} />} />
              <Route
                path="/installer"
                element={<Installer review={review} />}
              />
              <Route
                path="/settings"
                element={
                  <Preferences
                    settings={settings}
                    save={save}
                    review={review}
                  />
                }
              />
              <Route
                path="/logs"
                element={
                  <Card className="space-y-3">
                    {errors.length ? (
                      <Button onClick={() => setErrors([])}>Clear logs</Button>
                    ) : (
                      "No errors this session."
                    )}
                    {errors.map((e, i) => (
                      <pre
                        key={i}
                        className="whitespace-pre-wrap break-all select-text text-text-secondary"
                      >
                        {e}
                      </pre>
                    ))}
                  </Card>
                }
              />
            </Routes>
          </div>
        </div>
        <TransactionDialog
          open={visible}
          close={() => setVisible(false)}
          busy={busy}
          result={result}
        />
      </main>
      {job && (
        <ReviewModal
          job={job}
          cancel={() => setJob(undefined)}
          confirm={confirm}
        />
      )}
    </div>
  );
}
